import 'engine_contract.dart';

class NonogramPuzzle {
  NonogramPuzzle({
    required this.width,
    required this.height,
    required List<List<int>> rowClues,
    required List<List<int>> columnClues,
    required List<List<bool>> solution,
  })  : rowClues = rowClues.map((line) => List<int>.from(line)).toList(),
        columnClues = columnClues.map((line) => List<int>.from(line)).toList(),
        solution = solution.map((line) => List<bool>.from(line)).toList() {
    if (width < 1 || height < 1 ||
        this.rowClues.length != height ||
        this.columnClues.length != width ||
        this.solution.length != height ||
        this.solution.any((row) => row.length != width) ||
        this.rowClues.any((line) => line.any((n) => n < 1 || n > width)) ||
        this.columnClues.any((line) => line.any((n) => n < 1 || n > height))) {
      throw ArgumentError('Invalid Nonogram dimensions or clues.');
    }
    for (var row = 0; row < height; row++) {
      if (!_same(_runs(this.solution[row]), this.rowClues[row])) {
        throw ArgumentError('Nonogram solution does not match row $row clues.');
      }
    }
    for (var column = 0; column < width; column++) {
      final line = <bool>[
        for (var row = 0; row < height; row++) this.solution[row][column],
      ];
      if (!_same(_runs(line), this.columnClues[column])) {
        throw ArgumentError('Nonogram solution does not match column $column clues.');
      }
    }
  }

  final int width;
  final int height;
  final List<List<int>> rowClues;
  final List<List<int>> columnClues;
  final List<List<bool>> solution;

  static List<int> _runs(List<bool> line) {
    final result = <int>[];
    var count = 0;
    for (final filled in line) {
      if (filled) {
        count++;
      } else if (count > 0) {
        result.add(count);
        count = 0;
      }
    }
    if (count > 0) result.add(count);
    return result;
  }

  static bool _same(List<int> a, List<int> b) {
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (a[i] != b[i]) return false;
    }
    return true;
  }
}

class NonogramSession {
  NonogramSession({
    required this.puzzle,
    required List<List<int>> board,
  }) : board = board.map((row) => List<int>.from(row)).toList();

  final NonogramPuzzle puzzle;
  final List<List<int>> board;
  int moves = 0;
}

class NonogramMove {
  const NonogramMove(this.row, this.column, this.state);
  final int row;
  final int column;
  /// 1 = filled, -1 = marked empty, 0 = unknown.
  final int state;
}

class NonogramSnapshot {
  const NonogramSnapshot({
    required this.puzzle,
    required this.board,
    required this.moves,
  });
  final NonogramPuzzle puzzle;
  final List<List<int>> board;
  final int moves;
}

class NonogramResult {
  const NonogramResult({required this.completed, required this.moves});
  final bool completed;
  final int moves;
}

class NonogramEngine
    implements
        StatefulGameEngine<NonogramSession, NonogramPuzzle, NonogramMove,
            NonogramSnapshot, NonogramResult> {
  @override
  String get gameId => 'nonogram';

  @override
  Future<void> initialize() async {}

  @override
  NonogramSession createSession(NonogramPuzzle stage) => NonogramSession(
        puzzle: stage,
        board: List<List<int>>.generate(
          stage.height,
          (_) => List<int>.filled(stage.width, 0),
        ),
      );

  @override
  MoveOutcome<NonogramSession> applyMove(
      NonogramSession session, NonogramMove move) {
    if (move.row < 0 || move.row >= session.puzzle.height ||
        move.column < 0 || move.column >= session.puzzle.width ||
        !<int>{-1, 0, 1}.contains(move.state)) {
      return MoveOutcome(
        accepted: false,
        session: session,
        message: 'move_out_of_range',
      );
    }
    session.board[move.row][move.column] = move.state;
    session.moves++;
    return MoveOutcome(accepted: true, session: session);
  }

  List<int> _runs(List<bool> line) {
    final result = <int>[];
    var count = 0;
    for (final value in line) {
      if (value) {
        count++;
      } else if (count > 0) {
        result.add(count);
        count = 0;
      }
    }
    if (count > 0) result.add(count);
    return result;
  }

  bool _matches(List<int> a, List<int> b) {
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (a[i] != b[i]) return false;
    }
    return true;
  }

  @override
  ValidationOutcome validate(NonogramSession session) {
    if (session.board.any((row) => row.any((value) => value == 0))) {
      return const ValidationOutcome(
        isValid: true,
        isComplete: false,
        message: 'incomplete',
      );
    }
    for (var row = 0; row < session.puzzle.height; row++) {
      final values = session.board[row].map((value) => value == 1).toList();
      if (!_matches(_runs(values), session.puzzle.rowClues[row])) {
        return const ValidationOutcome(
          isValid: false,
          isComplete: false,
          message: 'row_clue_mismatch',
        );
      }
    }
    for (var column = 0; column < session.puzzle.width; column++) {
      final values = <bool>[
        for (var row = 0; row < session.puzzle.height; row++)
          session.board[row][column] == 1,
      ];
      if (!_matches(_runs(values), session.puzzle.columnClues[column])) {
        return const ValidationOutcome(
          isValid: false,
          isComplete: false,
          message: 'column_clue_mismatch',
        );
      }
    }
    return const ValidationOutcome(
      isValid: true,
      isComplete: true,
      message: 'solved',
    );
  }

  @override
  HintOutcome generateHint(NonogramSession session, HintLevel level) {
    for (var row = 0; row < session.puzzle.height; row++) {
      for (var column = 0; column < session.puzzle.width; column++) {
        if (session.board[row][column] == 0) {
          if (level == HintLevel.reveal || level == HintLevel.nextStep) {
            return HintOutcome(
              available: true,
              message: 'nonogram_reveal_cell',
              row: row,
              column: column,
              value: session.puzzle.solution[row][column] ? 1 : -1,
            );
          }
          return HintOutcome(
            available: true,
            message: 'nonogram_consider_cell',
            row: row,
            column: column,
          );
        }
      }
    }
    return const HintOutcome(available: false, message: 'no_hint_available');
  }

  @override
  NonogramSnapshot saveSession(NonogramSession session) => NonogramSnapshot(
        puzzle: session.puzzle,
        board: session.board.map((row) => List<int>.from(row)).toList(),
        moves: session.moves,
      );

  @override
  NonogramSession restoreSession(NonogramSnapshot snapshot) {
    if (snapshot.board.length != snapshot.puzzle.height ||
        snapshot.board.any((row) => row.length != snapshot.puzzle.width) ||
        snapshot.board.any((row) => row.any((cell) => !<int>{-1, 0, 1}.contains(cell)))) {
      throw ArgumentError('Invalid Nonogram snapshot.');
    }
    return NonogramSession(
      puzzle: snapshot.puzzle,
      board: snapshot.board,
    )..moves = snapshot.moves;
  }

  @override
  NonogramResult finish(NonogramSession session) => NonogramResult(
        completed: validate(session).isComplete,
        moves: session.moves,
      );
}
