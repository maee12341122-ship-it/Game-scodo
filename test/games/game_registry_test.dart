import 'package:flutter_test/flutter_test.dart';
import 'package:mind_orbit/features/games/domain/battleships_engine.dart';
import 'package:mind_orbit/features/games/domain/engine_contract.dart';
import 'package:mind_orbit/features/games/domain/futoshiki_engine.dart';
import 'package:mind_orbit/features/games/domain/game_registry.dart';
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
  test('core registry exposes all twelve puzzle engines', () {
    final registry = GameRegistry.core();
    expect(registry.engineFor('sudoku'), isA<SudokuEngine>());
    expect(registry.engineFor('nonogram'), isA<NonogramEngine>());
    expect(registry.engineFor('kakuro'), isA<KakuroEngine>());
    expect(registry.engineFor('futoshiki'), isA<FutoshikiEngine>());
    expect(registry.engineFor('shikaku'), isA<ShikakuEngine>());
    expect(registry.engineFor('battleships'), isA<BattleshipsEngine>());
    expect(registry.engineFor('skyscrapers'), isA<SkyscrapersEngine>());
    expect(registry.engineFor('sokoban'), isA<SokobanEngine>());
    expect(registry.engineFor('rush_hour'), isA<RushHourEngine>());
    expect(registry.engineFor('laser_lab'), isA<LaserLabEngine>());
    expect(registry.engineFor('tangram'), isA<TangramEngine>());
    expect(registry.engineFor('memory_match'), isA<MemoryMatchEngine>());
    expect(registry.gameIds, hasLength(12));
  });

  test('duplicate registrations and unknown ids are rejected', () {
    expect(
      () => GameRegistry(<GameEngine>[SudokuEngine(), SudokuEngine()]),
      throwsStateError,
    );
    expect(
      () => GameRegistry(<GameEngine>[SudokuEngine()]).engineFor('unknown'),
      throwsStateError,
    );
  });
}
