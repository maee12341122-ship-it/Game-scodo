import 'package:flutter_test/flutter_test.dart';
import 'package:mind_orbit/features/games/domain/battleships_engine.dart';
import 'package:mind_orbit/features/games/domain/futoshiki_engine.dart';
import 'package:mind_orbit/features/games/domain/kakuro_engine.dart';
import 'package:mind_orbit/features/games/domain/laser_lab_engine.dart';
import 'package:mind_orbit/features/games/domain/memory_match_engine.dart';
import 'package:mind_orbit/features/games/domain/nonogram_engine.dart';
import 'package:mind_orbit/features/games/domain/rush_hour_engine.dart';
import 'package:mind_orbit/features/games/domain/shikaku_engine.dart';
import 'package:mind_orbit/features/games/domain/skyscrapers_engine.dart';
import 'package:mind_orbit/features/games/domain/sokoban_engine.dart';
import 'package:mind_orbit/features/games/domain/sudoku_engine.dart';
import 'package:mind_orbit/features/games/domain/tangram_engine.dart';

void main() {
  test('Sudoku starter stage is uniquely solvable and completes', () {
    final puzzle = SudokuPuzzle(
      size: 4,
      boxRows: 2,
      boxColumns: 2,
      givens: const [
        [1, 0, 0, 4],
        [0, 4, 1, 0],
        [2, 0, 4, 0],
        [0, 3, 0, 1],
      ],
      solution: const [
        [1, 2, 3, 4],
        [3, 4, 1, 2],
        [2, 1, 4, 3],
        [4, 3, 2, 1],
      ],
    );
    final engine = SudokuEngine();
    expect(engine.countSolutions(puzzle), 1);
    final session = engine.createSession(puzzle);
    for (var row = 0; row < 4; row++) {
      for (var col = 0; col < 4; col++) {
        if (session.board[row][col] == 0) {
          expect(
            engine.applyMove(session, SudokuMove(row, col, puzzle.solution[row][col])).accepted,
            isTrue,
          );
        }
      }
    }
    expect(engine.validate(session).isComplete, isTrue);
  });

  test('Nonogram sample row and column clues match its solution', () {
    final puzzle = NonogramPuzzle(
      width: 5,
      height: 5,
      rowClues: const [[3], [5], [5], [3], [1]],
      columnClues: const [[2], [4], [5], [4], [2]],
      solution: const [
        [false, true, true, true, false],
        [true, true, true, true, true],
        [true, true, true, true, true],
        [false, true, true, true, false],
        [false, false, true, false, false],
      ],
    );
    final engine = NonogramEngine();
    final session = engine.createSession(puzzle);
    for (var row = 0; row < 5; row++) {
      for (var col = 0; col < 5; col++) {
        final state = puzzle.solution[row][col] ? 1 : -1;
        engine.applyMove(session, NonogramMove(row, col, state));
      }
    }
    expect(engine.validate(session).isComplete, isTrue);
  });

  test('Kakuro cross sums and unique digits solve the starter stage', () {
    final puzzle = KakuroPuzzle(width: 2, height: 2, runs: [
      KakuroRun(direction: KakuroRunDirection.across, target: 3, cells: const [KakuroCell(0, 0), KakuroCell(0, 1)]),
      KakuroRun(direction: KakuroRunDirection.across, target: 4, cells: const [KakuroCell(1, 0), KakuroCell(1, 1)]),
      KakuroRun(direction: KakuroRunDirection.down, target: 4, cells: const [KakuroCell(0, 0), KakuroCell(1, 0)]),
      KakuroRun(direction: KakuroRunDirection.down, target: 3, cells: const [KakuroCell(0, 1), KakuroCell(1, 1)]),
    ]);
    final engine = KakuroEngine();
    final session = engine.createSession(puzzle);
    for (var r = 0; r < 2; r++) {
      for (var c = 0; c < 2; c++) {
        const values = [[1, 2], [3, 1]];
        expect(engine.applyMove(session, KakuroMove(r, c, values[r][c])).accepted, isTrue);
      }
    }
    expect(engine.validate(session).isComplete, isTrue);
  });

  test('Futoshiki starter has one Latin-square solution', () {
    final puzzle = FutoshikiPuzzle(
      size: 4,
      givens: const [
        [1, 0, 3, 4],
        [3, 4, 0, 2],
        [2, 1, 4, 0],
        [4, 3, 2, 1],
      ],
      inequalities: const [
        FutoshikiInequality(smaller: FutoshikiCell(0, 1), larger: FutoshikiCell(0, 2)),
        FutoshikiInequality(smaller: FutoshikiCell(1, 2), larger: FutoshikiCell(1, 3)),
        FutoshikiInequality(smaller: FutoshikiCell(2, 1), larger: FutoshikiCell(2, 2)),
      ],
    );
    final engine = FutoshikiEngine();
    expect(engine.countSolutions(puzzle), 1);
    final session = engine.createSession(puzzle);
    for (final move in const [
      FutoshikiMove(0, 1, 2),
      FutoshikiMove(1, 2, 1),
      FutoshikiMove(2, 3, 3),
    ]) {
      expect(engine.applyMove(session, move).accepted, isTrue);
    }
    expect(engine.validate(session).isComplete, isTrue);
  });

  test('Shikaku rectangles exactly partition the starter board', () {
    final puzzle = ShikakuPuzzle(width: 3, height: 2, clues: const [
      ShikakuClue(cell: ShikakuCell(0, 1), area: 3),
      ShikakuClue(cell: ShikakuCell(1, 1), area: 3),
    ]);
    final engine = ShikakuEngine();
    final session = engine.createSession(puzzle);
    expect(engine.applyMove(session, const ShikakuMove(top: 0, left: 0, height: 1, width: 3)).accepted, isTrue);
    expect(engine.applyMove(session, const ShikakuMove(top: 1, left: 0, height: 1, width: 3)).accepted, isTrue);
    expect(engine.validate(session).isComplete, isTrue);
  });

  test('Battleships placement matches all row and column clues', () {
    final puzzle = BattleshipsPuzzle(
      width: 4,
      height: 4,
      fleet: const [2],
      rowCounts: const [2, 0, 0, 0],
      columnCounts: const [1, 1, 0, 0],
    );
    final engine = BattleshipsEngine();
    final session = engine.createSession(puzzle);
    expect(
      engine.applyMove(session, const BattleshipsMove(shipIndex: 0, row: 0, column: 0, horizontal: true)).accepted,
      isTrue,
    );
    expect(engine.validate(session).isComplete, isTrue);
  });

  test('Skyscrapers sample vision clues are consistent with the Latin solution', () {
    final puzzle = SkyscrapersPuzzle(
      size: 4,
      givens: const [
        [1, 2, 0, 4],
        [3, 0, 1, 2],
        [2, 1, 4, 0],
        [0, 3, 2, 1],
      ],
      top: const [3, 2, 2, 1],
      bottom: const [1, 2, 2, 3],
      left: const [4, 2, 2, 1],
      right: const [1, 2, 2, 4],
    );
    final engine = SkyscrapersEngine();
    final session = engine.createSession(puzzle);
    for (final move in const [
      SkyscrapersMove(0, 2, 3),
      SkyscrapersMove(1, 1, 4),
      SkyscrapersMove(2, 3, 3),
      SkyscrapersMove(3, 0, 4),
    ]) {
      expect(engine.applyMove(session, move).accepted, isTrue);
    }
    expect(engine.validate(session).isComplete, isTrue);
  });

  test('Sokoban sample route pushes the crate onto its goal', () {
    final stage = SokobanStage(
      width: 5,
      height: 5,
      playerStart: const GridPoint(1, 1),
      walls: <GridPoint>{
        for (var x = 0; x < 5; x++) GridPoint(x, 0),
        for (var x = 0; x < 5; x++) GridPoint(x, 4),
        for (var y = 0; y < 5; y++) GridPoint(0, y),
        for (var y = 0; y < 5; y++) GridPoint(4, y),
      },
      crates: <GridPoint>{const GridPoint(2, 2)},
      goals: <GridPoint>{const GridPoint(3, 2)},
    );
    final engine = SokobanEngine();
    final session = engine.createSession(stage);
    expect(engine.applyMove(session, SokobanDirection.down).accepted, isTrue);
    expect(engine.applyMove(session, SokobanDirection.right).accepted, isTrue);
    expect(engine.validate(session).isComplete, isTrue);
  });

  test('Rush Hour starter exits in two vehicle moves', () {
    final puzzle = RushHourPuzzle(
      size: 4,
      exitRow: 1,
      targetVehicleId: 'red',
      vehicles: const [
        RushHourVehicle(id: 'red', length: 2, axis: VehicleAxis.horizontal, row: 1, column: 0),
        RushHourVehicle(id: 'blue', length: 2, axis: VehicleAxis.vertical, row: 0, column: 2),
      ],
    );
    final engine = RushHourEngine();
    expect(engine.minimumMovesToExit(puzzle), 2);
    final session = engine.createSession(puzzle);
    expect(engine.applyMove(session, const RushHourMove('blue', 2)).accepted, isTrue);
    expect(engine.applyMove(session, const RushHourMove('red', 2)).accepted, isTrue);
    expect(engine.validate(session).isComplete, isTrue);
  });

  test('Laser Lab starter reaches target after rotating its mirror once', () {
    final puzzle = LaserPuzzle(
      width: 3,
      height: 3,
      source: const LaserCell(1, 0),
      direction: LaserDirection.right,
      target: const LaserCell(0, 1),
      mirrors: {const LaserCell(1, 1): LaserMirror.backslash},
      walls: const {},
    );
    final engine = LaserLabEngine();
    final session = engine.createSession(puzzle);
    expect(engine.trace(session).reachedTarget, isFalse);
    expect(engine.applyMove(session, const LaserMove(LaserCell(1, 1))).accepted, isTrue);
    expect(engine.trace(session).reachedTarget, isTrue);
  });

  test('Four-triangle Tangram example tiles the square exactly', () {
    const triangle = [
      TangramPoint(0, 0), TangramPoint(2, 0), TangramPoint(1, 1),
    ];
    final puzzle = TangramPuzzle(
      target: const [
        TangramPoint(0, 0), TangramPoint(2, 0),
        TangramPoint(2, 2), TangramPoint(0, 2),
      ],
      pieces: [
        TangramPieceDefinition(id: 'triangle_a', vertices: triangle),
        TangramPieceDefinition(id: 'triangle_b', vertices: triangle),
        TangramPieceDefinition(id: 'triangle_c', vertices: triangle),
        TangramPieceDefinition(id: 'triangle_d', vertices: triangle),
      ],
    );
    final engine = TangramEngine();
    final session = engine.createSession(puzzle);
    for (final move in const [
      TangramMove(pieceId: 'triangle_a', x: 0, y: 0, turns: 0),
      TangramMove(pieceId: 'triangle_b', x: 0, y: 2, turns: 3),
      TangramMove(pieceId: 'triangle_c', x: 2, y: 0, turns: 1),
      TangramMove(pieceId: 'triangle_d', x: 2, y: 2, turns: 2),
    ]) {
      expect(engine.applyMove(session, move).accepted, isTrue);
    }
    expect(engine.validate(session).isComplete, isTrue);
  });

  test('Memory Match starter finds all three pairs', () {
    final engine = MemoryMatchEngine();
    final session = engine.createSession(MemoryMatchStage(
      cards: const ['orbit', 'moon', 'star', 'orbit', 'moon', 'star'],
    ));
    for (final pair in const [[0, 3], [1, 4], [2, 5]]) {
      expect(engine.applyMove(session, MemoryMatchMove(pair[0])).accepted, isTrue);
      expect(engine.applyMove(session, MemoryMatchMove(pair[1])).accepted, isTrue);
    }
    expect(engine.validate(session).isComplete, isTrue);
  });
}
