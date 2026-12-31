import 'package:flutter_test/flutter_test.dart';
import 'package:mind_orbit/features/games/domain/shikaku_engine.dart';

void main() {
  ShikakuPuzzle puzzle() => ShikakuPuzzle(
        width: 2,
        height: 2,
        clues: const <ShikakuClue>[
          ShikakuClue(cell: ShikakuCell(0, 0), area: 2),
          ShikakuClue(cell: ShikakuCell(1, 1), area: 2),
        ],
      );

  test('partitions the board into clue-sized rectangles', () {
    final engine = ShikakuEngine();
    final session = engine.createSession(puzzle());

    expect(
      engine.applyMove(
        session,
        const ShikakuMove(top: 0, left: 0, height: 1, width: 2),
      ).accepted,
      isTrue,
    );
    expect(
      engine.applyMove(
        session,
        const ShikakuMove(top: 1, left: 0, height: 1, width: 2),
      ).accepted,
      isTrue,
    );
    expect(engine.validate(session).isComplete, isTrue);
  });

  test('rejects wrong area and overlapping rectangles', () {
    final engine = ShikakuEngine();
    final session = engine.createSession(puzzle());

    expect(
      engine.applyMove(
        session,
        const ShikakuMove(top: 0, left: 0, height: 2, width: 2),
      ).accepted,
      isFalse,
    );
    engine.applyMove(
      session,
      const ShikakuMove(top: 0, left: 0, height: 1, width: 2),
    );
    expect(
      engine.applyMove(
        session,
        const ShikakuMove(top: 0, left: 1, height: 2, width: 1),
      ).accepted,
      isFalse,
    );
  });

  test('snapshot restores placed rectangles', () {
    final engine = ShikakuEngine();
    final session = engine.createSession(puzzle());
    engine.applyMove(
      session,
      const ShikakuMove(top: 0, left: 0, height: 1, width: 2),
    );
    final restored = engine.restoreSession(engine.saveSession(session));
    expect(restored.rectangles, hasLength(1));
    expect(restored.moves, 1);
  });
}
