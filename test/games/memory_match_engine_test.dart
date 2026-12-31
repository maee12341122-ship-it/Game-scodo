import 'package:flutter_test/flutter_test.dart';
import 'package:mind_orbit/features/games/domain/memory_match_engine.dart';

void main() {
  test('matches pairs and restores an in-progress game', () {
    final engine = MemoryMatchEngine();
    final stage = MemoryMatchStage(cards: const <String>['a', 'b', 'a', 'b']);
    final session = engine.createSession(stage);

    engine.applyMove(session, const MemoryMatchMove(0));
    engine.applyMove(session, const MemoryMatchMove(2));
    expect(session.matched, containsAll(<int>[0, 2]));

    engine.applyMove(session, const MemoryMatchMove(1));
    final restored = engine.restoreSession(engine.saveSession(session));
    expect(restored.firstSelection, 1);
    engine.applyMove(restored, const MemoryMatchMove(3));
    expect(engine.validate(restored).isComplete, isTrue);
  });

  test('rejects invalid duplicate cards in a stage', () {
    expect(
      () => MemoryMatchStage(cards: const <String>['a', 'a', 'b', 'c']),
      throwsArgumentError,
    );
  });

  test('seeded stage generator is deterministic', () {
    final engine = MemoryMatchEngine();
    final first = engine.createShuffledStage(<String>['a', 'b', 'c'], seed: 7);
    final second = engine.createShuffledStage(<String>['a', 'b', 'c'], seed: 7);
    expect(first.cards, second.cards);
  });
}
