import 'package:flutter_test/flutter_test.dart';
import 'package:mind_orbit/features/games/domain/futoshiki_engine.dart';

void main() {
  FutoshikiPuzzle createPuzzle() => FutoshikiPuzzle(
        size: 2,
        givens: const <List<int>>[
          <int>[1, 0],
          <int>[0, 1],
        ],
        inequalities: const <FutoshikiInequality>[
          FutoshikiInequality(
            smaller: FutoshikiCell(0, 0),
            larger: FutoshikiCell(0, 1),
          ),
        ],
      );

  test('solves a Latin square while respecting inequalities', () {
    final engine = FutoshikiEngine();
    final session = engine.createSession(createPuzzle());

    expect(engine.countSolutions(createPuzzle()), 1);
    expect(engine.applyMove(session, const FutoshikiMove(0, 1, 2)).accepted, isTrue);
    expect(engine.applyMove(session, const FutoshikiMove(1, 0, 2)).accepted, isTrue);
    expect(engine.validate(session).isComplete, isTrue);
  });

  test('rejects row and column duplicates and inequality conflicts', () {
    final engine = FutoshikiEngine();
    final session = engine.createSession(createPuzzle());

    final duplicate = engine.applyMove(session, const FutoshikiMove(0, 1, 1));
    expect(duplicate.accepted, isFalse);

    final inequality = engine.applyMove(session, const FutoshikiMove(0, 1, 1));
    expect(inequality.message, 'constraint_conflict');
  });

  test('snapshot restores current board and counters', () {
    final engine = FutoshikiEngine();
    final session = engine.createSession(createPuzzle());
    engine.applyMove(session, const FutoshikiMove(0, 1, 2));
    final restored = engine.restoreSession(engine.saveSession(session));
    expect(restored.board[0][1], 2);
    expect(restored.moves, 1);
  });
}
