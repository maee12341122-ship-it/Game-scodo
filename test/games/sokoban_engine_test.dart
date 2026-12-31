import 'package:flutter_test/flutter_test.dart';
import 'package:mind_orbit/features/games/domain/sokoban_engine.dart';
import 'package:mind_orbit/features/games/domain/engine_contract.dart';

void main() {
  test('player pushes a crate onto a goal and completes the stage', () {
    final stage = SokobanStage(
      width: 5,
      height: 3,
      playerStart: const GridPoint(1, 1),
      walls: <GridPoint>{
        const GridPoint(0, 0), const GridPoint(1, 0), const GridPoint(2, 0),
        const GridPoint(3, 0), const GridPoint(4, 0), const GridPoint(0, 2),
        const GridPoint(1, 2), const GridPoint(2, 2), const GridPoint(3, 2),
        const GridPoint(4, 2),
      },
      crates: <GridPoint>{const GridPoint(2, 1)},
      goals: <GridPoint>{const GridPoint(3, 1)},
    );
    final engine = SokobanEngine();
    final session = engine.createSession(stage);
    final move = engine.applyMove(session, SokobanDirection.right);
    expect(move.accepted, isTrue);
    expect(session.isComplete, isTrue);
    expect(engine.finish(session).completed, isTrue);
  });

  test('generates a verified first move for Sokoban hints', () {
    final stage = SokobanStage(
      width: 5,
      height: 3,
      playerStart: const GridPoint(1, 1),
      walls: <GridPoint>{
        for (var x = 0; x < 5; x++) ...<GridPoint>{
          GridPoint(x, 0),
          GridPoint(x, 2),
        },
      },
      crates: <GridPoint>{const GridPoint(2, 1)},
      goals: <GridPoint>{const GridPoint(3, 1)},
    );
    final engine = SokobanEngine();
    final session = engine.createSession(stage);
    final hint = engine.generateHint(session, HintLevel.direction);

    expect(hint.available, isTrue);
    expect(hint.message, 'sokoban_next_move');
    expect(hint.detail, contains('يمين'));
    expect(hint.row, 1);
    expect(hint.column, 2);
    expect(engine.applyMove(session, SokobanDirection.right).accepted, isTrue);
    expect(session.isComplete, isTrue);
  });

  test('blocks pushing a crate into a wall', () {
    final stage = SokobanStage(
      width: 5,
      height: 5,
      playerStart: const GridPoint(1, 2),
      walls: <GridPoint>{const GridPoint(4, 2)},
      crates: <GridPoint>{const GridPoint(2, 2), const GridPoint(3, 2)},
      goals: <GridPoint>{const GridPoint(0, 4), const GridPoint(4, 4)},
    );
    final engine = SokobanEngine();
    final session = engine.createSession(stage);
    final result = engine.applyMove(session, SokobanDirection.right);
    expect(result.accepted, isFalse);
    expect(session.player, const GridPoint(1, 2));
    expect(session.crates, contains(const GridPoint(2, 2)));
  });

  test('snapshot restores the player and crate positions', () {
    final stage = SokobanStage(
      width: 4,
      height: 4,
      playerStart: const GridPoint(1, 1),
      walls: <GridPoint>{},
      crates: <GridPoint>{const GridPoint(2, 2)},
      goals: <GridPoint>{const GridPoint(3, 3)},
    );
    final engine = SokobanEngine();
    final session = engine.createSession(stage);
    engine.applyMove(session, SokobanDirection.right);
    final restored = engine.restoreSession(engine.saveSession(session));
    expect(restored.player, const GridPoint(2, 1));
    expect(restored.crates, contains(const GridPoint(2, 2)));
  });
}
