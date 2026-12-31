import 'package:flutter_test/flutter_test.dart';

import 'package:mind_orbit/features/games/content/laser_lab_stage_generator.dart';
import 'package:mind_orbit/features/games/domain/laser_lab_engine.dart';

void main() {
  const generator = LaserLabStageGenerator();

  test('generates 500 unique stages with exactly one valid mirror orientation', () {
    final stages = generator.generatePack();
    expect(stages, hasLength(500));
    expect(stages.map((stage) => stage.stageId).toSet(), hasLength(500));
    expect(stages.map((stage) => stage.seed).toSet(), hasLength(500));

    final engine = LaserLabEngine();
    for (final stage in stages) {
      expect(generator.countSolutions(stage), 1, reason: stage.stageId);
      final session = engine.createSession(stage.puzzle);
      expect(engine.validate(session).isComplete, isFalse);
      final mirror = stage.puzzle.mirrors.keys.single;
      expect(engine.applyMove(session, LaserMove(mirror)).accepted, isTrue);
      expect(engine.validate(session).isComplete, isTrue,
          reason: stage.stageId);
    }
  });

  test('public payload does not disclose the solved mirror orientation', () {
    final stage = generator.generatePack(count: 1).single;
    final payload = stage.toPublicPayload();
    expect(payload.containsKey('solution'), isFalse);
    expect(payload.containsKey('answer'), isFalse);
  });
}
