import 'engine_contract.dart';

class FutoshikiCell {
  const FutoshikiCell(this.row, this.column);
  final int row;
  final int column;

  @override
  bool operator ==(Object other) =>
      other is FutoshikiCell && row == other.row && column == other.column;

  @override
  int get hashCode => Object.hash(row, column);
}

/// The value in [smaller] must be strictly less than the value in [larger].
class FutoshikiInequality {
  const FutoshikiInequality({
    required this.smaller,
    required this.larger,
  });
  final FutoshikiCell smaller;
  final FutoshikiCell larger;
}

class FutoshikiPuzzle {
  FutoshikiPuzzle({
    required this.size,
    required List<List<int>> givens,
    required List<FutoshikiInequality> inequalities,
  })  : givens = givens.map((row) => List<int>.from(row)).toList(),
        inequalities = List<FutoshikiInequality>.unmodifiable(inequalities) {
    if (size < 2 || this.givens.length != size ||
        this.givens.any((row) => row.length != size) ||
        this.givens.any((row) => row.any((value) => value < 0 || value > size))) {
      throw ArgumentError('Invalid Futoshiki dimensions or givens.');
    }
    bool inside(FutoshikiCell cell) =>
        cell.row >= 0 && cell.row < size &&
        cell.column >= 0 && cell.column < size;
    for (final inequality in this.inequalities) {
      if (!inside(inequality.smaller) || !inside(inequality.larger)) {
        throw ArgumentError('Futoshiki inequality is outside the board.');
      }
      final distance =
          (inequality.smaller.row - inequality.larger.row).abs() +
          (inequality.smaller.column - inequality.larger.column).abs();
      if (distance != 1) {
        throw ArgumentError('Futoshiki inequality cells must be adjacent.');
      }
    }
  }

  final int size;
  final List<List<int>> givens;
  final List<FutoshikiInequality> inequalities;
}

class FutoshikiSession {
  FutoshikiSession({
    required this.puzzle,
    required List<List<int>> board,
  }) : board = board.map((row) => List<int>.from(row)).toList();

  final FutoshikiPuzzle puzzle;
  final List<List<int>> board;
  int moves = 0;
  int errors = 0;
}

class FutoshikiMove {
  const FutoshikiMove(this.row, this.column, this.value);
  final int row;
  final int column;
  final int value;
}

class FutoshikiSnapshot {
  const FutoshikiSnapshot({
    required this.puzzle,
    required this.board,
    required this.moves,
    required this.errors,
  });
  final FutoshikiPuzzle puzzle;
  final List<List<int>> board;
  final int moves;
  final int errors;
}

class FutoshikiResult {
  const FutoshikiResult({
    required this.completed,
    required this.moves,
    required this.errors,
  });
  final bool completed;
  final int moves;
  final int errors;
}

