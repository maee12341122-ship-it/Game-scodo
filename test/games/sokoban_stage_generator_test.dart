import 'package:flutter_test/flutter_test.dart';

import 'package:mind_orbit/features/games/content/sokoban_stage_generator.dart';
import 'package:mind_orbit/features/games/domain/sokoban_engine.dart';

void main() {
  const generator = SokobanStageGenerator();

  test('generates 500 corridor levels with a validated push path', () {
    final stages = generator.generatePack();
    expect(stages, hasLength(500));
    expect(stages.map((stage) => stage.stageId).toSet(), hasLength(500));
    expect(stages.map((stage) => stage.seed).toSet(), hasLength(500));

    final engine = SokobanEngine();
    for (final stage in stages) {
      expect(generator.countSolutions(stage), 1, reason: stage.stageId);
      final session = engine.createSession(stage.stage);
      for (final direction in stage.solution) {
        expect(engine.applyMove(session, direction).accepted, isTrue,
            reason: stage.stageId);
      }
      expect(engine.validate(session).isComplete, isTrue,
          reason: stage.stageId);
    }
  });

  test('difficulty tiers are based on the required push count', () {
    final stages = generator.generatePack();
    expect(stages[0].solution.length, 1);
    expect(stages[99].solution.length, 1);
    expect(stages[100].solution.length, 2);
    expect(stages[200].solution.length, 3);
    expect(stages[300].solution.length, 4);
    expect(stages[400].solution.length, 5);
    expect(stages.last.solution.length, 5);
  });

  test('public content excludes the answer path and final state', () {
    final payload = generator.generatePack(count: 1).single.toPublicPayload();
    expect(payload.containsKey('solution'), isFalse);
    expect(payload.containsKey('solutionMoves'), isFalse);
    expect(payload['walls'], isNotEmpty);
  });
}
