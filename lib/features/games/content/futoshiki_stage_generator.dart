import 'dart:convert';

import '../domain/futoshiki_engine.dart';

class GeneratedFutoshikiStage {
  const GeneratedFutoshikiStage({
    required this.stageNumber,
    required this.stageId,
    required this.difficulty,
    required this.seed,
    required this.puzzle,
    required this.solution,
  });

  final int stageNumber;
  final String stageId;
  final String difficulty;
  final int seed;
  final FutoshikiPuzzle puzzle;
  final List<List<int>> solution;

  Map<String, Object?> toPublicPayload() => <String, Object?>{
        'size': puzzle.size,
        'givens': puzzle.givens,
        'inequalities': puzzle.inequalities
            .map((rule) => <String, Object?>{
                  'smaller': <String, int>{
                    'row': rule.smaller.row,
                    'column': rule.smaller.column,
                  },
                  'larger': <String, int>{
                    'row': rule.larger.row,
                    'column': rule.larger.column,
                  },
                })
            .toList(),
      };

  List<List<int>> toPrivateAnswer() => solution;
}

/// Deterministic Futoshiki pack generator.
///
/// A candidate is built from a valid 4×4 Latin solution, selected givens and
/// adjacent inequality edges. It is accepted only when the rule engine proves
/// exactly one solution; duplicate puzzle definitions are discarded.
class FutoshikiStageGenerator {
  static const int packSize = 500;
  static const int contentVersion = 3;
  static const int _mask32 = 0xFFFFFFFF;
  static const int _seedBase = 0xF0705123;
  static const int _stageMultiplier = 0x9E3779B9;
  static const int _retryMultiplier = 0x85EBCA6B;

  static const List<List<int>> _solution = <List<int>>[
    <int>[1, 2, 3, 4],
    <int>[3, 4, 1, 2],
    <int>[2, 3, 4, 1],
    <int>[4, 1, 2, 3],
  ];

  // Every tuple is [smallerRow, smallerColumn, largerRow, largerColumn].
  static const List<List<int>> _adjacentInequalities = <List<int>>[
    <int>[0, 0, 0, 1],
    <int>[0, 0, 1, 0],
    <int>[0, 1, 0, 2],
    <int>[0, 1, 1, 1],
    <int>[0, 2, 0, 3],
    <int>[1, 2, 0, 2],
    <int>[1, 3, 0, 3],
    <int>[1, 0, 1, 1],
    <int>[2, 0, 1, 0],
    <int>[1, 2, 1, 1],
    <int>[2, 1, 1, 1],
    <int>[1, 2, 1, 3],
    <int>[1, 2, 2, 2],
    <int>[2, 3, 1, 3],
    <int>[2, 0, 2, 1],
    <int>[2, 0, 3, 0],
    <int>[2, 1, 2, 2],
    <int>[3, 1, 2, 1],
    <int>[2, 3, 2, 2],
    <int>[3, 2, 2, 2],
    <int>[2, 3, 3, 3],
    <int>[3, 1, 3, 0],
    <int>[3, 1, 3, 2],
    <int>[3, 2, 3, 3],
  ];

  const FutoshikiStageGenerator();

  List<GeneratedFutoshikiStage> generatePack({int count = packSize}) {
    if (count < 1 || count > packSize) {
      throw RangeError.range(count, 1, packSize, 'count');
    }

    final engine = FutoshikiEngine();
    final seen = <String>{};
    final stages = <GeneratedFutoshikiStage>[];
    for (var number = 1; number <= count; number++) {
      stages.add(_generateUnique(number, seen, engine));
    }
    return List<GeneratedFutoshikiStage>.unmodifiable(stages);
  }

  GeneratedFutoshikiStage _generateUnique(
    int number,
    Set<String> seen,
    FutoshikiEngine engine,
  ) {
    final (givenCount, inequalityCount, difficulty) = _tier(number);

    for (var attempt = 0; attempt < 10000; attempt++) {
      final seed = _seedFor(number, attempt);
      final random = _FutoshikiXorShift32(seed);
      final positions = random.shuffle(
        List<int>.generate(16, (index) => index),
      ).take(givenCount);
      final inequalityIndices = random.shuffle(
        List<int>.generate(24, (index) => index),
      ).take(inequalityCount);

      final givens = List<List<int>>.generate(
        4,
        (_) => List<int>.filled(4, 0),
      );
      for (final position in positions) {
        final row = position ~/ 4;
        final column = position % 4;
        givens[row][column] = _solution[row][column];
      }

      final inequalities = inequalityIndices.map((index) {
        final values = _adjacentInequalities[index];
        return FutoshikiInequality(
          smaller: FutoshikiCell(values[0], values[1]),
          larger: FutoshikiCell(values[2], values[3]),
        );
      }).toList()
        ..sort((a, b) {
          final row = a.smaller.row.compareTo(b.smaller.row);
          if (row != 0) return row;
          final column = a.smaller.column.compareTo(b.smaller.column);
          if (column != 0) return column;
          final largerRow = a.larger.row.compareTo(b.larger.row);
          if (largerRow != 0) return largerRow;
          return a.larger.column.compareTo(b.larger.column);
        });

      final puzzle = FutoshikiPuzzle(
        size: 4,
        givens: givens,
        inequalities: inequalities,
      );
      if (engine.countSolutions(puzzle) != 1) continue;

      final fingerprint = jsonEncode(<String, Object?>{
        'givens': givens,
        'inequalities': inequalities
            .map((rule) => <int>[
                  rule.smaller.row,
                  rule.smaller.column,
                  rule.larger.row,
                  rule.larger.column,
                ])
            .toList(),
      });
      if (!seen.add(fingerprint)) continue;

      return GeneratedFutoshikiStage(
        stageNumber: number,
        stageId:
            'futoshiki.classic.generated.v3.${number.toString().padLeft(3, '0')}',
        difficulty: difficulty,
        seed: seed,
        puzzle: puzzle,
        solution: _solution,
      );
    }
    throw StateError('Unable to generate a unique Futoshiki stage $number.');
  }

  (int, int, String) _tier(int number) {
    if (number <= 100) return (9, 4, 'beginner');
    if (number <= 200) return (8, 5, 'easy');
    if (number <= 300) return (7, 6, 'medium');
    if (number <= 400) return (6, 7, 'advanced');
    return (5, 8, 'expert');
  }

  int _seedFor(int number, int attempt) {
    final stagePart = (number * _stageMultiplier) & _mask32;
    final retryPart = (attempt * _retryMultiplier) & _mask32;
    final seed = (_seedBase ^ stagePart ^ retryPart) & _mask32;
    return seed == 0 ? 0x9E3779B9 : seed;
  }
}

class _FutoshikiXorShift32 {
  _FutoshikiXorShift32(int seed) : _state = seed & 0xFFFFFFFF;

  static const int _mask = 0xFFFFFFFF;
  int _state;

  int _next() {
    var value = _state;
    value ^= (value << 13) & _mask;
    value &= _mask;
    value ^= value >> 17;
    value ^= (value << 5) & _mask;
    _state = value & _mask;
    if (_state == 0) _state = 0x9E3779B9;
    return _state;
  }

  int nextInt(int max) {
    if (max < 1) throw ArgumentError.value(max, 'max');
    return _next() % max;
  }

  List<T> shuffle<T>(List<T> values) {
    final result = List<T>.from(values);
    for (var index = result.length - 1; index > 0; index--) {
      final swapIndex = nextInt(index + 1);
      final value = result[index];
      result[index] = result[swapIndex];
      result[swapIndex] = value;
    }
    return result;
  }
}
