import 'package:flutter_test/flutter_test.dart';

import 'package:mind_orbit/features/games/content/rush_hour_stage_generator.dart';
import 'package:mind_orbit/features/games/domain/rush_hour_engine.dart';

void main() {
  const generator = RushHourStageGenerator();

  test('generates 500 unique rush-hour stages with two-move exit', () {
    final stages = generator.generatePack();
    expect(stages, hasLength(500));
    expect(stages.map((stage) => stage.stageId).toSet(), hasLength(500));
    expect(stages.map((stage) => stage.seed).toSet(), hasLength(500));

    final engine = RushHourEngine();
    for (final stage in stages) {
      expect(generator.countSolutions(stage), 1, reason: stage.stageId);
      expect(engine.minimumMovesToExit(stage.puzzle), 2,
          reason: stage.stageId);
    }
  });

  test('difficulty tiers use five board-size/content ranges', () {
    final stages = generator.generatePack();
    expect(stages[0].puzzle.size, 9);
    expect(stages[100].puzzle.size, 10);
    expect(stages[200].puzzle.size, 11);
    expect(stages[300].puzzle.size, 12);
    expect(stages[400].puzzle.size, 12);
  });

  test('public content does not expose the final vehicle positions', () {
    final payload = generator.generatePack(count: 1).single.toPublicPayload();
    expect(payload.containsKey('solution'), isFalse);
    expect(payload.containsKey('finalVehicles'), isFalse);
  });
}
