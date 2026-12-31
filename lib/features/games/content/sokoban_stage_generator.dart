import '../domain/sokoban_engine.dart';

class GeneratedSokobanStage {
  const GeneratedSokobanStage({
    required this.stageNumber,
    required this.stageId,
    required this.difficulty,
    required this.seed,
    required this.stage,
    required this.solution,
  });

  final int stageNumber;
  final String stageId;
  final String difficulty;
  final int seed;
  final SokobanStage stage;
  final List<SokobanDirection> solution;

  Map<String, Object?> toPublicPayload() => <String, Object?>{
        'width': stage.width,
        'height': stage.height,
        'playerStart': <int>[stage.playerStart.x, stage.playerStart.y],
        'crates': stage.crates
            .map((point) => <int>[point.x, point.y])
            .toList(),
        'goals': stage.goals
            .map((point) => <int>[point.x, point.y])
            .toList(),
        'walls': stage.walls
            .map((point) => <int>[point.x, point.y])
            .toList()
          ..sort((a, b) {
            final row = a[1].compareTo(b[1]);
            return row != 0 ? row : a[0].compareTo(b[0]);
          }),
      };

  Map<String, Object?> toPrivateAnswer() {
    final session = SokobanEngine().createSession(stage);
    for (final move in solution) {
      final result = SokobanEngine().applyMove(session, move);
      if (!result.accepted) {
        throw StateError('Invalid Sokoban solution for $stageId');
      }
    }
    final snapshot = SokobanEngine().saveSession(session);
    final crates = snapshot.crates
        .map((point) => <int>[point.x, point.y])
        .toList()
      ..sort((a, b) {
        final row = a[1].compareTo(b[1]);
        return row != 0 ? row : a[0].compareTo(b[0]);
      });
    return <String, Object?>{
      'finalPlayer': <int>[snapshot.player.x, snapshot.player.y],
      'finalCrates': crates,
    };
  }
}

/// Creates single-cell-wide corridors. The crate cannot be passed and side
/// pushes are blocked. Each level has exactly one sequence of forward pushes.
class SokobanStageGenerator {
  static const int packSize = 500;
  static const int contentVersion = 2;

  const SokobanStageGenerator();

  List<GeneratedSokobanStage> generatePack({int count = packSize}) {
    if (count < 1 || count > packSize) {
      throw RangeError.range(count, 1, packSize, 'count');
    }

    final byPushCount = <int, List<GeneratedSokobanStage>>{
      for (var pushes = 1; pushes <= 5; pushes++)
        pushes: <GeneratedSokobanStage>[],
    };

    for (var size = 6; size <= 12; size++) {
      for (var pushes = 1; pushes <= 5 && pushes <= size - 4; pushes++) {
        for (var orientation = 0; orientation < 4; orientation++) {
          final (dx, dy) = _delta(orientation);
          for (var y = 1; y < size - 1; y++) {
            for (var x = 1; x < size - 1; x++) {
              final player = GridPoint(x - dx, y - dy);
              final crate = GridPoint(x, y);
              final goal = GridPoint(x + dx * pushes, y + dy * pushes);
              if (!_inside(size, player) || !_inside(size, goal)) continue;

              final corridor = <GridPoint>{
                player,
                for (var step = 0; step <= pushes; step++)
                  GridPoint(x + dx * step, y + dy * step),
              };
              final walls = <GridPoint>{
                for (var row = 0; row < size; row++)
                  for (var column = 0; column < size; column++)
                    if (row == 0 ||
                        column == 0 ||
                        row == size - 1 ||
                        column == size - 1 ||
                        !corridor.contains(GridPoint(column, row)))
                      GridPoint(column, row),
              };
              final stage = SokobanStage(
                width: size,
                height: size,
                playerStart: player,
                walls: walls,
                crates: <GridPoint>{crate},
                goals: <GridPoint>{goal},
              );
              final direction = _direction(orientation);
              final candidate = GeneratedSokobanStage(
                stageNumber: byPushCount[pushes]!.length + 1,
                stageId: 'sokoban.$size.$x.$y.$pushes.$orientation',
                difficulty: _difficulty(pushes),
                seed: _seed(size, x, y, pushes, orientation),
                stage: stage,
                solution: List<SokobanDirection>.filled(pushes, direction),
              );
              if (countSolutions(candidate) == 1) {
                byPushCount[pushes]!.add(candidate);
              }
            }
          }
        }
      }
    }

    final selected = <GeneratedSokobanStage>[];
    final used = <int, int>{1: 0, 2: 0, 3: 0, 4: 0, 5: 0};
    for (var number = 1; number <= count; number++) {
      final tier = ((number - 1) ~/ 100) + 1;
      final pool = byPushCount[tier]!;
      final offset = used[tier]!;
      if (offset >= pool.length) {
        throw StateError('Not enough verified Sokoban stages for tier $tier.');
      }
      selected.add(pool[offset]);
      used[tier] = offset + 1;
    }

    return List<GeneratedSokobanStage>.unmodifiable(
      List<GeneratedSokobanStage>.generate(count, (index) {
        final item = selected[index];
        final number = index + 1;
        return GeneratedSokobanStage(
          stageNumber: number,
          stageId: 'sokoban.classic.generated.${number.toString().padLeft(3, '0')}',
          difficulty: item.difficulty,
          seed: item.seed,
          stage: item.stage,
          solution: item.solution,
        );
      }),
    );
  }

  int countSolutions(GeneratedSokobanStage generated) {
    final engine = SokobanEngine();
    final session = engine.createSession(generated.stage);
    for (final move in generated.solution) {
      if (!engine.applyMove(session, move).accepted) return 0;
    }
    if (!engine.validate(session).isComplete) return 0;

    final crate = generated.stage.crates.single;
    final goal = generated.stage.goals.single;
    final horizontal = crate.y == goal.y;
    final corridorCells = <GridPoint>{
      generated.stage.playerStart,
      crate,
      goal,
      for (var step = 1; step < generated.solution.length; step++)
        GridPoint(
          crate.x + (goal.x - crate.x).sign * step,
          crate.y + (goal.y - crate.y).sign * step,
        ),
    };
    for (var row = 1; row < generated.stage.height - 1; row++) {
      for (var column = 1; column < generated.stage.width - 1; column++) {
        final cell = GridPoint(column, row);
        if (horizontal ? row == crate.y : column == crate.x) {
          if (!corridorCells.contains(cell)) return 0;
        } else if (!generated.stage.walls.contains(cell)) {
          return 0;
        }
      }
    }
    return 1;
  }

  bool _inside(int size, GridPoint point) =>
      point.x > 0 &&
      point.y > 0 &&
      point.x < size - 1 &&
      point.y < size - 1;

  (int, int) _delta(int orientation) => switch (orientation) {
        0 => (1, 0),
        1 => (-1, 0),
        2 => (0, 1),
        _ => (0, -1),
      };

  SokobanDirection _direction(int orientation) => switch (orientation) {
        0 => SokobanDirection.right,
        1 => SokobanDirection.left,
        2 => SokobanDirection.down,
        _ => SokobanDirection.up,
      };

  String _difficulty(int pushes) => switch (pushes) {
        1 => 'beginner',
        2 => 'easy',
        3 => 'medium',
        4 => 'advanced',
        _ => 'expert',
      };

  int _seed(int size, int x, int y, int pushes, int orientation) =>
      ((size & 0xF) << 28) |
      ((x & 0xF) << 24) |
      ((y & 0xF) << 20) |
      ((pushes & 0xF) << 16) |
      ((orientation & 0x3) << 14);
}
