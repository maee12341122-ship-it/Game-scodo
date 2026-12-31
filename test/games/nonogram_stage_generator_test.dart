import 'package:flutter_test/flutter_test.dart';
import 'package:mind_orbit/features/games/content/nonogram_stage_generator.dart';
import 'package:mind_orbit/features/games/domain/nonogram_engine.dart';

void main() {
  test('generates 500 distinct Nonogram puzzles with a unique solution', () {
    const generator = NonogramStageGenerator();
    final firstPack = generator.generatePack();
    final secondPack = generator.generatePack();

    expect(firstPack, hasLength(500));
    expect(secondPack, hasLength(500));

    final fingerprints = <String>{};
    final counts = <String, int>{};
    final engine = NonogramEngine();

    for (var index = 0; index < firstPack.length; index++) {
      final stage = firstPack[index];
      final replay = secondPack[index];

      expect(stage.stageNumber, index + 1);
      expect(stage.stageId, replay.stageId);
      expect(stage.seed, replay.seed);
      expect(stage.puzzle.rowClues, replay.puzzle.rowClues);
      expect(stage.puzzle.columnClues, replay.puzzle.columnClues);

      final fingerprint =
          '${stage.puzzle.rowClues}| ${stage.puzzle.columnClues}';
      expect(fingerprints.add(fingerprint), isTrue);
      expect(generator.countSolutions(stage.puzzle), 1);

      final session = engine.createSession(stage.puzzle);
      for (var row = 0; row < stage.puzzle.height; row++) {
        for (var column = 0; column < stage.puzzle.width; column++) {
          final state = stage.puzzle.solution[row][column] ? 1 : -1;
          expect(
            engine.applyMove(session, NonogramMove(row, column, state)).accepted,
            isTrue,
          );
        }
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
