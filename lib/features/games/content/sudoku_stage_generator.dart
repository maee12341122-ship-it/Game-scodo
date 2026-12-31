import 'dart:convert';

import '../domain/sudoku_engine.dart';

class GeneratedSudokuStage {
  const GeneratedSudokuStage({
    required this.stageNumber,
    required this.stageId,
    required this.difficulty,
    required this.seed,
    required this.puzzle,
  });

  final int stageNumber;
  final String stageId;
  final String difficulty;
  final int seed;
  final SudokuPuzzle puzzle;

  Map<String, Object?> toPublicPayload() => <String, Object?>{
        'size': puzzle.size,
        'boxRows': puzzle.boxRows,
        'boxColumns': puzzle.boxColumns,
        'givens': puzzle.givens,
      };

  List<List<int>> toPrivateAnswer() => puzzle.solution;
}

/// Deterministic 4×4 Sudoku content generator.
///
/// Each difficulty starts from a solver-checked, unique base puzzle.
/// Sudoku-preserving band/row, stack/column, transpose and symbol
/// permutations preserve the unique-solution proof. A deterministic retry
/// prevents duplicate boards inside a generated pack.
class SudokuStageGenerator {
  static const int packSize = 500;
  static const int contentVersion = 2;
  static const int _mask32 = 0xFFFFFFFF;
  static const int _seedBase = 0xA51C3E27;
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
    12: <List<int>>[
      <int>[1, 2, 3, 0],
      <int>[3, 0, 0, 2],
      <int>[2, 3, 4, 1],
      <int>[4, 1, 2, 0],
    ],
    11: <List<int>>[
      <int>[1, 0, 3, 4],
      <int>[0, 4, 0, 0],
      <int>[2, 3, 4, 1],
      <int>[0, 1, 2, 3],
    ],
    10: <List<int>>[
      <int>[1, 0, 3, 4],
      <int>[3, 0, 1, 0],
      <int>[0, 3, 4, 1],
      <int>[4, 0, 2, 0],
    ],
    8: <List<int>>[
      <int>[1, 0, 0, 4],
      <int>[3, 0, 0, 0],
      <int>[2, 3, 4, 0],
      <int>[4, 0, 0, 3],
    ],
    6: <List<int>>[
      <int>[1, 2, 0, 4],
      <int>[3, 0, 0, 0],
      <int>[0, 0, 0, 1],
      <int>[4, 0, 0, 0],
    ],
  };

  const SudokuStageGenerator();

  List<GeneratedSudokuStage> generatePack({int count = packSize}) {
    if (count < 1 || count > packSize) {
      throw RangeError.range(count, 1, packSize, 'count');
    }

    final seen = <String>{};
    final result = <GeneratedSudokuStage>[];
    for (var stageNumber = 1; stageNumber <= count; stageNumber++) {
      result.add(_generateUnique(stageNumber, seen));
    }
    return List<GeneratedSudokuStage>.unmodifiable(result);
  }

  GeneratedSudokuStage _generateUnique(
    int stageNumber,
    Set<String> seen,
  ) {
    final (clues, difficulty) = _tier(stageNumber);

    for (var attempt = 0; attempt < 10000; attempt++) {
      final seed = _seedFor(stageNumber, attempt);
      final givens = _transform(_baseGivens[clues]!, seed);
      final fingerprint = jsonEncode(givens);
      if (!seen.add(fingerprint)) continue;

      final solution = _transform(_solution, seed);
      final puzzle = SudokuPuzzle(
        size: 4,
        boxRows: 2,
        boxColumns: 2,
        givens: givens,
        solution: solution,
      );
      return GeneratedSudokuStage(
        stageNumber: stageNumber,
        stageId: 'sudoku.classic.generated.${stageNumber.toString().padLeft(3, '0')}',
        difficulty: difficulty,
        seed: seed,
        puzzle: puzzle,
      );
    }
    throw StateError('Unable to generate a unique Sudoku board for stage $stageNumber.');
  }

  (int, String) _tier(int stageNumber) {
    if (stageNumber <= 100) return (12, 'beginner');
    if (stageNumber <= 200) return (11, 'easy');
    if (stageNumber <= 300) return (10, 'medium');
    if (stageNumber <= 400) return (8, 'advanced');
    return (6, 'expert');
  }

  int _seedFor(int stageNumber, int attempt) {
    final stagePart = (stageNumber * _stageMultiplier) & _mask32;
    final retryPart = (attempt * _retryMultiplier) & _mask32;
    final seed = (_seedBase ^ stagePart ^ retryPart) & _mask32;
    return seed == 0 ? 0x9E3779B9 : seed;
  }

  List<List<int>> _transform(List<List<int>> source, int seed) {
    final random = _XorShift32(seed);
    final transpose = random.nextInt(2) == 1;

    final rowOrder = <int>[];
    for (final band in random.shuffle(<int>[0, 1])) {
      for (final withinBand in random.shuffle(<int>[0, 1])) {
        rowOrder.add(band * 2 + withinBand);
      }
    }

    final columnOrder = <int>[];
    for (final stack in random.shuffle(<int>[0, 1])) {
      for (final withinStack in random.shuffle(<int>[0, 1])) {
        columnOrder.add(stack * 2 + withinStack);
      }
    }

    final symbols = random.shuffle(<int>[1, 2, 3, 4]);
    return List<List<int>>.generate(4, (row) {
      return List<int>.generate(4, (column) {
        final sourceRow = transpose ? columnOrder[column] : rowOrder[row];
        final sourceColumn = transpose ? rowOrder[row] : columnOrder[column];
        final value = source[sourceRow][sourceColumn];
        return value == 0 ? 0 : symbols[value - 1];
      });
    });
  }
}

class _XorShift32 {
  _XorShift32(int seed) : _state = seed & 0xFFFFFFFF;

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
      final current = result[index];
      result[index] = result[swapIndex];
      result[swapIndex] = current;
    }
    return result;
  }
}
