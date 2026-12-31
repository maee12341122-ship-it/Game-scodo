import 'package:flutter_test/flutter_test.dart';
import 'package:mind_orbit/features/games/content/laser_lab_stage_generator.dart';
import 'package:mind_orbit/features/games/content/tangram_stage_generator.dart';
import 'package:mind_orbit/features/games/domain/engine_contract.dart';
import 'package:mind_orbit/features/games/domain/futoshiki_engine.dart';
import 'package:mind_orbit/features/games/domain/kakuro_engine.dart';
import 'package:mind_orbit/features/games/domain/laser_lab_engine.dart';
import 'package:mind_orbit/features/games/domain/memory_match_engine.dart';
import 'package:mind_orbit/features/games/domain/skyscrapers_engine.dart';
import 'package:mind_orbit/features/games/domain/tangram_engine.dart';

void main() {
  group('game-specific hint providers', () {
    test('Kakuro returns a digit consistent with both crossing runs', () {
      final puzzle = KakuroPuzzle(
        width: 2,
        height: 1,
        runs: <KakuroRun>[
          KakuroRun(
            direction: KakuroRunDirection.across,
            target: 3,
            cells: const <KakuroCell>[KakuroCell(0, 0), KakuroCell(0, 1)],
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
      final engine = KakuroEngine();
      final session = engine.createSession(puzzle);

      final hint = engine.generateHint(session, HintLevel.direction);

      expect(hint.available, isTrue);
      expect(hint.row, 0);
      expect(hint.column, 0);
      expect(hint.value, 1);
      expect(engine.applyMove(session, KakuroMove(0, 0, hint.value!)).accepted, isTrue);
    });

    test('Futoshiki reveal is taken from a constraint-valid solution', () {
      final puzzle = FutoshikiPuzzle(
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
      final engine = FutoshikiEngine();
      final session = engine.createSession(puzzle);

      final hint = engine.generateHint(session, HintLevel.reveal);

      expect(hint.available, isTrue);
      expect(hint.row, 0);
      expect(hint.column, 1);
      expect(hint.value, 2);
      expect(engine.applyMove(session, FutoshikiMove(0, 1, hint.value!)).accepted, isTrue);
    });

    test('Skyscrapers reveal respects Latin and edge visibility constraints', () {
      final puzzle = SkyscrapersPuzzle(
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
      final engine = SkyscrapersEngine();
      final session = engine.createSession(puzzle);

      final hint = engine.generateHint(session, HintLevel.reveal);

      expect(hint.available, isTrue);
      expect(hint.value, 2);
      expect(engine.applyMove(
        session,
        SkyscrapersMove(hint.row!, hint.column!, hint.value!),
      ).accepted, isTrue);
    });

    test('Laser Lab finds the mirror flip that reaches the target', () {
      final generated = const LaserLabStageGenerator()
          .generatePack(count: 1)
          .single;
      final engine = LaserLabEngine();
      final session = engine.createSession(generated.puzzle);

      final hint = engine.generateHint(session, HintLevel.direction);

      expect(hint.available, isTrue);
      expect(hint.message, 'laser_flip_mirror');
      expect(hint.row, isNotNull);
      expect(hint.column, isNotNull);
      expect(hint.detail, contains('اقلب'));
      final result = engine.applyMove(
        session,
        LaserMove(LaserCell(hint.row!, hint.column!)),
      );
      expect(result.accepted, isTrue);
      expect(engine.validate(session).isComplete, isTrue);
    });

    test('Memory Match reveal identifies a matching unclaimed pair', () {
      final stage = MemoryMatchStage(
        cards: const <String>['star', 'moon', 'star', 'moon'],
        pairCount: 2,
      );
      final engine = MemoryMatchEngine();
      final session = engine.createSession(stage);

      final hint = engine.generateHint(session, HintLevel.reveal);

      expect(hint.available, isTrue);
      expect(hint.row, 0);
      expect(hint.value, 2);
      expect(hint.detail, contains('1'));
      expect(hint.detail, contains('3'));
    });

    test('Tangram identifies a piece that is not placed yet', () {
      final generated = const TangramStageGenerator()
          .generatePack(count: 1)
          .single;
      final engine = TangramEngine();
      final session = engine.createSession(generated.puzzle);

      final hint = engine.generateHint(session, HintLevel.direction);

      expect(hint.available, isTrue);
      expect(hint.detail, contains('قطعة'));
      expect(hint.value, 0);
    });
  });
}
