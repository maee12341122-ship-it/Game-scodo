import 'engine_contract.dart';

class GridPoint {
  const GridPoint(this.x, this.y);
  final int x;
  final int y;

  @override
  bool operator ==(Object other) =>
      other is GridPoint && other.x == x && other.y == y;

  @override
  int get hashCode => Object.hash(x, y);
}

enum SokobanDirection { up, down, left, right }

class SokobanStage {
  SokobanStage({
    required this.width,
    required this.height,
    required this.playerStart,
    required Set<GridPoint> walls,
    required Set<GridPoint> crates,
    required Set<GridPoint> goals,
  })  : walls = Set<GridPoint>.from(walls),
        crates = Set<GridPoint>.from(crates),
        goals = Set<GridPoint>.from(goals) {
    bool inside(GridPoint point) =>
        point.x >= 0 && point.y >= 0 && point.x < width && point.y < height;
    if (width < 3 || height < 3 || !inside(playerStart) ||
        walls.any((point) => !inside(point)) ||
        crates.any((point) => !inside(point)) ||
        goals.any((point) => !inside(point)) ||
        crates.length != goals.length ||
        walls.contains(playerStart) || crates.contains(playerStart) ||
        crates.any(walls.contains) || goals.any(walls.contains)) {
      throw ArgumentError('Invalid Sokoban stage geometry.');
    }
  }

  final int width;
  final int height;
  final GridPoint playerStart;
  final Set<GridPoint> walls;
  final Set<GridPoint> crates;
  final Set<GridPoint> goals;
}

class SokobanSession {
  SokobanSession({
    required this.stage,
    required this.player,
    required Set<GridPoint> crates,
  }) : crates = Set<GridPoint>.from(crates);

  final SokobanStage stage;
  GridPoint player;
  final Set<GridPoint> crates;
  int moves = 0;
  int pushes = 0;

  bool get isComplete =>
      crates.length == stage.goals.length && crates.every(stage.goals.contains);
}

class SokobanSnapshot {
  const SokobanSnapshot({
    required this.stage,
    required this.player,
    required this.crates,
    required this.moves,
    required this.pushes,
  });

  final SokobanStage stage;
  final GridPoint player;
  final List<GridPoint> crates;
  final int moves;
  final int pushes;
}

class SokobanResult {
  const SokobanResult({
    required this.completed,
    required this.moves,
    required this.pushes,
  });

  final bool completed;
  final int moves;
  final int pushes;
}

class SokobanEngine
    implements
        StatefulGameEngine<SokobanSession, SokobanStage, SokobanDirection,
            SokobanSnapshot, SokobanResult> {
  @override
  String get gameId => 'sokoban';

  @override
  Future<void> initialize() async {}

  @override
  SokobanSession createSession(SokobanStage stage) => SokobanSession(
        stage: stage,
        player: stage.playerStart,
        crates: stage.crates,
      );

  GridPoint _offset(GridPoint point, SokobanDirection direction) {
    switch (direction) {
      case SokobanDirection.up:
        return GridPoint(point.x, point.y - 1);
      case SokobanDirection.down:
        return GridPoint(point.x, point.y + 1);
      case SokobanDirection.left:
        return GridPoint(point.x - 1, point.y);
      case SokobanDirection.right:
        return GridPoint(point.x + 1, point.y);
    }
  }

  bool _inside(SokobanStage stage, GridPoint point) =>
      point.x >= 0 && point.y >= 0 &&
      point.x < stage.width && point.y < stage.height;

  @override
  MoveOutcome<SokobanSession> applyMove(
      SokobanSession session, SokobanDirection move) {
    final nextPlayer = _offset(session.player, move);
    if (!_inside(session.stage, nextPlayer) ||
        session.stage.walls.contains(nextPlayer)) {
      return MoveOutcome(accepted: false, session: session, message: 'blocked');
    }

    if (session.crates.contains(nextPlayer)) {
      final nextCrate = _offset(nextPlayer, move);
      if (!_inside(session.stage, nextCrate) ||
          session.stage.walls.contains(nextCrate) ||
          session.crates.contains(nextCrate)) {
        return MoveOutcome(accepted: false, session: session, message: 'crate_blocked');
      }
      session.crates
        ..remove(nextPlayer)
        ..add(nextCrate);
      session.pushes++;
    }
    session.player = nextPlayer;
    session.moves++;
    return MoveOutcome(accepted: true, session: session);
  }

  bool isCornerDeadlock(SokobanSession session, GridPoint crate) {
    if (session.stage.goals.contains(crate)) return false;
    final wallUp = crate.y == 0 || session.stage.walls.contains(GridPoint(crate.x, crate.y - 1));
    final wallDown = crate.y == session.stage.height - 1 ||
        session.stage.walls.contains(GridPoint(crate.x, crate.y + 1));
    final wallLeft = crate.x == 0 || session.stage.walls.contains(GridPoint(crate.x - 1, crate.y));
    final wallRight = crate.x == session.stage.width - 1 ||
        session.stage.walls.contains(GridPoint(crate.x + 1, crate.y));
    return (wallUp || wallDown) && (wallLeft || wallRight);
  }

  @override
  ValidationOutcome validate(SokobanSession session) {
    final deadlocked = session.crates.any((crate) => isCornerDeadlock(session, crate));
    return ValidationOutcome(
      isValid: !deadlocked,
      isComplete: session.isComplete,
      message: session.isComplete ? 'solved' : deadlocked ? 'deadlock_detected' : 'incomplete',
    );
  }

  @override
  HintOutcome generateHint(SokobanSession session, HintLevel level) =>
      const HintOutcome(available: false, message: 'sokoban_hint_requires_search_solver');

  @override
  SokobanSnapshot saveSession(SokobanSession session) => SokobanSnapshot(
        stage: session.stage,
        player: session.player,
        crates: session.crates.toList(),
        moves: session.moves,
        pushes: session.pushes,
      );

  @override
  SokobanSession restoreSession(SokobanSnapshot snapshot) =>
      restoreWithStage(snapshot.stage, snapshot);

  SokobanSession restoreWithStage(SokobanStage stage, SokobanSnapshot snapshot) {
    final validPoints = <GridPoint>[snapshot.player, ...snapshot.crates];
    if (validPoints.any((point) =>
        !_inside(stage, point) || stage.walls.contains(point)) ||
        snapshot.crates.toSet().length != snapshot.crates.length ||
        snapshot.crates.length != stage.crates.length ||
        snapshot.crates.toSet().contains(snapshot.player)) {
      throw ArgumentError('Sokoban snapshot contains invalid coordinates.');
    }
    return SokobanSession(
      stage: stage,
      player: snapshot.player,
      crates: snapshot.crates.toSet(),
    )
      ..moves = snapshot.moves
      ..pushes = snapshot.pushes;
  }

  @override
  SokobanResult finish(SokobanSession session) => SokobanResult(
        completed: session.isComplete,
        moves: session.moves,
        pushes: session.pushes,
      );
}
