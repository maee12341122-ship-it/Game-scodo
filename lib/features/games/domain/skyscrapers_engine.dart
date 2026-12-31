import 'engine_contract.dart';

class SkyscrapersPuzzle {
  SkyscrapersPuzzle({
    required this.size,
    required List<List<int>> givens,
    required List<int> top,
    required List<int> bottom,
    required List<int> left,
    required List<int> right,
  })  : givens = givens.map((row) => List<int>.from(row)).toList(),
        top = List<int>.from(top),
        bottom = List<int>.from(bottom),
        left = List<int>.from(left),
        right = List<int>.from(right) {
    if (size < 2 || size > 9 ||
        this.givens.length != size ||
        this.givens.any((row) => row.length != size) ||
        <List<int>>[this.top, this.bottom, this.left, this.right]
            .any((clues) => clues.length != size ||
                clues.any((clue) => clue < 0 || clue > size)) ||
        this.givens.any((row) => row.any((value) => value < 0 || value > size))) {
      throw ArgumentError('Invalid Skyscrapers dimensions, givens or clues.');
    }
  }

  final int size;
  final List<List<int>> givens;
  final List<int> top;
  final List<int> bottom;
  final List<int> left;
  final List<int> right;
}

class SkyscrapersSession {
  SkyscrapersSession({
    required this.puzzle,
    required List<List<int>> board,
  }) : board = board.map((row) => List<int>.from(row)).toList();

  final SkyscrapersPuzzle puzzle;
  final List<List<int>> board;
  int moves = 0;
  int errors = 0;
}

class SkyscrapersMove {
  const SkyscrapersMove(this.row, this.column, this.height);
  final int row;
  final int column;
  final int height;
}

class SkyscrapersSnapshot {
  const SkyscrapersSnapshot({
    required this.puzzle,
    required this.board,
    required this.moves,
    required this.errors,
  });
  final SkyscrapersPuzzle puzzle;
  final List<List<int>> board;
  final int moves;
  final int errors;
}

class SkyscrapersResult {
  const SkyscrapersResult({
    required this.completed,
    required this.moves,
    required this.errors,
  });
  final bool completed;
  final int moves;
  final int errors;
}

