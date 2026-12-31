import 'package:flutter_test/flutter_test.dart';
import 'package:mind_orbit/features/games/domain/engine_contract.dart';
import 'package:mind_orbit/features/games/domain/game_registry.dart';
import 'package:mind_orbit/features/games/domain/memory_match_engine.dart';
import 'package:mind_orbit/features/games/domain/sokoban_engine.dart';
import 'package:mind_orbit/features/games/domain/sudoku_engine.dart';

void main() {
  test('registry resolves each registered engine by stable game id', () {
    final registry = GameRegistry(<GameEngine>[
      SudokuEngine(),
      MemoryMatchEngine(),
      SokobanEngine(),
    ]);

    expect(registry.engineFor('sudoku'), isA<SudokuEngine>());
    expect(registry.engineFor('memory_match'), isA<MemoryMatchEngine>());
    expect(registry.engineFor('sokoban'), isA<SokobanEngine>());
  });

  test('registry rejects duplicate ids and unknown game lookup', () {
    expect(
      () => GameRegistry(<GameEngine>[SudokuEngine(), SudokuEngine()]),
      throwsStateError,
    );
    final registry = GameRegistry(<GameEngine>[SudokuEngine()]);
    expect(() => registry.engineFor('unknown'), throwsStateError);
  });
}
