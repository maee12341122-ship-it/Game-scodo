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
/// Every difficulty profile is a solver-checked, unique Latin-square puzzle.
/// Row/column permutations inside 2×2 bands/stacks and transposition preserve
/// adjacency; the inequality endpoints are transformed with the cells.
class FutoshikiStageGenerator {
  static const int packSize = 500;
  static const int contentVersion = 2;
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

  static const Map<int, List<List<int>>> _baseGivens =
      <int, List<List<int>>>{
    8: <List<int>>[
      <int>[1, 2, 0, 4],
      <int>[0, 4, 0, 2],
      <int>[0, 0, 4, 0],
      <int>[4, 0, 0, 3],
    ],
    7: <List<int>>[
      <int>[0, 0, 0, 0],
      <int>[3, 0, 1, 0],
      <int>[0, 3, 4, 1],
      <int>[0, 0, 2, 3],
    ],
    6: <List<int>>[
      <int>[0, 0, 3, 4],
      <int>[0, 4, 1, 0],
      <int>[0, 0, 4, 0],
      <int>[4, 0, 0, 0],
    ],
    5: <List<int>>[
      <int>[1, 0, 0, 0],
      <int>[0, 4, 0, 0],
      <int>[0, 3, 0, 0],
      <int>[0, 1, 2, 0],
    ],
    4: <List<int>>[
      <int>[1, 2, 0, 0],
      <int>[0, 0, 0, 0],
      <int>[2, 0, 0, 0],
      <int>[0, 0, 0, 3],
    ],
  };

  static const Map<int, List<List<int>>> _baseInequalityCells =
      <int, List<List<int>>>{
    8: <List<int>>[
      <int>[1, 2, 0, 2],
      <int>[1, 2, 1, 3],
      <int>[0, 0, 1, 0],
      <int>[3, 2, 2, 2],
    ],
    7: <List<int>>[
      <int>[1, 2, 0, 2],
      <int>[2, 1, 1, 1],
      <int>[2, 0, 2, 1],
      <int>[1, 2, 1, 3],
    ],
    6: <List<int>>[
      <int>[2, 3, 2, 2],
      <int>[1, 2, 1, 3],
      <int>[3, 2, 3, 3],
      <int>[1, 2, 2, 2],
    ],
    5: <List<int>>[
      <int>[1, 3, 0, 3],
      <int>[0, 0, 1, 0],
      <int>[0, 2, 0, 3],
      <int>[1, 2, 0, 2],
    ],
    4: <List<int>>[
      <int>[1, 2, 0, 2],
      <int>[3, 1, 3, 0],
      <int>[2, 3, 2, 2],
      <int>[3, 2, 3, 3],
    ],
  };

  const FutoshikiStageGenerator();

  List<GeneratedFutoshikiStage> generatePack({int count = packSize}) {
    if (count < 1 || count > packSize) {
      throw RangeError.range(count, 1, packSize, 'count');
    }

    final seen = <String>{};
    final stages = <GeneratedFutoshikiStage>[];
    for (var number = 1; number <= count; number++) {
      stages.add(_generateUnique(number, seen));
    }
    return List<GeneratedFutoshikiStage>.unmodifiable(stages);
  }

  GeneratedFutoshikiStage _generateUnique(int number, Set<String> seen) {
    final (clues, difficulty) = _tier(number);
    final baseInequalities = _baseInequalityCells[clues]!;

    for (var attempt = 0; attempt < 10000; attempt++) {
      final seed = _seedFor(number, attempt);
      final transformed = _transform(
        _baseGivens[clues]!,
        _solution,
        baseInequalities,
        seed,
      );
      final fingerprint = jsonEncode(<String, Object?>{
        'givens': transformed.givens,
        'inequalities': transformed.inequalities
            .map((rule) => <int>[
                  rule.smaller.row,
                  rule.smaller.column,
                  rule.larger.row,
                  rule.larger.column,
                ])
            .toList(),
      });
      if (!seen.add(fingerprint)) continue;

      final puzzle = FutoshikiPuzzle(
        size: 4,
        givens: transformed.givens,
        inequalities: transformed.inequalities,
      );
      return GeneratedFutoshikiStage(
        stageNumber: number,
        stageId:
            'futoshiki.classic.generated.${number.toString().padLeft(3, '0')}',
        difficulty: difficulty,
        seed: seed,
        puzzle: puzzle,
        solution: transformed.solution,
      );
    }
    throw StateError('Unable to generate a unique Futoshiki board for stage $number.');
  }

