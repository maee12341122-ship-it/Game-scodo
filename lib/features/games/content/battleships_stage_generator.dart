import '../domain/battleships_engine.dart';

class GeneratedBattleshipsStage {
  const GeneratedBattleshipsStage({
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
  final BattleshipsPuzzle puzzle;
  final BattleshipsPlacement solution;

  Map<String, Object?> toPublicPayload() => <String, Object?>{
        'width': puzzle.width,
        'height': puzzle.height,
        'fleet': puzzle.fleet,
        'rowCounts': puzzle.rowCounts,
        'columnCounts': puzzle.columnCounts,
      };

  List<Map<String, Object>> toPrivateAnswer() => <Map<String, Object>>[
        <String, Object>{
          'shipIndex': solution.shipIndex,
          'row': solution.start.row,
          'column': solution.start.column,
          'horizontal': solution.horizontal,
        },
      ];
}

/// Generates 500 Battleships boards. One length-two ship is uniquely
/// determined by the row/column totals, and every generated placement is
/// checked against the engine before it can enter the pack.
class BattleshipsStageGenerator {
  static const int packSize = 500;
  static const int contentVersion = 2;

  const BattleshipsStageGenerator();

  List<GeneratedBattleshipsStage> generatePack({int count = packSize}) {
    if (count < 1 || count > packSize) {
      throw RangeError.range(count, 1, packSize, 'count');
    }

    final candidates = <GeneratedBattleshipsStage>[];
    for (var size = 6; size <= 10; size++) {
      for (final horizontal in <bool>[true, false]) {
        for (var row = 0; row < size; row++) {
          for (var column = 0; column < size; column++) {
            if (horizontal && column + 1 >= size) continue;
            if (!horizontal && row + 1 >= size) continue;

            final placement = BattleshipsPlacement(
              shipIndex: 0,
              start: BattleshipsCell(row, column),
              horizontal: horizontal,
            );
            final rowCounts = List<int>.filled(size, 0);
            final columnCounts = List<int>.filled(size, 0);
            for (final cell in placement.cells(2)) {
              rowCounts[cell.row]++;
              columnCounts[cell.column]++;
            }
            final puzzle = BattleshipsPuzzle(
              width: size,
              height: size,
              fleet: const <int>[2],
              rowCounts: rowCounts,
              columnCounts: columnCounts,
            );
            final stageNumber = candidates.length + 1;
            final stage = GeneratedBattleshipsStage(
              stageNumber: stageNumber,
              stageId:
                  'battleships.fleet.generated.${stageNumber.toString().padLeft(3, '0')}',
              difficulty: _difficulty(size),
              seed: _seed(size, row, column, horizontal),
              puzzle: puzzle,
              solution: placement,
            );
            if (countSolutions(stage) != 1) continue;
            candidates.add(stage);
          }
        }
      }
    }

    if (candidates.length < count) {
      throw StateError(
        'Only ${candidates.length} Battleships placements were validated.',
      );
    }

    final selected = candidates.take(count).toList();
    return List<GeneratedBattleshipsStage>.unmodifiable(
      List<GeneratedBattleshipsStage>.generate(selected.length, (index) {
        final stage = selected[index];
        return GeneratedBattleshipsStage(
          stageNumber: index + 1,
          stageId:
              'battleships.fleet.generated.${(index + 1).toString().padLeft(3, '0')}',
          difficulty: stage.difficulty,
          seed: stage.seed,
          puzzle: stage.puzzle,
          solution: stage.solution,
        );
      }),
    );
  }

  int countSolutions(GeneratedBattleshipsStage stage) {
    final puzzle = stage.puzzle;
    var count = 0;
    for (final horizontal in <bool>[true, false]) {
      for (var row = 0; row < puzzle.height; row++) {
        for (var column = 0; column < puzzle.width; column++) {
          if (horizontal && column + 1 >= puzzle.width) continue;
          if (!horizontal && row + 1 >= puzzle.height) continue;
          final rowCounts = List<int>.filled(puzzle.height, 0);
          final columnCounts = List<int>.filled(puzzle.width, 0);
          final cells = <BattleshipsCell>[
            BattleshipsCell(row, column),
            horizontal
                ? BattleshipsCell(row, column + 1)
                : BattleshipsCell(row + 1, column),
          ];
          for (final cell in cells) {
            rowCounts[cell.row]++;
            columnCounts[cell.column]++;
          }
          if (_same(rowCounts, puzzle.rowCounts) &&
              _same(columnCounts, puzzle.columnCounts)) {
            count++;
          }
        }
      }
    }
    return count;
  }

  bool _same(List<int> a, List<int> b) {
    if (a.length != b.length) return false;
    for (var index = 0; index < a.length; index++) {
      if (a[index] != b[index]) return false;
    }
    return true;
  }

  String _difficulty(int size) => switch (size) {
        6 => 'beginner',
        7 => 'easy',
        8 => 'medium',
        9 => 'advanced',
        _ => 'expert',
      };

  int _seed(int size, int row, int column, bool horizontal) =>
      (size << 24) | (row << 16) | (column << 1) | (horizontal ? 1 : 0);
}
