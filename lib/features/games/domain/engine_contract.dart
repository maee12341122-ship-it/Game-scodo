enum HintLevel { direction, strategy, elimination, nextStep, reveal }

class MoveOutcome<S> {
  const MoveOutcome({
    required this.accepted,
    required this.session,
    this.message,
  });

  final bool accepted;
  final S session;
  final String? message;
}

class ValidationOutcome {
  const ValidationOutcome({
    required this.isValid,
    required this.isComplete,
    this.message,
  });

  final bool isValid;
  final bool isComplete;
  final String? message;
}

class HintOutcome {
  const HintOutcome({
    required this.available,
    required this.message,
    this.row,
    this.column,
    this.value,
    this.detail,
  });

  final bool available;
  final String message;
  final int? row;
  final int? column;
  final int? value;
  final String? detail;
}

abstract interface class GameEngine {
  String get gameId;
  Future<void> initialize();
}

abstract interface class StatefulGameEngine<S, Stage, Move, Snapshot, Result>
    implements GameEngine {
  S createSession(Stage stage);
  MoveOutcome<S> applyMove(S session, Move move);
  ValidationOutcome validate(S session);
  HintOutcome generateHint(S session, HintLevel level);
  Snapshot saveSession(S session);
  S restoreSession(Snapshot snapshot);
  Result finish(S session);
}
