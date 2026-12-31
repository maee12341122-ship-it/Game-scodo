import 'package:flutter_test/flutter_test.dart';
import 'package:mind_orbit/features/games/content/shikaku_stage_generator.dart';
import 'package:mind_orbit/features/games/domain/shikaku_engine.dart';

void main() {
  test('generates 500 distinct Shikaku puzzles with a unique partition', () {
    const generator = ShikakuStageGenerator();
    final firstPack = generator.generatePack();
    final secondPack = generator.generatePack();

    expect(firstPack, hasLength(500));
    expect(secondPack, hasLength(500));

    final fingerprints = <String>{};
    final counts = <String, int>{};
    final engine = ShikakuEngine();

    for (var index = 0; index < firstPack.length; index++) {
      final stage = firstPack[index];
      final replay = secondPack[index];
      expect(stage.stageNumber, index + 1);
      expect(stage.stageId, replay.stageId);
      expect(stage.seed, replay.seed);
      expect(stage.puzzle.clues.length, stage.solution.length);

      final fingerprint = stage.puzzle.clues
          .map((clue) =>
              '${clue.cell.row},${clue.cell.column},${clue.area}')
          .join('|');
      expect(fingerprints.add(fingerprint), isTrue);
      expect(generator.countSolutions(stage.puzzle), 1);

      final session = engine.createSession(stage.puzzle);
      for (final rectangle in stage.solution) {
        expect(
          engine.applyMove(
            session,
            ShikakuMove(
              top: rectangle.top,
              left: rectangle.left,
              height: rectangle.height,
              width: rectangle.width,
            ),
          ).accepted,
          isTrue,
        );
      }
      expect(engine.validate(session).isComplete, isTrue);

      final expectedDifficulty = stage.stageNumber <= 100
          ? 'beginner'
          : stage.stageNumber <= 200
              ? 'easy'
              : stage.stageNumber <= 300
                  ? 'medium'
                  : stage.stageNumber <= 400
                      ? 'advanced'
                      : 'expert';
      expect(stage.difficulty, expectedDifficulty);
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
