import 'package:flutter_test/flutter_test.dart';

import 'package:mind_orbit/features/games/content/tangram_stage_generator.dart';
import 'package:mind_orbit/features/games/domain/tangram_engine.dart';

void main() {
  const generator = TangramStageGenerator();

  test('generates 500 valid seven-piece classic Tangram stages', () {
    final stages = generator.generatePack();
    expect(stages, hasLength(500));
    expect(stages.map((stage) => stage.stageId).toSet(), hasLength(500));
    expect(stages.map((stage) => stage.seed).toSet(), hasLength(500));

    final engine = TangramEngine();
    for (final stage in stages) {
      expect(stage.puzzle.pieces, hasLength(7), reason: stage.stageId);
      expect(generator.validateCanonicalPlacement(stage), isTrue, reason: stage.stageId);
      final session = engine.createSession(stage.puzzle);
      for (final entry in stage.solution.entries) {
        expect(
          engine.applyMove(
            session,
            TangramMove(
              pieceId: entry.key,
              x: entry.value.x,
              y: entry.value.y,
              turns: entry.value.turns,
              flipped: entry.value.flipped,
            ),
          ).accepted,
          isTrue,
          reason: stage.stageId,
        );
      }
      expect(engine.validate(session).isComplete, isTrue,
          reason: stage.stageId);
    }
  });

  test('stage scales and board offsets vary', () {
    final stages = generator.generatePack();
    expect(stages[0].puzzle.target, isNot(equals(stages[1].puzzle.target)));
    expect(stages[0].puzzle.pieces, hasLength(7));
    expect(stages[1].puzzle.pieces, hasLength(7));
    expect(stages[2].puzzle.pieces, hasLength(7));
  });
}
