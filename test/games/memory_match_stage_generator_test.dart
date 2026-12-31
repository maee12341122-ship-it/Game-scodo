import 'package:flutter_test/flutter_test.dart';

import 'package:mind_orbit/features/games/content/memory_match_stage_generator.dart';
import 'package:mind_orbit/features/games/domain/memory_match_engine.dart';

void main() {
  const generator = MemoryMatchStageGenerator();

  test('generates 500 distinct decks with exactly paired identities', () {
    final stages = generator.generatePack();

    expect(stages, hasLength(500));
    expect(stages.map((stage) => stage.stageId).toSet(), hasLength(500));
    expect(stages.map((stage) => stage.seed).toSet(), hasLength(500));

    for (final generated in stages) {
      final counts = <String, int>{};
      for (final card in generated.stage.cards) {
        counts.update(card, (value) => value + 1, ifAbsent: () => 1);
      }
      expect(counts.values.every((count) => count == 2), isTrue,
          reason: generated.stageId);
      expect(generated.stage.cards.length ~/ 2,
          (generated.toPrivateAnswer()['cardCount'] as int) ~/ 2);
      expect(generated.toPrivateAnswer()['matchedIndices'],
          List<int>.generate(generated.stage.cards.length, (i) => i));
    }
  });

  test('pair count increases by difficulty tier', () {
    final stages = generator.generatePack();
    expect(stages[0].stage.cards.length, 8);
    expect(stages[100].stage.cards.length, 10);
    expect(stages[200].stage.cards.length, 12);
    expect(stages[300].stage.cards.length, 14);
    expect(stages[400].stage.cards.length, 16);
  });

  test('engine can complete each generated deck by matching identities', () {
    final engine = MemoryMatchEngine();
    for (final generated in generator.generatePack(count: 25)) {
      final session = engine.createSession(generated.stage);
      final indicesByIdentity = <String, List<int>>{};
      for (var i = 0; i < generated.stage.cards.length; i++) {
        indicesByIdentity.putIfAbsent(generated.stage.cards[i], () => <int>[]).add(i);
      }
      for (final pair in indicesByIdentity.values) {
        expect(engine.applyMove(session, MemoryMatchMove(pair[0])).accepted, isTrue);
        expect(engine.applyMove(session, MemoryMatchMove(pair[1])).accepted, isTrue);
      }
      expect(engine.validate(session).isComplete, isTrue,
          reason: generated.stageId);
    }
  });
}
