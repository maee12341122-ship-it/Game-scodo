import 'engine_contract.dart';

class KakuroCell {
  const KakuroCell(this.row, this.column);

  final int row;
  final int column;

  @override
  bool operator ==(Object other) =>
      other is KakuroCell && row == other.row && column == other.column;

  @override
  int get hashCode => Object.hash(row, column);
}

enum KakuroRunDirection { across, down }

class KakuroRun {
  KakuroRun({
    required this.direction,
    required this.target,
    required List<KakuroCell> cells,
  }) : cells = List<KakuroCell>.unmodifiable(cells) {
    if (target < 1 || this.cells.isEmpty ||
        this.cells.toSet().length != this.cells.length) {
      throw ArgumentError('Invalid Kakuro run.');
    }
    final length = this.cells.length;
    final minimum = length * (length + 1) ~/ 2;
    final maximum = length * (19 - length) ~/ 2;
    if (length > 9 || target < minimum || target > maximum) {
      throw ArgumentError('Kakuro run target cannot be formed with unique digits.');
    }
    for (var i = 1; i < this.cells.length; i++) {
      final previous = this.cells[i - 1];
      final current = this.cells[i];
      final contiguous = direction == KakuroRunDirection.across
          ? current.row == previous.row && current.column == previous.column + 1
          : current.column == previous.column && current.row == previous.row + 1;
      if (!contiguous) {
        throw ArgumentError('Kakuro run cells must be contiguous and ordered.');
      }
    }
  }

  final KakuroRunDirection direction;
  final int target;
  final List<KakuroCell> cells;
}

class KakuroPuzzle {
  KakuroPuzzle({
    required this.width,
    required this.height,
    required List<KakuroRun> runs,
  }) : runs = List<KakuroRun>.unmodifiable(runs) {
    if (width < 1 || height < 1 || this.runs.isEmpty) {
      throw ArgumentError('Invalid Kakuro board dimensions or runs.');
    }
    final coverage = <KakuroCell, Set<KakuroRunDirection>>{};
    for (final run in this.runs) {
      for (final cell in run.cells) {
        if (cell.row < 0 || cell.row >= height ||
            cell.column < 0 || cell.column >= width) {
          throw ArgumentError('Kakuro run contains an out-of-bounds cell.');
        }
        coverage.putIfAbsent(cell, () => <KakuroRunDirection>{})
            .add(run.direction);
      }
    }
    if (coverage.values.any((directions) => directions.length != 2)) {
      throw ArgumentError('Each Kakuro white cell must belong to one across and one down run.');
    }
  }

  final int width;
  final int height;
  final List<KakuroRun> runs;

  Iterable<KakuroRun> runsFor(KakuroCell cell) =>
      runs.where((run) => run.cells.contains(cell));
}

class KakuroSession {
  KakuroSession({
    required this.puzzle,
    required List<List<int>> board,
  }) : board = board.map((row) => List<int>.from(row)).toList();

  final KakuroPuzzle puzzle;
  final List<List<int>> board;
  int moves = 0;
  int errors = 0;
}

class KakuroMove {
  const KakuroMove(this.row, this.column, this.value);
  final int row;
  final int column;
  final int value;
}

class KakuroSnapshot {
  const KakuroSnapshot({
    required this.puzzle,
    required this.board,
    required this.moves,
    required this.errors,
  });
  final KakuroPuzzle puzzle;
  final List<List<int>> board;
  final int moves;
  final int errors;
}

class KakuroResult {
  const KakuroResult({
    required this.completed,
    required this.moves,
    required this.errors,
  });
  final bool completed;
  final int moves;
  final int errors;
}

