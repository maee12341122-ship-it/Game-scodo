import 'package:flutter_test/flutter_test.dart';
import 'package:mind_orbit/features/games/domain/sudoku_engine.dart';

void main() {
  late SudokuEngine engine;
  late SudokuPuzzle puzzle;

  setUp(() {
    engine = SudokuEngine();
    puzzle = SudokuPuzzle(
      size: 4,
      boxRows: 2,
      boxColumns: 2,
      givens: const <List<int>>[
        <int>[1, 0, 0, 4],
        <int>[0, 4, 1, 0],
        <int>[2, 0, 4, 0],
        <int>[0, 3, 0, 1],
      ],
      solution: const <List<int>>[
        <int>[1, 2, 3, 4],
        <int>[3, 4, 1, 2],
        <int>[2, 1, 4, 3],
        <int>[4, 3, 2, 1],
      ],
    );
  });

  test('accepts valid values and rejects duplicate row values', () {
    final session = engine.createSession(puzzle);
    expect(engine.applyMove(session, const SudokuMove(0, 1, 2)).accepted, isTrue);
    final result = engine.applyMove(session, const SudokuMove(0, 2, 2));
    expect(result.accepted, isFalse);
    expect(result.message, 'rule_conflict');
  });

  test('does not let the player overwrite a given cell', () {
    final session = engine.createSession(puzzle);
    final result = engine.applyMove(session, const SudokuMove(0, 0, 2));
    expect(result.accepted, isFalse);
    expect(result.message, 'fixed_cell');
  });

  test('counts the unique solution for the sample 4x4 puzzle', () {
    expect(engine.countSolutions(puzzle), 1);
  });

  test('save and restore preserves board, moves and errors', () {
    final session = engine.createSession(puzzle);
    engine.applyMove(session, const SudokuMove(0, 1, 2));
    final restored = engine.restoreSession(engine.saveSession(session));
    expect(restored.board[0][1], 2);
    expect(restored.moves, 1);
    expect(restored.errors, 0);
  });

  test('validates a completed solved board', () {
    final session = engine.createSession(puzzle);
    for (var row = 0; row < puzzle.size; row++) {
      for (var column = 0; column < puzzle.size; column++) {
        if (session.board[row][column] == 0) {
          session.board[row][column] = puzzle.solution[row][column];
        }
      }
    }
    expect(engine.validate(session).isComplete, isTrue);
    expect(engine.finish(session).stars, 3);
  });
}