  (int, String) _tier(int number) {
    if (number <= 100) return (8, 'beginner');
    if (number <= 200) return (7, 'easy');
    if (number <= 300) return (6, 'medium');
    if (number <= 400) return (5, 'advanced');
    return (4, 'expert');
  }

  int _seedFor(int number, int attempt) {
    final stagePart = (number * _stageMultiplier) & _mask32;
    final retryPart = (attempt * _retryMultiplier) & _mask32;
    final seed = (_seedBase ^ stagePart ^ retryPart) & _mask32;
    return seed == 0 ? 0x9E3779B9 : seed;
  }

  _TransformedFutoshiki _transform(
    List<List<int>> baseGivens,
    List<List<int>> baseSolution,
    List<List<int>> rawInequalities,
    int seed,
  ) {
    final random = _FutoshikiXorShift32(seed);
    final transpose = random.nextInt(2) == 1;

    final rowOrder = <int>[];
    for (final band in random.shuffle(<int>[0, 1])) {
      for (final within in random.shuffle(<int>[0, 1])) {
        rowOrder.add(band * 2 + within);
      }
    }

    final columnOrder = <int>[];
    for (final stack in random.shuffle(<int>[0, 1])) {
      for (final within in random.shuffle(<int>[0, 1])) {
        columnOrder.add(stack * 2 + within);
      }
    }
    final symbols = random.shuffle(<int>[1, 2, 3, 4]);

    List<List<int>> transformGrid(List<List<int>> source) =>
        List<List<int>>.generate(4, (row) {
          return List<int>.generate(4, (column) {
            final sourceRow =
                transpose ? columnOrder[column] : rowOrder[row];
            final sourceColumn =
                transpose ? rowOrder[row] : columnOrder[column];
            final value = source[sourceRow][sourceColumn];
            return value == 0 ? 0 : symbols[value - 1];
          });
        });

    FutoshikiCell transformCell(int row, int column) {
      if (transpose) {
        return FutoshikiCell(
          rowOrder.indexOf(column),
          columnOrder.indexOf(row),
        );
      }
      return FutoshikiCell(
        rowOrder.indexOf(row),
        columnOrder.indexOf(column),
      );
    }

    final inequalities = rawInequalities.map((values) {
      return FutoshikiInequality(
        smaller: transformCell(values[0], values[1]),
        larger: transformCell(values[2], values[3]),
      );
    }).toList()
      ..sort((a, b) {
        final smallerRow = a.smaller.row.compareTo(b.smaller.row);
        if (smallerRow != 0) return smallerRow;
        final smallerColumn =
            a.smaller.column.compareTo(b.smaller.column);
        if (smallerColumn != 0) return smallerColumn;
        final largerRow = a.larger.row.compareTo(b.larger.row);
        if (largerRow != 0) return largerRow;
        return a.larger.column.compareTo(b.larger.column);
      });

    return _TransformedFutoshiki(
      givens: transformGrid(baseGivens),
      solution: transformGrid(baseSolution),
      inequalities: inequalities,
    );
  }
}

class _TransformedFutoshiki {
  const _TransformedFutoshiki({
    required this.givens,
    required this.solution,
    required this.inequalities,
  });

  final List<List<int>> givens;
  final List<List<int>> solution;
  final List<FutoshikiInequality> inequalities;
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