class KakuroEngine
    implements
        StatefulGameEngine<KakuroSession, KakuroPuzzle, KakuroMove,
            KakuroSnapshot, KakuroResult> {
  @override
  String get gameId => 'kakuro';

  @override
  Future<void> initialize() async {}

  @override
  KakuroSession createSession(KakuroPuzzle stage) => KakuroSession(
        puzzle: stage,
        board: List<List<int>>.generate(
          stage.height,
          (_) => List<int>.filled(stage.width, 0),
        ),
      );

  bool _validMove(KakuroSession session, KakuroCell cell, int value) {
    if (value == 0) return true;
    for (final run in session.puzzle.runsFor(cell)) {
      var sum = 0;
      var emptyCells = 0;
      final used = <int>{};
      for (final runCell in run.cells) {
        final current = runCell == cell
            ? value
            : session.board[runCell.row][runCell.column];
        if (current == 0) {
          emptyCells++;
          continue;
        }
        if (current < 1 || current > 9 || !used.add(current)) return false;
        sum += current;
      }
      if (sum > run.target) return false;
      if (emptyCells == 0 && sum != run.target) return false;
      if (emptyCells > 0 && sum >= run.target) return false;
    }
    return true;
  }

  @override
  MoveOutcome<KakuroSession> applyMove(
      KakuroSession session, KakuroMove move) {
    if (move.row < 0 || move.row >= session.puzzle.height ||
        move.column < 0 || move.column >= session.puzzle.width ||
        move.value < 0 || move.value > 9) {
      return MoveOutcome(accepted: false, session: session, message: 'move_out_of_range');
    }
    final cell = KakuroCell(move.row, move.column);
    if (session.puzzle.runsFor(cell).isEmpty) {
      return MoveOutcome(accepted: false, session: session, message: 'not_a_white_cell');
    }
    if (!_validMove(session, cell, move.value)) {
      session.errors++;
      return MoveOutcome(accepted: false, session: session, message: 'run_constraint_conflict');
    }
    session.board[move.row][move.column] = move.value;
    session.moves++;
    return MoveOutcome(accepted: true, session: session);
  }

  @override
  ValidationOutcome validate(KakuroSession session) {
    final whiteCells = session.puzzle.runs.expand((run) => run.cells).toSet();
    if (whiteCells.any((cell) => session.board[cell.row][cell.column] == 0)) {
      return const ValidationOutcome(isValid: true, isComplete: false, message: 'incomplete');
    }
    for (final run in session.puzzle.runs) {
      var sum = 0;
      final used = <int>{};
      for (final cell in run.cells) {
        final value = session.board[cell.row][cell.column];
        if (value < 1 || value > 9 || !used.add(value)) {
          return const ValidationOutcome(
            isValid: false,
            isComplete: false,
            message: 'run_duplicate_or_invalid_digit',
          );
        }
        sum += value;
      }
      if (sum != run.target) {
        return const ValidationOutcome(
          isValid: false,
          isComplete: false,
          message: 'run_sum_mismatch',
        );
      }
    }
    return const ValidationOutcome(isValid: true, isComplete: true, message: 'solved');
  }

  bool _canChooseSum(
    List<int> digits,
    int remainingCount,
    int target,
  ) {
    if (remainingCount == 0) return target == 0;
    if (digits.length < remainingCount) return false;

    bool search(int start, int count, int sum) {
      if (count == 0) return sum == 0;
      if (digits.length - start < count) return false;
      for (var index = start; index <= digits.length - count; index++) {
        if (search(index + 1, count - 1, sum - digits[index])) return true;
      }
      return false;
    }

    return search(0, remainingCount, target);
  }

  bool _candidateFitsRun(
    KakuroSession session,
    KakuroRun run,
    KakuroCell cell,
    int candidate,
  ) {
    var usedSum = candidate;
    var remainingCells = 0;
    final usedDigits = <int>{candidate};
    for (final runCell in run.cells) {
      if (runCell == cell) continue;
      final value = session.board[runCell.row][runCell.column];
      if (value == 0) {
        remainingCells++;
        continue;
      }
      if (value < 1 || value > 9 || !usedDigits.add(value)) return false;
      usedSum += value;
    }
    final remainingSum = run.target - usedSum;
    if (remainingSum < 0) return false;
    final available = <int>[
      for (var digit = 1; digit <= 9; digit++)
        if (!usedDigits.contains(digit)) digit,
    ];
    return _canChooseSum(available, remainingCells, remainingSum);
  }

  List<int> _possibleValues(KakuroSession session, KakuroCell cell) {
    final runs = session.puzzle.runsFor(cell).toList();
    if (runs.isEmpty) return const <int>[];
    return <int>[
      for (var value = 1; value <= 9; value++)
        if (runs.every((run) => _candidateFitsRun(session, run, cell, value)))
          value,
    ];
  }

  @override
  HintOutcome generateHint(KakuroSession session, HintLevel level) {
    for (var row = 0; row < session.puzzle.height; row++) {
      for (var column = 0; column < session.puzzle.width; column++) {
        final cell = KakuroCell(row, column);
        if (session.board[row][column] != 0 ||
            session.puzzle.runsFor(cell).isEmpty) {
          continue;
        }
        final candidates = _possibleValues(session, cell);
        if (candidates.isEmpty) {
          return const HintOutcome(
            available: false,
            message: 'kakuro_no_candidate',
          );
        }
        if (candidates.length == 1) {
          return HintOutcome(
            available: true,
            message: 'kakuro_forced_digit',
            row: row,
            column: column,
            value: candidates.single,
            detail: 'الرقم الوحيد الذي يحقق مجموعي التقاطع دون تكرار هو ${candidates.single}.',
          );
        }
        return HintOutcome(
          available: true,
          message: 'consider_kakuro_cross_sum',
          row: row,
          column: column,
          detail: 'بعد مراجعة مجموع الصف والعمود، الأرقام المرشحة هنا هي: ${candidates.join('، ')}.',
        );
      }
    }
    return const HintOutcome(available: false, message: 'no_hint_available');
  }

  @override
  KakuroSnapshot saveSession(KakuroSession session) => KakuroSnapshot(
        puzzle: session.puzzle,
        board: session.board.map((row) => List<int>.from(row)).toList(),
        moves: session.moves,
        errors: session.errors,
      );

  @override
  KakuroSession restoreSession(KakuroSnapshot snapshot) {
    if (snapshot.board.length != snapshot.puzzle.height ||
        snapshot.board.any((row) => row.length != snapshot.puzzle.width) ||
        snapshot.board.any((row) => row.any((value) => value < 0 || value > 9))) {
      throw ArgumentError('Invalid Kakuro snapshot.');
    }
    return KakuroSession(
      puzzle: snapshot.puzzle,
      board: snapshot.board,
    )
      ..moves = snapshot.moves
      ..errors = snapshot.errors;
  }

  @override
  KakuroResult finish(KakuroSession session) => KakuroResult(
        completed: validate(session).isComplete,
        moves: session.moves,
        errors: session.errors,
      );
}
