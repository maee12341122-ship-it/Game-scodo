import 'package:flutter_test/flutter_test.dart';
import 'package:mind_orbit/features/games/domain/nonogram_engine.dart';

void main() {
  test('validates a completed nonogram from both row and column clues', () {
    final puzzle = NonogramPuzzle(
      width: 2,
      height: 2,
      rowClues: const <List<int>>[<int>[1], <int>[1]],
      columnClues: const <List<int>>[<int>[1], <int>[1]],
      solution: const <List<bool>>[
        <bool>[true, false],
        <bool>[false, true],
      ],
    );
    final engine = NonogramEngine();
    final session = engine.createSession(puzzle);

    engine.applyMove(session, const NonogramMove(0, 0, 1));
    engine.applyMove(session, const NonogramMove(0, 1, -1));
    engine.applyMove(session, const NonogramMove(1, 0, -1));
    engine.applyMove(session, const NonogramMove(1, 1, 1));

    expect(engine.validate(session).isComplete, isTrue);
  });

  test('rejects a stage whose supplied solution does not match clues', () {
    expect(
      () => NonogramPuzzle(
        width: 2,
        height: 1,
        rowClues: const <List<int>>[<int>[2]],
        columnClues: const <List<int>>[<int>[1], <int>[1]],
        solution: const <List<bool>>[<bool>[true, false]],
      ),
      throwsArgumentError,
    );
  });

  test('save and restore retains marked cells', () {
    final puzzle = NonogramPuzzle(
      width: 2,
      height: 1,
      rowClues: const <List<int>>[<int>[1]],
      columnClues: const <List<int>>[<int>[1], <int>[]],
      solution: const <List<bool>>[<bool>[true, false]],
    );
    final engine = NonogramEngine();
    final session = engine.createSession(puzzle);
    engine.applyMove(session, const NonogramMove(0, 0, 1));
    final restored = engine.restoreSession(engine.saveSession(session));
    expect(restored.board[0], <int>[1, 0]);
    expect(restored.moves, 1);
  });
}
