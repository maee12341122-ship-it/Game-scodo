import 'package:flutter_test/flutter_test.dart';
import 'package:mind_orbit/features/games/content/futoshiki_stage_generator.dart';
import 'package:mind_orbit/features/games/domain/futoshiki_engine.dart';

void main() {
  test('generates 500 deterministic unique Futoshiki stages', () {
    const generator = FutoshikiStageGenerator();
    final firstPack = generator.generatePack();
    final secondPack = generator.generatePack();

    expect(firstPack, hasLength(500));
    expect(secondPack, hasLength(500));

    final engine = FutoshikiEngine();
    final fingerprints = <String>{};
    final counts = <String, int>{};

    for (var index = 0; index < firstPack.length; index++) {
      final stage = firstPack[index];
      final replay = secondPack[index];
      expect(stage.stageNumber, index + 1);
      expect(stage.stageId, replay.stageId);
      expect(stage.seed, replay.seed);
      expect(stage.puzzle.givens, replay.puzzle.givens);

      final fingerprint = <String>[
        stage.puzzle.givens.map((row) => row.join()).join('|'),
        ...stage.puzzle.inequalities.map((rule) =>
            '${rule.smaller.row},${rule.smaller.column},'
            '${rule.larger.row},${rule.larger.column}'),
      ].join(';');
      expect(fingerprints.add(fingerprint), isTrue);

      final givenCount = stage.puzzle.givens
          .expand((row) => row)
          .where((value) => value != 0)
          .length;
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
      expect(
        givenCount,
        stage.stageNumber <= 100
            ? 9
            : stage.stageNumber <= 200
                ? 8
                : stage.stageNumber <= 300
                    ? 7
                    : stage.stageNumber <= 400
                        ? 6
                        : 5,
      );
      expect(stage.puzzle.inequalities.length,
          stage.stageNumber <= 100
              ? 4
              : stage.stageNumber <= 200
                  ? 5
                  : stage.stageNumber <= 300
                      ? 6
                      : stage.stageNumber <= 400
                          ? 7
                          : 8);
      counts.update(stage.difficulty, (value) => value + 1,
          ifAbsent: () => 1);

      expect(engine.countSolutions(stage.puzzle), 1);
      final session = engine.createSession(stage.puzzle);
      for (var row = 0; row < 4; row++) {
        for (var column = 0; column < 4; column++) {
          if (session.board[row][column] == 0) {
            session.board[row][column] = stage.solution[row][column];
          }
        }
      }
      expect(engine.validate(session).isComplete, isTrue);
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
