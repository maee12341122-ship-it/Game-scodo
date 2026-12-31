import 'package:flutter_test/flutter_test.dart';
import 'package:mind_orbit/features/games/domain/skyscrapers_engine.dart';

void main() {
  SkyscrapersPuzzle puzzle() => SkyscrapersPuzzle(
        size: 3,
        givens: const <List<int>>[
          <int>[1, 0, 0],
          <int>[0, 0, 0],
          <int>[0, 0, 0],
        ],
        top: const <int>[3, 2, 1],
        bottom: const <int>[1, 2, 2],
        left: const <int>[3, 2, 1],
        right: const <int>[1, 2, 2],
      );

  test('checks Latin rows, columns and visibility from all edges', () {
    final engine = SkyscrapersEngine();
    final session = engine.createSession(puzzle());
    const solution = <List<int>>[
      <int>[1, 2, 3],
      <int>[2, 3, 1],
      <int>[3, 1, 2],
    ];
    for (var row = 0; row < 3; row++) {
      for (var column = 0; column < 3; column++) {
        if (session.board[row][column] == 0) {
          expect(
            engine.applyMove(
              session,
              SkyscrapersMove(row, column, solution[row][column]),
            ).accepted,
            isTrue,
          );
        }
      }
    }
    expect(engine.validate(session).isComplete, isTrue);
  });

  test('rejects duplicate heights in a row', () {
    final engine = SkyscrapersEngine();
    final session = engine.createSession(puzzle());
    final result = engine.applyMove(session, const SkyscrapersMove(0, 1, 1));
    expect(result.accepted, isFalse);
  });

  test('snapshot restores board values and counters', () {
    final engine = SkyscrapersEngine();
    final session = engine.createSession(puzzle());
    engine.applyMove(session, const SkyscrapersMove(0, 1, 2));
    final restored = engine.restoreSession(engine.saveSession(session));
    expect(restored.board[0][1], 2);
    expect(restored.moves, 1);
  });
}
