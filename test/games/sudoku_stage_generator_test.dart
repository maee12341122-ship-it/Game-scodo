import 'package:flutter_test/flutter_test.dart';
import 'package:mind_orbit/features/games/content/sudoku_stage_generator.dart';
import 'package:mind_orbit/features/games/domain/sudoku_engine.dart';

void main() {
  test('generates 500 deterministic unique 4x4 Sudoku stages', () {
    const generator = SudokuStageGenerator();
    final firstPack = generator.generatePack();
    final secondPack = generator.generatePack();

    expect(firstPack, hasLength(500));
    expect(secondPack, hasLength(500));

    final engine = SudokuEngine();
    final fingerprints = <String>{};
    final difficultyCounts = <String, int>{};

    for (var index = 0; index < firstPack.length; index++) {
      final stage = firstPack[index];
      final replay = secondPack[index];

      expect(stage.stageNumber, index + 1);
      expect(stage.stageId, replay.stageId);
      expect(stage.seed, replay.seed);
      expect(stage.puzzle.givens, replay.puzzle.givens);
      expect(stage.puzzle.solution, replay.puzzle.solution);

      final fingerprint = stage.puzzle.givens
          .map((row) => row.join())
          .join('|');
      expect(fingerprints.add(fingerprint), isTrue,
          reason: 'Duplicate generated board at stage ${stage.stageNumber}.');

      final clueCount = stage.puzzle.givens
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
        clueCount,
        stage.stageNumber <= 100
            ? 12
            : stage.stageNumber <= 200
                ? 11
                : stage.stageNumber <= 300
                    ? 10
                    : stage.stageNumber <= 400
                        ? 8
                        : 6,
      );
      difficultyCounts.update(stage.difficulty, (value) => value + 1,
          ifAbsent: () => 1);

      final validationSession = engine.createSession(stage.puzzle);
      for (var row = 0; row < 4; row++) {
        for (var column = 0; column < 4; column++) {
          if (validationSession.board[row][column] == 0) {
            validationSession.board[row][column] =
                stage.puzzle.solution[row][column];
          }
        }
      }
      expect(engine.validate(validationSession).isComplete, isTrue);
      expect(engine.countSolutions(stage.puzzle), 1,
          reason: 'Stage ${stage.stageNumber} must have one solution.');
    }

    expect(difficultyCounts, <String, int>{
      'beginner': 100,
      'easy': 100,
      'medium': 100,
      'advanced': 100,
      'expert': 100,
    });
  });
}
