import 'package:flutter_test/flutter_test.dart';
import 'package:mind_orbit/features/games/content/skyscrapers_stage_generator.dart';
import 'package:mind_orbit/features/games/domain/skyscrapers_engine.dart';

void main() {
  test('generates 500 unique Skyscrapers stages with one solution each', () {
    const generator = SkyscrapersStageGenerator();
    final firstPack = generator.generatePack();
    final replayPack = generator.generatePack();
    final engine = SkyscrapersEngine();

    expect(firstPack, hasLength(500));
    expect(replayPack, hasLength(500));

    final seen = <String>{};
    final counts = <String, int>{};
    for (var index = 0; index < firstPack.length; index++) {
      final stage = firstPack[index];
      final replay = replayPack[index];
      expect(stage.stageNumber, index + 1);
      expect(stage.stageId, replay.stageId);
      expect(stage.seed, replay.seed);
      expect(stage.puzzle.givens, replay.puzzle.givens);
      expect(stage.puzzle.top, replay.puzzle.top);
      expect(stage.puzzle.bottom, replay.puzzle.bottom);
      expect(stage.puzzle.left, replay.puzzle.left);
      expect(stage.puzzle.right, replay.puzzle.right);

      final fingerprint = <String>[
        stage.puzzle.givens.map((row) => row.join()).join('|'),
        stage.puzzle.top.join(','),
        stage.puzzle.bottom.join(','),
        stage.puzzle.left.join(','),
        stage.puzzle.right.join(','),
      ].join(';');
      expect(seen.add(fingerprint), isTrue);
      expect(engine.countSolutions(stage.puzzle), 1);

      final session = engine.createSession(stage.puzzle);
      for (var row = 0; row < 4; row++) {
        for (var column = 0; column < 4; column++) {
          if (session.board[row][column] == 0) {
            expect(
              engine.applyMove(
                session,
                SkyscrapersMove(row, column, stage.solution[row][column]),
              ).accepted,
              isTrue,
            );
          }
        }
      }
      expect(engine.validate(session).isComplete, isTrue);
      counts.update(stage.difficulty, (value) => value + 1,
          ifAbsent: () => 1);
    }

    expect(counts, <String, int>{
      'beginner': 100,
      'easy': 100,
      'medium': 100,
      'advanced': 100,
      'expert': 100,
    });
  });
}