class SkyscrapersEngine
    implements
        StatefulGameEngine<SkyscrapersSession, SkyscrapersPuzzle,
            SkyscrapersMove, SkyscrapersSnapshot, SkyscrapersResult> {
  @override
  String get gameId => 'skyscrapers';

  @override
  Future<void> initialize() async {}

  @override
  SkyscrapersSession createSession(SkyscrapersPuzzle stage) =>
      SkyscrapersSession(puzzle: stage, board: stage.givens);

  int _visibleCount(List<int> heights) {
    var maximum = 0;
    var visible = 0;
    for (final height in heights) {
      if (height > maximum) {
        maximum = height;
        visible++;
      }
    }
    return visible;
  }

  List<int> _column(List<List<int>> board, int column) =>
      <int>[for (var row = 0; row < board.length; row++) board[row][column]];

  bool _noDuplicates(List<List<int>> board, int size) {
    for (var row = 0; row < size; row++) {
      final rows = <int>{};
      final columns = <int>{};
      for (var index = 0; index < size; index++) {
        final rowValue = board[row][index];
        final columnValue = board[index][row];
        if (rowValue != 0 && !rows.add(rowValue)) return false;
        if (columnValue != 0 && !columns.add(columnValue)) return false;
      }
    }
    return true;
  }

  bool _completedLinesRespectClues(
      List<List<int>> board, SkyscrapersPuzzle puzzle) {
    final size = puzzle.size;
    for (var row = 0; row < size; row++) {
      final line = board[row];
      if (!line.contains(0)) {
        final left = puzzle.left[row];
        final right = puzzle.right[row];
        if (left != 0 && _visibleCount(line) != left) return false;
        if (right != 0 && _visibleCount(line.reversed.toList()) != right) return false;
      }
    }
    for (var column = 0; column < size; column++) {
      final line = _column(board, column);
      if (!line.contains(0)) {
        final top = puzzle.top[column];
        final bottom = puzzle.bottom[column];
        if (top != 0 && _visibleCount(line) != top) return false;
        if (bottom != 0 && _visibleCount(line.reversed.toList()) != bottom) return false;
      }
    }
    return true;
  }

  @override
  MoveOutcome<SkyscrapersSession> applyMove(
      SkyscrapersSession session, SkyscrapersMove move) {
    final size = session.puzzle.size;
    if (move.row < 0 || move.row >= size ||
        move.column < 0 || move.column >= size ||
        move.height < 0 || move.height > size) {
      return MoveOutcome(
        accepted: false,
        session: session,
        message: 'move_out_of_range',
      );
    }
    if (session.puzzle.givens[move.row][move.column] != 0) {
      return MoveOutcome(accepted: false, session: session, message: 'fixed_cell');
    }

    final previous = session.board[move.row][move.column];
    session.board[move.row][move.column] = move.height;
    if (!_noDuplicates(session.board, size) ||
        !_completedLinesRespectClues(session.board, session.puzzle)) {
      session.board[move.row][move.column] = previous;
      session.errors++;
      return MoveOutcome(
        accepted: false,
        session: session,
        message: 'visibility_or_latin_constraint_conflict',
      );
    }
    session.moves++;
    return MoveOutcome(accepted: true, session: session);
  }

  @override
  ValidationOutcome validate(SkyscrapersSession session) {
    final size = session.puzzle.size;
    if (!_noDuplicates(session.board, size) ||
        !_completedLinesRespectClues(session.board, session.puzzle)) {
      return const ValidationOutcome(
        isValid: false,
        isComplete: false,
        message: 'visibility_or_latin_constraint_conflict',
      );
    }
    if (session.board.any((row) => row.contains(0))) {
      return const ValidationOutcome(isValid: true, isComplete: false, message: 'incomplete');
    }
    return const ValidationOutcome(isValid: true, isComplete: true, message: 'solved');
  }

  int countSolutions(SkyscrapersPuzzle puzzle, {int limit = 2}) {
    if (limit < 1) throw ArgumentError.value(limit, 'limit');
    final board = puzzle.givens.map((row) => List<int>.from(row)).toList();
    var count = 0;

    bool solve() {
      if (count >= limit) return true;
      var targetRow = -1;
      var targetColumn = -1;
      var bestCandidates = <int>[];
      for (var row = 0; row < puzzle.size && targetRow == -1; row++) {
        for (var column = 0; column < puzzle.size; column++) {
          if (board[row][column] != 0) continue;
          final candidates = <int>[];
          for (var value = 1; value <= puzzle.size; value++) {
            board[row][column] = value;
            if (_noDuplicates(board, puzzle.size) &&
                _completedLinesRespectClues(board, puzzle)) {
              candidates.add(value);
            }
            board[row][column] = 0;
          }
          if (targetRow == -1 || candidates.length < bestCandidates.length) {
            targetRow = row;
            targetColumn = column;
            bestCandidates = candidates;
          }
          if (bestCandidates.isEmpty || bestCandidates.length == 1) break;
        }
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
        !_completedLinesRespectClues(board, puzzle)) {
      return 0;
    }
    solve();
    return count;
  }

  List<int> _candidateValues(
    List<List<int>> board,
    SkyscrapersPuzzle puzzle,
    int row,
    int column,
  ) {
    final candidates = <int>[];
    for (var value = 1; value <= puzzle.size; value++) {
      board[row][column] = value;
      final valid = _noDuplicates(board, puzzle.size) &&
          _completedLinesRespectClues(board, puzzle);
      board[row][column] = 0;
      if (valid) candidates.add(value);
    }
    return candidates;
  }

  List<List<int>>? _findSolutionBoard(SkyscrapersSession session) {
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
  HintOutcome generateHint(SkyscrapersSession session, HintLevel level) {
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
            message: 'skyscrapers_no_candidate',
          );
        }
        if (candidates.length == 1) {
          return HintOutcome(
            available: true,
            message: 'skyscrapers_forced_height',
            row: row,
            column: column,
            value: candidates.single,
            detail: 'الارتفاع الوحيد الذي لا يتعارض مع الصف والعمود هو ${candidates.single}.',
          );
        }
        if (level == HintLevel.reveal || level == HintLevel.nextStep) {
          final solution = _findSolutionBoard(session);
          final value = solution?[row][column];
          if (value != null) {
            return HintOutcome(
              available: true,
              message: 'skyscrapers_solution_height',
              row: row,
              column: column,
              value: value,
              detail: 'الارتفاع الصحيح لهذه الخلية في حل يحقق تلميحات الحواف هو $value.',
            );
          }
        }
        return HintOutcome(
          available: true,
          message: 'consider_visible_buildings_from_edges',
          row: row,
          column: column,
          detail: 'الأرقام الممكنة لهذه الخلية حالياً: ${candidates.join('، ')}. قارن ظهور المباني من الحواف قبل الاختيار.',
        );
      }
    }
    return const HintOutcome(available: false, message: 'no_hint_available');
  }

  @override
  SkyscrapersSnapshot saveSession(SkyscrapersSession session) => SkyscrapersSnapshot(
        puzzle: session.puzzle,
        board: session.board.map((row) => List<int>.from(row)).toList(),
        moves: session.moves,
        errors: session.errors,
      );

  @override
  SkyscrapersSession restoreSession(SkyscrapersSnapshot snapshot) {
    if (snapshot.board.length != snapshot.puzzle.size ||
        snapshot.board.any((row) => row.length != snapshot.puzzle.size) ||
        snapshot.board.any((row) => row.any((value) => value < 0 || value > snapshot.puzzle.size))) {
      throw ArgumentError('Invalid Skyscrapers snapshot.');
    }
    return SkyscrapersSession(
      puzzle: snapshot.puzzle,
      board: snapshot.board,
    )
      ..moves = snapshot.moves
      ..errors = snapshot.errors;
  }

  @override
  SkyscrapersResult finish(SkyscrapersSession session) => SkyscrapersResult(
        completed: validate(session).isComplete,
        moves: session.moves,
        errors: session.errors,
      );
}
