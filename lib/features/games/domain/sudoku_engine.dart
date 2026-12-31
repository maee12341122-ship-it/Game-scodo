import 'engine_contract.dart';

class SudokuPuzzle {
  SudokuPuzzle({
    required this.size,
    required this.boxRows,
    required this.boxColumns,
    required List<List<int>> givens,
    required List<List<int>> solution,
    this.diagonal = false,
  })  : givens = givens.map((row) => List<int>.from(row)).toList(),
        solution = solution.map((row) => List<int>.from(row)).toList() {
    if (size <= 0 || boxRows * boxColumns != size) {
      throw ArgumentError('Invalid Sudoku dimensions.');
    }
    if (this.givens.length != size ||
        this.solution.length != size ||
        this.givens.any((row) => row.length != size) ||
        this.solution.any((row) => row.length != size)) {
      throw ArgumentError('Sudoku grids must be square and match size.');
    }
    for (final row in this.givens) {
      if (row.any((value) => value < 0 || value > size)) {
        throw ArgumentError('Given value outside puzzle range.');
      }
    }
    if (this.solution.any((row) => row.any((value) => value < 1 || value > size))) {
      throw ArgumentError('Solution values must be within the puzzle range.');
    }
  }

  final int size;
  final int boxRows;
  final int boxColumns;
  final List<List<int>> givens;
  final List<List<int>> solution;
  final bool diagonal;
}

class SudokuSession {
  SudokuSession({
    required this.puzzle,
    required List<List<int>> board,
    this.moves = 0,
    this.errors = 0,
  }) : board = board.map((row) => List<int>.from(row)).toList();

  final SudokuPuzzle puzzle;
  final List<List<int>> board;
  int moves;
  int errors;
}

class SudokuMove {
  const SudokuMove(this.row, this.column, this.value);
  final int row;
  final int column;
  final int value;
}

class SudokuSnapshot {
  const SudokuSnapshot({
    required this.puzzle,
    required this.board,
    required this.moves,
    required this.errors,
  });

  final SudokuPuzzle puzzle;
  final List<List<int>> board;
  final int moves;
  final int errors;
}

class SudokuResult {
  const SudokuResult({
    required this.completed,
    required this.stars,
    required this.moves,
    required this.errors,
  });

  final bool completed;
  final int stars;
  final int moves;
  final int errors;
}

