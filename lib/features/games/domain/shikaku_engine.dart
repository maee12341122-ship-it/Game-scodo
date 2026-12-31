import 'engine_contract.dart';

class ShikakuCell {
  const ShikakuCell(this.row, this.column);
  final int row;
  final int column;

  @override
  bool operator ==(Object other) =>
      other is ShikakuCell && row == other.row && column == other.column;

  @override
  int get hashCode => Object.hash(row, column);
}

class ShikakuClue {
  const ShikakuClue({required this.cell, required this.area});
  final ShikakuCell cell;
  final int area;
}

class ShikakuRectangle {
  const ShikakuRectangle({
    required this.top,
    required this.left,
    required this.height,
    required this.width,
  });

  final int top;
  final int left;
  final int height;
  final int width;

  int get area => height * width;

  bool contains(ShikakuCell cell) =>
      cell.row >= top &&
      cell.row < top + height &&
      cell.column >= left &&
      cell.column < left + width;

  bool overlaps(ShikakuRectangle other) =>
      top < other.top + other.height &&
      top + height > other.top &&
      left < other.left + other.width &&
      left + width > other.left;
}

class ShikakuPuzzle {
  ShikakuPuzzle({
    required this.width,
    required this.height,
    required List<ShikakuClue> clues,
  }) : clues = List<ShikakuClue>.unmodifiable(clues) {
    if (width < 1 || height < 1 || this.clues.isEmpty) {
      throw ArgumentError('Invalid Shikaku board.');
    }
    if (this.clues.map((clue) => clue.cell).toSet().length != this.clues.length ||
        this.clues.any((clue) =>
            clue.cell.row < 0 || clue.cell.row >= height ||
            clue.cell.column < 0 || clue.cell.column >= width ||
            clue.area < 1 || clue.area > width * height)) {
      throw ArgumentError('Invalid Shikaku clues.');
    }
    final totalArea = this.clues.fold<int>(0, (sum, clue) => sum + clue.area);
    if (totalArea != width * height) {
      throw ArgumentError('Shikaku clue areas must sum to the board area.');
    }
  }

  final int width;
  final int height;
  final List<ShikakuClue> clues;
}

class ShikakuSession {
  ShikakuSession({required this.puzzle});
  final ShikakuPuzzle puzzle;
  final List<ShikakuRectangle> rectangles = <ShikakuRectangle>[];
  int moves = 0;
}

class ShikakuMove {
  const ShikakuMove({
    required this.top,
    required this.left,
    required this.height,
    required this.width,
  });
  final int top;
  final int left;
  final int height;
  final int width;
}

class ShikakuSnapshot {
  const ShikakuSnapshot({
    required this.puzzle,
    required this.rectangles,
    required this.moves,
  });
  final ShikakuPuzzle puzzle;
  final List<ShikakuRectangle> rectangles;
  final int moves;
}

class ShikakuResult {
  const ShikakuResult({required this.completed, required this.moves});
  final bool completed;
  final int moves;
}

class ShikakuEngine
    implements
        StatefulGameEngine<ShikakuSession, ShikakuPuzzle, ShikakuMove,
            ShikakuSnapshot, ShikakuResult> {
  @override
  String get gameId => 'shikaku';

  @override
  Future<void> initialize() async {}

  @override
  ShikakuSession createSession(ShikakuPuzzle stage) =>
      ShikakuSession(puzzle: stage);

  bool _validRectangle(
    ShikakuSession session,
    ShikakuRectangle rectangle,
  ) {
    if (rectangle.top < 0 || rectangle.left < 0 ||
        rectangle.height < 1 || rectangle.width < 1 ||
        rectangle.top + rectangle.height > session.puzzle.height ||
        rectangle.left + rectangle.width > session.puzzle.width) {
      return false;
    }

    final containedClues = session.puzzle.clues
        .where((clue) => rectangle.contains(clue.cell))
        .toList();
    if (containedClues.length != 1 ||
        containedClues.single.area != rectangle.area) {
      return false;
    }

    return !session.rectangles.any(rectangle.overlaps);
  }

  @override
  MoveOutcome<ShikakuSession> applyMove(
      ShikakuSession session, ShikakuMove move) {
    final rectangle = ShikakuRectangle(
      top: move.top,
      left: move.left,
      height: move.height,
      width: move.width,
    );
    if (!_validRectangle(session, rectangle)) {
      return MoveOutcome(
        accepted: false,
        session: session,
        message: 'invalid_rectangle',
      );
    }
    session.rectangles.add(rectangle);
    session.moves++;
    return MoveOutcome(accepted: true, session: session);
  }

  @override
  ValidationOutcome validate(ShikakuSession session) {
    final coveredArea = session.rectangles.fold<int>(
      0,
      (sum, rectangle) => sum + rectangle.area,
    );
    if (coveredArea != session.puzzle.width * session.puzzle.height) {
      return const ValidationOutcome(
        isValid: true,
        isComplete: false,
        message: 'incomplete',
      );
    }

    if (session.rectangles.length != session.puzzle.clues.length ||
        session.puzzle.clues.any((clue) =>
            session.rectangles.where((rectangle) => rectangle.contains(clue.cell)).length != 1)) {
      return const ValidationOutcome(
        isValid: false,
        isComplete: false,
        message: 'clue_coverage_mismatch',
      );
    }

    for (var i = 0; i < session.rectangles.length; i++) {
      for (var j = i + 1; j < session.rectangles.length; j++) {
        if (session.rectangles[i].overlaps(session.rectangles[j])) {
          return const ValidationOutcome(
            isValid: false,
            isComplete: false,
            message: 'rectangle_overlap',
          );
        }
      }
    }
    return const ValidationOutcome(
      isValid: true,
      isComplete: true,
      message: 'solved',
    );
  }

  @override
  HintOutcome generateHint(ShikakuSession session, HintLevel level) {
    for (final clue in session.puzzle.clues) {
      if (!session.rectangles.any((rectangle) => rectangle.contains(clue.cell))) {
        return HintOutcome(
          available: true,
          message: 'consider_rectangle_area',
          row: clue.cell.row,
          column: clue.cell.column,
          value: clue.area,
        );
      }
    }
    return const HintOutcome(available: false, message: 'no_hint_available');
  }

  @override
  ShikakuSnapshot saveSession(ShikakuSession session) => ShikakuSnapshot(
        puzzle: session.puzzle,
        rectangles: List<ShikakuRectangle>.unmodifiable(session.rectangles),
        moves: session.moves,
      );

  @override
  ShikakuSession restoreSession(ShikakuSnapshot snapshot) {
    final session = createSession(snapshot.puzzle);
    for (final rectangle in snapshot.rectangles) {
      if (!_validRectangle(session, rectangle)) {
        throw ArgumentError('Invalid Shikaku snapshot rectangle.');
      }
      session.rectangles.add(rectangle);
    }
    session.moves = snapshot.moves;
    return session;
  }

  @override
  ShikakuResult finish(ShikakuSession session) => ShikakuResult(
        completed: validate(session).isComplete,
        moves: session.moves,
      );
}
