import '../domain/laser_lab_engine.dart';

class GeneratedLaserStage {
  const GeneratedLaserStage({
    required this.stageNumber,
    required this.stageId,
    required this.difficulty,
    required this.seed,
    required this.puzzle,
    required this.solutionMirror,
  });

  final int stageNumber;
  final String stageId;
  final String difficulty;
  final int seed;
  final LaserPuzzle puzzle;
  final LaserMirror solutionMirror;

  Map<String, Object?> toPublicPayload() => <String, Object?>{
        'width': puzzle.width,
        'height': puzzle.height,
        'source': <String, int>{
          'row': puzzle.source.row,
          'column': puzzle.source.column,
        },
        'direction': 'right',
        'target': <String, int>{
          'row': puzzle.target.row,
          'column': puzzle.target.column,
        },
        'mirrors': puzzle.mirrors.entries
            .map((entry) => <String, Object>{
                  'row': entry.key.row,
                  'column': entry.key.column,
                  'orientation': entry.value == LaserMirror.slash
                      ? 'slash'
                      : 'backslash',
                })
            .toList(),
        'walls': <List<int>>[],
      };

  Map<String, Object?> toPrivateAnswer() => <String, Object?>{
        'mirrors': <Map<String, Object>>[
          <String, Object>{
            'row': puzzle.source.row,
            'column': puzzle.target.column,
            'orientation': solutionMirror == LaserMirror.slash
                ? 'slash'
                : 'backslash',
          },
        ],
      };
}

/// Generates one-mirror reflection stages. The initial mirror is always the
/// wrong orientation, and the engine confirms that exactly one of its two
/// orientations reaches the target.
class LaserLabStageGenerator {
  static const int packSize = 500;
  static const int contentVersion = 2;

  const LaserLabStageGenerator();

  List<GeneratedLaserStage> generatePack({int count = packSize}) {
    if (count < 1 || count > packSize) {
      throw RangeError.range(count, 1, packSize, 'count');
    }

    final candidates = <GeneratedLaserStage>[];
    for (var size = 4; size <= 12; size++) {
      for (var row = 1; row < size - 1; row++) {
        for (var column = 1; column < size - 1; column++) {
          for (final solution in <LaserMirror>[
            LaserMirror.slash,
            LaserMirror.backslash,
          ]) {
            final targetRow = solution == LaserMirror.slash
                ? row - 1
                : row + 1;
            final initial = solution == LaserMirror.slash
                ? LaserMirror.backslash
                : LaserMirror.slash;
            final mirrorCell = LaserCell(row, column);
            final puzzle = LaserPuzzle(
              width: size,
              height: size,
              source: LaserCell(row, 0),
              direction: LaserDirection.right,
              target: LaserCell(targetRow, column),
              mirrors: <LaserCell, LaserMirror>{
                mirrorCell: initial,
              },
              walls: const <LaserCell>{},
            );
            final number = candidates.length + 1;
            final stage = GeneratedLaserStage(
              stageNumber: number,
              stageId:
                  'laser_lab.reflect.generated.${number.toString().padLeft(3, '0')}',
              difficulty: _difficulty(size),
              seed: _seed(size, row, column, solution),
              puzzle: puzzle,
              solutionMirror: solution,
            );
            if (countSolutions(stage) != 1) continue;
            candidates.add(stage);
          }
        }
      }
    }

    if (candidates.length < count) {
      throw StateError(
        'Only ${candidates.length} uniquely solvable Laser Lab stages found.',
      );
    }
    final selected = candidates.take(count).toList();
    return List<GeneratedLaserStage>.unmodifiable(
      List<GeneratedLaserStage>.generate(selected.length, (index) {
        final stage = selected[index];
        return GeneratedLaserStage(
          stageNumber: index + 1,
          stageId:
              'laser_lab.reflect.generated.${(index + 1).toString().padLeft(3, '0')}',
          difficulty: stage.difficulty,
          seed: stage.seed,
          puzzle: stage.puzzle,
          solutionMirror: stage.solutionMirror,
        );
      }),
    );
  }

  int countSolutions(GeneratedLaserStage stage) {
    var count = 0;
    for (final orientation in <LaserMirror>[
      LaserMirror.slash,
      LaserMirror.backslash,
    ]) {
      final cell = stage.puzzle.mirrors.keys.single;
      final session = LaserSession(
        puzzle: stage.puzzle,
        mirrors: <LaserCell, LaserMirror>{cell: orientation},
      );
      if (LaserLabEngine().validate(session).isComplete) count++;
    }
    return count;
  }

  String _difficulty(int size) => switch (size) {
        <= 5 => 'beginner',
        <= 7 => 'easy',
        <= 9 => 'medium',
        <= 11 => 'advanced',
        _ => 'expert',
      };

  int _seed(int size, int row, int column, LaserMirror solution) =>
      (size << 24) | (row << 16) | (column << 1) |
      (solution == LaserMirror.slash ? 0 : 1);
}
