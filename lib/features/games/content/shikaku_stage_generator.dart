import 'dart:convert';

import '../domain/shikaku_engine.dart';

class GeneratedShikakuStage {
  const GeneratedShikakuStage({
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
  final ShikakuPuzzle puzzle;
  final List<ShikakuRectangle> solution;

  Map<String, Object?> toPublicPayload() => <String, Object?>{
        'width': puzzle.width,
        'height': puzzle.height,
        'clues': puzzle.clues
            .map((clue) => <String, int>{
                  'row': clue.cell.row,
                  'column': clue.cell.column,
                  'area': clue.area,
                })
            .toList(),
      };

  List<Map<String, int>> toPrivateAnswer() => solution
      .map((rectangle) => <String, int>{
            'top': rectangle.top,
            'left': rectangle.left,
            'height': rectangle.height,
            'width': rectangle.width,
          })
      .toList()
    ..sort((a, b) {
      final row = a['top']!.compareTo(b['top']!);
      return row != 0 ? row : a['left']!.compareTo(b['left']!);
    });
}

/// Builds a 5×5 partition, places one area clue per rectangle, and accepts
/// the puzzle only if the rectangle exact-cover solver finds one solution.
class ShikakuStageGenerator {
  static const int packSize = 500;
  static const int contentVersion = 2;
  static const int width = 5;
  static const int height = 5;
  static const int cellCount = width * height;
  static const int fullMask = (1 << cellCount) - 1;
  static const int _mask32 = 0xFFFFFFFF;
  static const int _seedBase = 0x5A1CA2E5;
  static const int _stageMultiplier = 0x9E3779B9;
  static const int _retryMultiplier = 0x85EBCA6B;

  const ShikakuStageGenerator();

  List<GeneratedShikakuStage> generatePack({int count = packSize}) {
    if (count < 1 || count > packSize) {
      throw RangeError.range(count, 1, packSize, 'count');
    }
    final seen = <String>{};
    final stages = <GeneratedShikakuStage>[];
    for (var number = 1; number <= count; number++) {
      stages.add(_generateUnique(number, seen));
    }
    return List<GeneratedShikakuStage>.unmodifiable(stages);
  }

  GeneratedShikakuStage _generateUnique(int number, Set<String> seen) {
    final (rectangleCount, difficulty) = _tier(number);
    for (var attempt = 0; attempt < 10000; attempt++) {
      final seed = _seedFor(number, attempt);
      final random = _ShikakuXorShift32(seed);
      final partition = _randomPartition(random, rectangleCount);
      if (partition == null) continue;

      final clues = <ShikakuClue>[];
      for (final rectangle in partition) {
        final row = rectangle.top +
            random.nextInt(rectangle.height);
        final column = rectangle.left +
            random.nextInt(rectangle.width);
        clues.add(ShikakuClue(
          cell: ShikakuCell(row, column),
          area: rectangle.area,
        ));
      }
      clues.sort((a, b) {
        final row = a.cell.row.compareTo(b.cell.row);
        return row != 0 ? row : a.cell.column.compareTo(b.cell.column);
      });

      final puzzle = ShikakuPuzzle(
        width: width,
        height: height,
        clues: clues,
      );
      if (countSolutions(puzzle) != 1) continue;

      final fingerprint = jsonEncode(clues
          .map((clue) => <int>[
                clue.cell.row,
                clue.cell.column,
                clue.area,
              ])
          .toList());
      if (!seen.add(fingerprint)) continue;

      return GeneratedShikakuStage(
        stageNumber: number,
        stageId:
            'shikaku.rectangles.generated.${number.toString().padLeft(3, '0')}',
        difficulty: difficulty,
        seed: seed,
        puzzle: puzzle,
        solution: List<ShikakuRectangle>.unmodifiable(partition),
      );
    }
    throw StateError('Unable to generate a unique Shikaku stage $number.');
  }

  (int, String) _tier(int number) {
    if (number <= 100) return (4, 'beginner');
    if (number <= 200) return (5, 'easy');
    if (number <= 300) return (6, 'medium');
    if (number <= 400) return (7, 'advanced');
    return (8, 'expert');
  }

  int _seedFor(int number, int attempt) {
    final stagePart = (number * _stageMultiplier) & _mask32;
    final retryPart = (attempt * _retryMultiplier) & _mask32;
    final seed = (_seedBase ^ stagePart ^ retryPart) & _mask32;
    return seed == 0 ? 0x9E3779B9 : seed;
  }

  List<ShikakuRectangle>? _randomPartition(
    _ShikakuXorShift32 random,
    int targetCount,
  ) {
    final occupied = List<bool>.filled(cellCount, false);
    final rectangles = <ShikakuRectangle>[];

    bool fill() {
      if (rectangles.length == targetCount) {
        return occupied.every((cell) => cell);
      }
      var first = -1;
      for (var index = 0; index < cellCount; index++) {
        if (!occupied[index]) {
          first = index;
          break;
        }
      }
      if (first < 0) return false;

      final top = first ~/ width;
      final left = first % width;
      final candidates = <ShikakuRectangle>[];
      for (var h = 1; h <= height - top; h++) {
        for (var w = 1; w <= width - left; w++) {
          if (h * w < 2) continue;
          var valid = true;
          for (var row = top; row < top + h && valid; row++) {
            for (var column = left; column < left + w; column++) {
              if (occupied[row * width + column]) {
                valid = false;
                break;
              }
            }
          }
          if (valid) {
            candidates.add(ShikakuRectangle(
              top: top,
              left: left,
              height: h,
              width: w,
            ));
          }
        }
      }

      for (final rectangle in random.shuffle(candidates)) {
        _setRectangle(occupied, rectangle, true);
        rectangles.add(rectangle);
        if (fill()) return true;
        rectangles.removeLast();
        _setRectangle(occupied, rectangle, false);
      }
      return false;
    }

    return fill() ? List<ShikakuRectangle>.from(rectangles) : null;
  }

  void _setRectangle(
    List<bool> occupied,
    ShikakuRectangle rectangle,
    bool value,
  ) {
    for (var row = rectangle.top;
        row < rectangle.top + rectangle.height;
        row++) {
      for (var column = rectangle.left;
          column < rectangle.left + rectangle.width;
          column++) {
        occupied[row * width + column] = value;
      }
    }
  }

  int countSolutions(ShikakuPuzzle puzzle, {int limit = 2}) {
    if (limit < 1) throw ArgumentError.value(limit, 'limit');
    final options = <List<_ShikakuCandidate>>[];

    for (var clueIndex = 0; clueIndex < puzzle.clues.length; clueIndex++) {
      final clue = puzzle.clues[clueIndex];
      final candidates = <_ShikakuCandidate>[];
      for (var top = 0; top <= clue.cell.row; top++) {
        for (var left = 0; left <= clue.cell.column; left++) {
          for (var rectHeight = 1;
              top + rectHeight <= puzzle.height;
              rectHeight++) {
            for (var rectWidth = 1;
                left + rectWidth <= puzzle.width;
                rectWidth++) {
              if (rectHeight * rectWidth != clue.area) continue;
              final rectangle = ShikakuRectangle(
                top: top,
                left: left,
                height: rectHeight,
                width: rectWidth,
              );
              if (!rectangle.contains(clue.cell)) continue;

              var containsOnlyOwnClue = true;
              for (var otherIndex = 0;
                  otherIndex < puzzle.clues.length;
                  otherIndex++) {
                if (otherIndex == clueIndex) continue;
                if (rectangle.contains(puzzle.clues[otherIndex].cell)) {
                  containsOnlyOwnClue = false;
                  break;
                }
              }
              if (!containsOnlyOwnClue) continue;

              var mask = 0;
              for (var row = top; row < top + rectHeight; row++) {
                for (var column = left;
                    column < left + rectWidth;
                    column++) {
                  mask |= 1 << (row * puzzle.width + column);
                }
              }
              candidates.add(_ShikakuCandidate(rectangle, mask));
            }
          }
        }
      }
      if (candidates.isEmpty) return 0;
      options.add(candidates);
    }

    final order = List<int>.generate(options.length, (index) => index)
      ..sort((a, b) => options[a].length.compareTo(options[b].length));
    var solutions = 0;

    void search(int depth, int occupiedMask) {
      if (solutions >= limit) return;
      if (depth == order.length) {
        if (occupiedMask == fullMask) solutions++;
        return;
      }
      final clueIndex = order[depth];
      for (final candidate in options[clueIndex]) {
        if ((occupiedMask & candidate.mask) != 0) continue;
        search(depth + 1, occupiedMask | candidate.mask);
        if (solutions >= limit) return;
      }
    }

    search(0, 0);
    return solutions;
  }
}

class _ShikakuCandidate {
  const _ShikakuCandidate(this.rectangle, this.mask);
  final ShikakuRectangle rectangle;
  final int mask;
}

class _ShikakuXorShift32 {
  _ShikakuXorShift32(int seed) : _state = seed & 0xFFFFFFFF;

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