class FutoshikiEngine
    implements
        StatefulGameEngine<FutoshikiSession, FutoshikiPuzzle, FutoshikiMove,
            FutoshikiSnapshot, FutoshikiResult> {
  @override
  String get gameId => 'futoshiki';

  @override
  Future<void> initialize() async {}

  @override
  FutoshikiSession createSession(FutoshikiPuzzle stage) => FutoshikiSession(
        puzzle: stage,
        board: stage.givens,
      );

  bool _inequalitiesValid(
      List<List<int>> board, FutoshikiPuzzle puzzle) {
    for (final rule in puzzle.inequalities) {
      final smaller = board[rule.smaller.row][rule.smaller.column];
      final larger = board[rule.larger.row][rule.larger.column];
      if (smaller != 0 && larger != 0 && smaller >= larger) return false;
    }
    return true;
  }

  bool _noDuplicates(List<List<int>> board, int size) {
    for (var row = 0; row < size; row++) {
      final rowValues = <int>{};
      final columnValues = <int>{};
      for (var index = 0; index < size; index++) {
        final rowValue = board[row][index];
        final columnValue = board[index][row];
        if (rowValue != 0 && !rowValues.add(rowValue)) return false;
        if (columnValue != 0 && !columnValues.add(columnValue)) return false;
      }
    }
    return true;
  }

  @override
  MoveOutcome<FutoshikiSession> applyMove(
      FutoshikiSession session, FutoshikiMove move) {
    final size = session.puzzle.size;
    if (move.row < 0 || move.row >= size ||
        move.column < 0 || move.column >= size ||
        move.value < 0 || move.value > size) {
      return MoveOutcome(accepted: false, session: session, message: 'move_out_of_range');
    }
    if (session.puzzle.givens[move.row][move.column] != 0) {
      return MoveOutcome(accepted: false, session: session, message: 'fixed_cell');
    }

    final previous = session.board[move.row][move.column];
    session.board[move.row][move.column] = move.value;
    if (!_noDuplicates(session.board, size) ||
        !_inequalitiesValid(session.board, session.puzzle)) {
      session.board[move.row][move.column] = previous;
      session.errors++;
      return MoveOutcome(accepted: false, session: session, message: 'constraint_conflict');
    }
    session.moves++;
    return MoveOutcome(accepted: true, session: session);
  }

  @override
  ValidationOutcome validate(FutoshikiSession session) {
    final size = session.puzzle.size;
    if (!_noDuplicates(session.board, size) ||
        !_inequalitiesValid(session.board, session.puzzle)) {
      return const ValidationOutcome(
        isValid: false,
        isComplete: false,
        message: 'constraint_conflict',
      );
    }
    if (session.board.any((row) => row.any((value) => value == 0))) {
      return const ValidationOutcome(
        isValid: true,
        isComplete: false,
        message: 'incomplete',
      );
    }
    return const ValidationOutcome(
      isValid: true,
      isComplete: true,
      message: 'solved',
    );
  }

  int countSolutions(FutoshikiPuzzle puzzle, {int limit = 2}) {
    if (limit < 1) throw ArgumentError.value(limit, 'limit');
    final board = puzzle.givens.map((row) => List<int>.from(row)).toList();
    var count = 0;

    bool solve() {
      if (count >= limit) return true;
      var targetRow = -1;
      var targetColumn = -1;
      var bestCandidates = <int>[];
      for (var row = 0; row < puzzle.size; row++) {
        for (var column = 0; column < puzzle.size; column++) {
          if (board[row][column] != 0) continue;
          final candidates = <int>[];
          for (var value = 1; value <= puzzle.size; value++) {
            board[row][column] = value;
            final valid = _noDuplicates(board, puzzle.size) &&
                _inequalitiesValid(board, puzzle);
            board[row][column] = 0;
            if (valid) candidates.add(value);
          }
          if (targetRow == -1 || candidates.length < bestCandidates.length) {
            targetRow = row;
            targetColumn = column;
            bestCandidates = candidates;
          }
          if (bestCandidates.isEmpty) return false;
          if (bestCandidates.length == 1) break;
        }
        if (bestCandidates.length == 1) break;
      }
      if (targetRow == -1) {
        count++;
        return count >= limit;
      }
      for (final value in bestCandidates) {
        board[targetRow][targetColumn] = value;
        if (solve()) {
          board[targetRow][targetColumn] = 0;
          return true;
        }
        board[targetRow][targetColumn] = 0;
      }
      return false;
    }

    if (!_noDuplicates(board, puzzle.size) ||
        !_inequalitiesValid(board, puzzle)) {
      return 0;
    }
    solve();
    return count;
  }

  List<int> _candidateValues(
    List<List<int>> board,
    FutoshikiPuzzle puzzle,
    int row,
    int column,
  ) {
    final candidates = <int>[];
    for (var value = 1; value <= puzzle.size; value++) {
      board[row][column] = value;
      final valid = _noDuplicates(board, puzzle.size) &&
          _inequalitiesValid(board, puzzle);
      board[row][column] = 0;
      if (valid) candidates.add(value);
    }
    return candidates;
  }

  List<List<int>>? _findSolutionBoard(FutoshikiSession session) {
    final puzzle = session.puzzle;
    final board = session.board.map((row) => List<int>.from(row)).toList();

    bool solve() {
      var targetRow = -1;
      var targetColumn = -1;
      var bestCandidates = <int>[];
      for (var row = 0; row < puzzle.size; row++) {
        for (var column = 0; column < puzzle.size; column++) {
          if (board[row][column] != 0) continue;
          final candidates = _candidateValues(board, puzzle, row, column);
          if (targetRow == -1 || candidates.length < bestCandidates.length) {
            targetRow = row;
            targetColumn = column;
            bestCandidates = candidates;
          }
          if (bestCandidates.isEmpty) return false;
          if (bestCandidates.length == 1) break;
        }
        if (bestCandidates.length == 1) break;
      }
      if (targetRow == -1) return true;
      for (final value in bestCandidates) {
        board[targetRow][targetColumn] = value;
        if (solve()) return true;
        board[targetRow][targetColumn] = 0;
      }
      return false;
    }

    if (!solve()) return null;
    return board.map((row) => List<int>.unmodifiable(row)).toList();
  }

  @override
  HintOutcome generateHint(FutoshikiSession session, HintLevel level) {
    for (var row = 0; row < session.puzzle.size; row++) {
      for (var column = 0; column < session.puzzle.size; column++) {
        if (session.board[row][column] != 0) continue;
        final candidates = _candidateValues(
          session.board,
          session.puzzle,
          row,
          column,
        );
        if (candidates.isEmpty) {
          return const HintOutcome(
            available: false,
            message: 'futoshiki_no_candidate',
          );
        }
        if (candidates.length == 1) {
          return HintOutcome(
            available: true,
            message: 'futoshiki_forced_value',
            row: row,
            column: column,
            value: candidates.single,
            detail: 'الرقم الوحيد الذي يحقق قيود الصف والعمود والمتباينات هو ${candidates.single}.',
          );
        }
        if (level == HintLevel.reveal || level == HintLevel.nextStep) {
          final solution = _findSolutionBoard(session);
          final value = solution?[row][column];
          if (value != null) {
            return HintOutcome(
              available: true,
              message: 'futoshiki_solution_value',
              row: row,
              column: column,
              value: value,
              detail: 'القيمة الصحيحة لهذه الخلية وفق حل يحقق جميع القيود هي $value.',
            );
          }
        }
        return HintOutcome(
          available: true,
          message: 'futoshiki_candidates',
          row: row,
          column: column,
          detail: 'الأرقام الممكنة حالياً لهذه الخلية: ${candidates.join('، ')}. احذف ما يخالف المتباينات المجاورة.',
        );
      }
    }
    return const HintOutcome(available: false, message: 'no_hint_available');
  }

  @override
  FutoshikiSnapshot saveSession(FutoshikiSession session) => FutoshikiSnapshot(
        puzzle: session.puzzle,
        board: session.board.map((row) => List<int>.from(row)).toList(),
        moves: session.moves,
        errors: session.errors,
      );

  @override
  FutoshikiSession restoreSession(FutoshikiSnapshot snapshot) {
    if (snapshot.board.length != snapshot.puzzle.size ||
        snapshot.board.any((row) => row.length != snapshot.puzzle.size) ||
        snapshot.board.any((row) => row.any((value) => value < 0 || value > snapshot.puzzle.size))) {
      throw ArgumentError('Invalid Futoshiki snapshot.');
    }
    return FutoshikiSession(
      puzzle: snapshot.puzzle,
      board: snapshot.board,
    )
      ..moves = snapshot.moves
      ..errors = snapshot.errors;
  }

  @override
  FutoshikiResult finish(FutoshikiSession session) => FutoshikiResult(
        completed: validate(session).isComplete,
        moves: session.moves,
        errors: session.errors,
      );
}
