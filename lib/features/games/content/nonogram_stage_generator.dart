import 'dart:convert';

import '../domain/nonogram_engine.dart';

class GeneratedNonogramStage {
  const GeneratedNonogramStage({
    required this.stageNumber,
    required this.stageId,
    required this.difficulty,
    required this.seed,
    required this.densityPercent,
    required this.puzzle,
  });

  final int stageNumber;
  final String stageId;
  final String difficulty;
  final int seed;
  final int densityPercent;
  final NonogramPuzzle puzzle;

  Map<String, Object?> toPublicPayload() => <String, Object?>{
        'width': puzzle.width,
        'height': puzzle.height,
        'rowClues': puzzle.rowClues,
        'columnClues': puzzle.columnClues,
      };

  List<List<bool>> toPrivateAnswer() => puzzle.solution;
}

/// Generates 500 distinct 5×5 nonograms. A candidate is published only if
/// the row/column clue solver finds exactly one board.
class NonogramStageGenerator {
  static const int packSize = 500;
  static const int contentVersion = 2;
  static const int _mask32 = 0xFFFFFFFF;
  static const int _seedBase = 0x4E0A0A6D;
  static const int _stageMultiplier = 0x9E3779B9;
  static const int _retryMultiplier = 0x85EBCA6B;
  static const int _width = 5;
  static const int _height = 5;

  const NonogramStageGenerator();

  List<GeneratedNonogramStage> generatePack({int count = packSize}) {
    if (count < 1 || count > packSize) {
      throw RangeError.range(count, 1, packSize, 'count');
    }

    final seen = <String>{};
    final stages = <GeneratedNonogramStage>[];
    for (var number = 1; number <= count; number++) {
      stages.add(_generateUnique(number, seen));
    }
    return List<GeneratedNonogramStage>.unmodifiable(stages);
  }

  int countSolutions(NonogramPuzzle puzzle, {int limit = 2}) {
    if (limit < 1) throw ArgumentError.value(limit, 'limit');
    final rowOptions = List<List<int>>.generate(
      puzzle.height,
      (row) => _patternsForClue(puzzle.rowClues[row], puzzle.width),
    );
    final columnOptions = List<List<int>>.generate(
      puzzle.width,
      (column) => _patternsForClue(
        puzzle.columnClues[column],
        puzzle.height,
      ),
    );
    if (rowOptions.any((options) => options.isEmpty) ||
        columnOptions.any((options) => options.isEmpty)) {
      return 0;
    }

    var solutions = 0;
    void search(int row, List<List<int>> possibleColumns) {
      if (solutions >= limit) return;
      if (row == puzzle.height) {
        solutions++;
        return;
      }

      for (final rowMask in rowOptions[row]) {
        final nextColumns = <List<int>>[];
        var possible = true;
        for (var column = 0; column < puzzle.width; column++) {
          final filled = (rowMask & (1 << column)) != 0;
          final filtered = possibleColumns[column]
              .where((mask) => ((mask & (1 << row)) != 0) == filled)
              .toList();
          if (filtered.isEmpty) {
            possible = false;
            break;
          }
          nextColumns.add(filtered);
        }
        if (possible) search(row + 1, nextColumns);
        if (solutions >= limit) return;
      }
    }

    search(0, columnOptions);
    return solutions;
  }

  GeneratedNonogramStage _generateUnique(int number, Set<String> seen) {
    final (density, difficulty) = _tier(number);

    for (var attempt = 0; attempt < 10000; attempt++) {
      final seed = _seedFor(number, attempt);
      final random = _NonogramXorShift32(seed);
      final solution = List<List<bool>>.generate(
        _height,
        (_) => List<bool>.generate(
          _width,
          (_) => random.nextInt(100) < density,
        ),
      );

      // Avoid blank/solid lines; these make early starter clues uninformative.
      if (solution.any((row) => row.every((cell) => cell) ||
          row.every((cell) => !cell))) {
        continue;
      }
      var hasBlankOrSolidColumn = false;
      for (var column = 0; column < _width; column++) {
        final values = <bool>[
          for (var row = 0; row < _height; row++) solution[row][column],
        ];
        if (values.every((cell) => cell) ||
            values.every((cell) => !cell)) {
          hasBlankOrSolidColumn = true;
          break;
        }
      }
      if (hasBlankOrSolidColumn) continue;

      final rowClues = solution.map(_lineClues).toList();
      final columnClues = List<List<int>>.generate(_width, (column) {
        return _lineClues(<bool>[
          for (var row = 0; row < _height; row++) solution[row][column],
        ]);
      });
      final puzzle = NonogramPuzzle(
        width: _width,
        height: _height,
        rowClues: rowClues,
        columnClues: columnClues,
        solution: solution,
      );

      if (countSolutions(puzzle) != 1) continue;
      final fingerprint = jsonEncode(<Object?>[rowClues, columnClues]);
      if (!seen.add(fingerprint)) continue;

      return GeneratedNonogramStage(
        stageNumber: number,
        stageId:
            'nonogram.standard.generated.${number.toString().padLeft(3, '0')}',
        difficulty: difficulty,
        seed: seed,
        densityPercent: density,
        puzzle: puzzle,
      );
    }

    throw StateError('Unable to generate a unique Nonogram for stage $number.');
  }

  (int, String) _tier(int number) {
    if (number <= 100) return (48, 'beginner');
    if (number <= 200) return (45, 'easy');
    if (number <= 300) return (52, 'medium');
    if (number <= 400) return (40, 'advanced');
    return (56, 'expert');
  }

  int _seedFor(int number, int attempt) {
    final stagePart = (number * _stageMultiplier) & _mask32;
    final retryPart = (attempt * _retryMultiplier) & _mask32;
    final seed = (_seedBase ^ stagePart ^ retryPart) & _mask32;
    return seed == 0 ? 0x9E3779B9 : seed;
  }

  List<int> _patternsForClue(List<int> clue, int length) {
    return <int>[
      for (var mask = 0; mask < (1 << length); mask++)
        if (_same(_lineClues(List<bool>.generate(
          length,
          (index) => (mask & (1 << index)) != 0,
        )), clue))
          mask,
    ];
  }

  List<int> _lineClues(List<bool> line) {
    final clues = <int>[];
    var run = 0;
    for (final filled in line) {
      if (filled) {
        run++;
      } else if (run > 0) {
        clues.add(run);
        run = 0;
      }
    }
    if (run > 0) clues.add(run);
    return clues;
  }

  bool _same(List<int> first, List<int> second) {
    if (first.length != second.length) return false;
    for (var index = 0; index < first.length; index++) {
      if (first[index] != second[index]) return false;
    }
    return true;
  }
}

class _NonogramXorShift32 {
  _NonogramXorShift32(int seed) : _state = seed & 0xFFFFFFFF;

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
}
