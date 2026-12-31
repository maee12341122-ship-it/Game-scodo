import 'dart:math';

import 'engine_contract.dart';

class MemoryMatchStage {
  MemoryMatchStage({required List<String> cards, this.pairCount})
      : cards = List<String>.from(cards) {
    if (this.cards.isEmpty || this.cards.length.isOdd) {
      throw ArgumentError('Memory Match requires an even number of cards.');
    }
    if (this.cards.toSet().length * 2 != this.cards.length) {
      throw ArgumentError('Every card identity must appear exactly twice.');
    }
    if (pairCount != null && pairCount != this.cards.length ~/ 2) {
      throw ArgumentError('Pair count does not match the card list.');
    }
  }

  final List<String> cards;
  final int? pairCount;
}

class MemoryMatchSession {
  MemoryMatchSession({required this.stage})
      : visible = <int>{},
        matched = <int>{};

  final MemoryMatchStage stage;
  final Set<int> visible;
  final Set<int> matched;
  int moves = 0;
  int errors = 0;
  int? firstSelection;

  bool get isComplete => matched.length == stage.cards.length;
}

class MemoryMatchMove {
  const MemoryMatchMove(this.index);
  final int index;
}

class MemoryMatchSnapshot {
  const MemoryMatchSnapshot({
    required this.stage,
    required this.visible,
    required this.matched,
    required this.moves,
    required this.errors,
    required this.firstSelection,
  });

  final MemoryMatchStage stage;
  final List<int> visible;
  final List<int> matched;
  final int moves;
  final int errors;
  final int? firstSelection;
}

class MemoryMatchResult {
  const MemoryMatchResult({
    required this.completed,
    required this.moves,
    required this.errors,
  });

  final bool completed;
  final int moves;
  final int errors;
}

class MemoryMatchEngine
    implements
        StatefulGameEngine<MemoryMatchSession, MemoryMatchStage,
            MemoryMatchMove, MemoryMatchSnapshot, MemoryMatchResult> {
  @override
  String get gameId => 'memory_match';

  @override
  Future<void> initialize() async {}

  MemoryMatchStage createShuffledStage(List<String> pairIds, {int? seed}) {
    if (pairIds.isEmpty || pairIds.toSet().length != pairIds.length) {
      throw ArgumentError('Pair identities must be non-empty and unique.');
    }
    final cards = <String>[...pairIds, ...pairIds];
    cards.shuffle(Random(seed));
    return MemoryMatchStage(cards: cards);
  }

  @override
  MemoryMatchSession createSession(MemoryMatchStage stage) =>
      MemoryMatchSession(stage: stage);

  @override
  MoveOutcome<MemoryMatchSession> applyMove(
      MemoryMatchSession session, MemoryMatchMove move) {
    final index = move.index;
    if (index < 0 || index >= session.stage.cards.length) {
      return MoveOutcome(accepted: false, session: session, message: 'card_out_of_range');
    }
    if (session.matched.contains(index) || session.visible.contains(index)) {
      return MoveOutcome(accepted: false, session: session, message: 'card_already_visible');
    }
    if (session.visible.length == 2 && session.firstSelection == null) {
      return MoveOutcome(accepted: false, session: session, message: 'hide_mismatch_first');
    }

    session.moves++;
    session.visible.add(index);
    final first = session.firstSelection;
    if (first == null) {
      session.firstSelection = index;
      return MoveOutcome(accepted: true, session: session);
    }

    if (session.stage.cards[first] == session.stage.cards[index]) {
      session.matched
        ..add(first)
        ..add(index);
      session.visible
        ..remove(first)
        ..remove(index);
      session.firstSelection = null;
    } else {
      session.errors++;
      session.firstSelection = null;
    }
    return MoveOutcome(accepted: true, session: session);
  }

  void hideMismatch(MemoryMatchSession session) {
    if (session.visible.length == 2) session.visible.clear();
  }

  @override
  ValidationOutcome validate(MemoryMatchSession session) => ValidationOutcome(
        isValid: true,
        isComplete: session.isComplete,
        message: session.isComplete ? 'solved' : 'incomplete',
      );

  @override
  HintOutcome generateHint(MemoryMatchSession session, HintLevel level) {
    for (var index = 0; index < session.stage.cards.length; index++) {
      if (session.matched.contains(index)) continue;
      var mate = -1;
      for (var other = 0; other < session.stage.cards.length; other++) {
        if (other != index &&
            session.stage.cards[other] == session.stage.cards[index]) {
          mate = other;
          break;
        }
      }
      if (mate < 0 || session.matched.contains(mate)) continue;
      final reveal = level == HintLevel.reveal ||
          level == HintLevel.nextStep;
      if (reveal) {
        return HintOutcome(
          available: true,
          message: 'memory_pair_revealed',
          row: index,
          value: mate,
          detail: 'البطاقة رقم ${index + 1} تطابق البطاقة رقم ${mate + 1}.',
        );
      }
      return HintOutcome(
        available: true,
        message: 'consider_unmatched_card',
        row: index,
        detail: 'ابدأ بالبطاقة رقم ${index + 1} وحاول تذكّر رمزها ومكانها.',
      );
    }
    return const HintOutcome(available: false, message: 'no_hint_available');
  }

  @override
  MemoryMatchSnapshot saveSession(MemoryMatchSession session) =>
      MemoryMatchSnapshot(
        stage: session.stage,
        visible: session.visible.toList()..sort(),
        matched: session.matched.toList()..sort(),
        moves: session.moves,
        errors: session.errors,
        firstSelection: session.firstSelection,
      );

  @override
  MemoryMatchSession restoreSession(MemoryMatchSnapshot snapshot) =>
      restoreWithStage(snapshot.stage, snapshot);

  MemoryMatchSession restoreWithStage(
      MemoryMatchStage stage, MemoryMatchSnapshot snapshot) {
    final maxIndex = stage.cards.length - 1;
    final allIndexes = <int>[...snapshot.visible, ...snapshot.matched];
    if (allIndexes.any((index) => index < 0 || index > maxIndex)) {
      throw ArgumentError('Memory snapshot contains an invalid card index.');
    }
    return MemoryMatchSession(stage: stage)
      ..visible.addAll(snapshot.visible)
      ..matched.addAll(snapshot.matched)
      ..moves = snapshot.moves
      ..errors = snapshot.errors
      ..firstSelection = snapshot.firstSelection;
  }

  @override
  MemoryMatchResult finish(MemoryMatchSession session) =>
      MemoryMatchResult(
        completed: session.isComplete,
        moves: session.moves,
        errors: session.errors,
      );
}
