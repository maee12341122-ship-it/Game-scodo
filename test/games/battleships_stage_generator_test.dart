import 'package:flutter_test/flutter_test.dart';

import 'package:mind_orbit/features/games/content/battleships_stage_generator.dart';
import 'package:mind_orbit/features/games/domain/battleships_engine.dart';

void main() {
  const generator = BattleshipsStageGenerator();

  test('generates 500 unique one-ship boards with a unique placement', () {
    final stages = generator.generatePack();
    final engine = BattleshipsEngine();

    expect(stages, hasLength(500));
    expect(stages.map((stage) => stage.stageId).toSet(), hasLength(500));
    expect(stages.map((stage) => stage.seed).toSet(), hasLength(500));

    for (final stage in stages) {
      expect(generator.countSolutions(stage), 1, reason: stage.stageId);
      final session = engine.createSession(stage.puzzle);
      final result = engine.applyMove(
        session,
        BattleshipsMove(
          shipIndex: stage.solution.shipIndex,
          row: stage.solution.start.row,
          column: stage.solution.start.column,
          horizontal: stage.solution.horizontal,
        ),
      );
      expect(result.accepted, isTrue, reason: stage.stageId);
      expect(engine.validate(session).isComplete, isTrue,
          reason: stage.stageId);
    }
  });

  test('generated boards exercise all five size tiers', () {
    final stages = generator.generatePack();
    expect(stages.first.puzzle.width, 6);
    expect(stages[60].puzzle.width, 7);
    expect(stages[144].puzzle.width, 8);
    expect(stages[256].puzzle.width, 9);
    expect(stages[400].puzzle.width, 10);
  });

  test('public payload contains no ship placement', () {
    final payload = generator.generatePack(count: 1).single.toPublicPayload();
    expect(payload.containsKey('solution'), isFalse);
    expect(payload.containsKey('placements'), isFalse);
  });
}