class SudokuEngine
    implements
        StatefulGameEngine<SudokuSession, SudokuPuzzle, SudokuMove,
            SudokuSnapshot, SudokuResult> {
  @override
  String get gameId => 'sudoku';

  @override
  Future<void> initialize() async {}

  @override
  SudokuSession createSession(SudokuPuzzle stage) =>
      SudokuSession(puzzle: stage, board: stage.givens);

  bool _inside(int row, int column, int size) =>
      row >= 0 && column >= 0 && row < size && column < size;

  bool _canPlace(List<List<int>> board, int row, int column, int value,
      SudokuPuzzle puzzle) {
    final size = puzzle.size;
    for (var index = 0; index < size; index++) {
      if (index != column && board[row][index] == value) return false;
      if (index != row && board[index][column] == value) return false;
    }

    final startRow = (row ~/ puzzle.boxRows) * puzzle.boxRows;
    final startColumn = (column ~/ puzzle.boxColumns) * puzzle.boxColumns;
    for (var r = startRow; r < startRow + puzzle.boxRows; r++) {
      for (var c = startColumn; c < startColumn + puzzle.boxColumns; c++) {
        if ((r != row || c != column) && board[r][c] == value) {
          return false;
        }
      }
    }

    if (puzzle.diagonal && row == column) {
      for (var index = 0; index < size; index++) {
        if (index != row && board[index][index] == value) return false;
      }
    }
    if (puzzle.diagonal && row + column == size - 1) {
      for (var index = 0; index < size; index++) {
        final otherColumn = size - 1 - index;
        if ((index != row || otherColumn != column) &&
            board[index][otherColumn] == value) {
          return false;
        }
      }
    }
    return true;
  }

  @override
  MoveOutcome<SudokuSession> applyMove(
      SudokuSession session, SudokuMove move) {
    final size = session.puzzle.size;
    if (!_inside(move.row, move.column, size) ||
        move.value < 0 ||
        move.value > size) {
      return MoveOutcome(
        accepted: false,
        session: session,
        message: 'move_out_of_range',
      );
    }
    if (session.puzzle.givens[move.row][move.column] != 0) {
      return MoveOutcome(
        accepted: false,
        session: session,
        message: 'fixed_cell',
      );
    }
    if (move.value != 0 &&
        !_canPlace(session.board, move.row, move.column, move.value,
            session.puzzle)) {
      session.errors++;
      return MoveOutcome(
        accepted: false,
        session: session,
        message: 'rule_conflict',
      );
    }
    session.board[move.row][move.column] = move.value;
    session.moves++;
    return MoveOutcome(accepted: true, session: session);
  }

  @override
  ValidationOutcome validate(SudokuSession session) {
    final size = session.puzzle.size;
    for (var row = 0; row < size; row++) {
      for (var column = 0; column < size; column++) {
        final value = session.board[row][column];
        if (value == 0) {
          return const ValidationOutcome(
            isValid: true,
            isComplete: false,
            message: 'incomplete',
          );
        }
        if (!_canPlace(session.board, row, column, value, session.puzzle)) {
          return const ValidationOutcome(
            isValid: false,
            isComplete: false,
            message: 'rule_conflict',
          );
        }
      }
    }
    final matchesSolution = _sameGrid(session.board, session.puzzle.solution);
    return ValidationOutcome(
      isValid: matchesSolution,
      isComplete: matchesSolution,
      message: matchesSolution ? 'solved' : 'incorrect_solution',
    );
  }

  bool _sameGrid(List<List<int>> left, List<List<int>> right) {
    if (left.length != right.length) return false;
    for (var row = 0; row < left.length; row++) {
      if (left[row].length != right[row].length) return false;
      for (var column = 0; column < left[row].length; column++) {
        if (left[row][column] != right[row][column]) return false;
      }
    }
    return true;
  }

  int countSolutions(SudokuPuzzle puzzle, {int limit = 2}) {
    if (limit < 1) throw ArgumentError.value(limit, 'limit');
    final board = puzzle.givens.map((row) => List<int>.from(row)).toList();
    var count = 0;

    bool solve() {
      if (count >= limit) return true;
      var targetRow = -1;
      var targetColumn = -1;
      for (var row = 0; row < puzzle.size && targetRow == -1; row++) {
        for (var column = 0; column < puzzle.size; column++) {
          if (board[row][column] == 0) {
            targetRow = row;
            targetColumn = column;
            break;
          }
        }
      }
      if (targetRow == -1) {
        count++;
        return count >= limit;
      }
      for (var value = 1; value <= puzzle.size; value++) {
        if (_canPlace(board, targetRow, targetColumn, value, puzzle)) {
          board[targetRow][targetColumn] = value;
          final reachedLimit = solve();
          board[targetRow][targetColumn] = 0;
          if (reachedLimit) return true;
        }
      }
      return false;
    }

    solve();
    return count;
  }

  @override
  HintOutcome generateHint(SudokuSession session, HintLevel level) {
    for (var row = 0; row < session.puzzle.size; row++) {
      for (var column = 0; column < session.puzzle.size; column++) {
        if (session.board[row][column] == 0) {
          if (level == HintLevel.reveal || level == HintLevel.nextStep) {
            return HintOutcome(
              available: true,
              message: 'hint_next_cell',
              row: row,
              column: column,
              value: session.puzzle.solution[row][column],
            );
          }
          return HintOutcome(
            available: true,
            message: 'hint_consider_cell',
            row: row,
            column: column,
          );
        }
      }
    }
    return const HintOutcome(available: false, message: 'no_hint_available');
  }

  @override
  SudokuSnapshot saveSession(SudokuSession session) => SudokuSnapshot(
        puzzle: session.puzzle,
        board: session.board.map((row) => List<int>.from(row)).toList(),
        moves: session.moves,
        errors: session.errors,
      );

  @override
  SudokuSession restoreSession(SudokuSnapshot snapshot) =>
      restoreWithPuzzle(snapshot.puzzle, snapshot);

  SudokuSession restoreWithPuzzle(
      SudokuPuzzle puzzle, SudokuSnapshot snapshot) {
    if (snapshot.board.length != puzzle.size ||
        snapshot.board.any((row) => row.length != puzzle.size)) {
      throw ArgumentError('Snapshot does not match puzzle dimensions.');
    }
    return SudokuSession(
      puzzle: puzzle,
      board: snapshot.board,
      moves: snapshot.moves,
      errors: snapshot.errors,
    );
  }

  @override
  SudokuResult finish(SudokuSession session) {
    final solved = validate(session).isComplete;
    final stars = !solved
        ? 0
        : session.errors == 0
            ? 3
            : session.errors <= 2
                ? 2
                : 1;
    return SudokuResult(
      completed: solved,
      stars: stars,
      moves: session.moves,
      errors: session.errors,
    );
  }
}
