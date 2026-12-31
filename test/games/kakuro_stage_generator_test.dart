import 'package:flutter_test/flutter_test.dart';

import 'package:mind_orbit/features/games/content/kakuro_stage_generator.dart';
import 'package:mind_orbit/features/games/domain/kakuro_engine.dart';

void main() {
  const generator = KakuroStageGenerator();

  test('generates 500 distinct Kakuro stages with unique solutions', () {
    final stages = generator.generatePack();

    expect(stages, hasLength(500));
    expect(stages.map((stage) => stage.stageId).toSet(), hasLength(500));
    expect(stages.map((stage) => stage.seed).toSet(), hasLength(500));

    final engine = KakuroEngine();
    for (final stage in stages) {
      expect(generator.countSolutions(stage), 1, reason: stage.stageId);
      final session = engine.createSession(stage.puzzle);
      for (var row = 0; row < 2; row++) {
        for (var column = 0; column < 2; column++) {
          final move = engine.applyMove(
            session,
            KakuroMove(row, column, stage.solution[row][column]),
          );
          expect(move.accepted, isTrue, reason: stage.stageId);
        }
      }
      expect(engine.validate(session).isComplete, isTrue, reason: stage.stageId);
    }
  });

  test('public puzzle payload omits the solution', () {
    final stage = generator.generatePack(count: 1).single;
    final payload = stage.toPublicPayload();

    expect(payload.containsKey('solution'), isFalse);
    expect(payload.containsKey('answer'), isFalse);
    expect(payload['runs'], hasLength(4));
  });
}
