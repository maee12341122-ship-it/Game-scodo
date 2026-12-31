import 'package:flutter_test/flutter_test.dart';
import 'package:mind_orbit/features/games/domain/kakuro_engine.dart';

void main() {
  KakuroPuzzle createPuzzle() => KakuroPuzzle(
        width: 2,
        height: 1,
        runs: <KakuroRun>[
          KakuroRun(
            direction: KakuroRunDirection.across,
            target: 3,
            cells: const <KakuroCell>[
              KakuroCell(0, 0),
              KakuroCell(0, 1),
            ],
          ),
          KakuroRun(
            direction: KakuroRunDirection.down,
            target: 1,
            cells: const <KakuroCell>[KakuroCell(0, 0)],
          ),
          KakuroRun(
            direction: KakuroRunDirection.down,
            target: 2,
            cells: const <KakuroCell>[KakuroCell(0, 1)],
          ),
        ],
      );

  test('checks crossing sums and unique digits', () {
    final engine = KakuroEngine();
    final session = engine.createSession(createPuzzle());

    expect(engine.applyMove(session, const KakuroMove(0, 0, 1)).accepted, isTrue);
    expect(engine.applyMove(session, const KakuroMove(0, 1, 1)).accepted, isFalse);
    expect(engine.applyMove(session, const KakuroMove(0, 1, 2)).accepted, isTrue);
    expect(engine.validate(session).isComplete, isTrue);
  });

  test('restores an unfinished Kakuro board', () {
    final engine = KakuroEngine();
    final session = engine.createSession(createPuzzle());
    engine.applyMove(session, const KakuroMove(0, 0, 1));

    final restored = engine.restoreSession(engine.saveSession(session));
    expect(restored.board[0], <int>[1, 0]);
    expect(restored.moves, 1);
  });

  test('rejects a run target outside unique-digit bounds', () {
    expect(
      () => KakuroRun(
        direction: KakuroRunDirection.across,
        target: 2,
        cells: const <KakuroCell>[
          KakuroCell(0, 0),
          KakuroCell(0, 1),
        ],
      ),
      throwsArgumentError,
    );
  });
}
