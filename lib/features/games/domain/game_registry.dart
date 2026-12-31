import 'battleships_engine.dart';
import 'engine_contract.dart';
import 'futoshiki_engine.dart';
import 'kakuro_engine.dart';
import 'laser_lab_engine.dart';
import 'memory_match_engine.dart';
import 'nonogram_engine.dart';
import 'rush_hour_engine.dart';
import 'shikaku_engine.dart';
import 'skyscrapers_engine.dart';
import 'sokoban_engine.dart';
import 'sudoku_engine.dart';
import 'tangram_engine.dart';

class GameRegistry {
  GameRegistry(Iterable<GameEngine> engines) {
    for (final engine in engines) { register(engine); }
  }

  factory GameRegistry.core() => GameRegistry(<GameEngine>[
    SudokuEngine(), NonogramEngine(), KakuroEngine(), FutoshikiEngine(),
    ShikakuEngine(), BattleshipsEngine(), SkyscrapersEngine(), SokobanEngine(),
    RushHourEngine(), LaserLabEngine(), TangramEngine(), MemoryMatchEngine(),
  ]);

  final Map<String, GameEngine> _engines = <String, GameEngine>{};

  void register(GameEngine engine) {
    final id = engine.gameId.trim();
    if (id.isEmpty) throw ArgumentError.value(engine.gameId, 'gameId');
    if (_engines.containsKey(id)) throw StateError('Duplicate engine: $id');
    _engines[id] = engine;
  }

  GameEngine engineFor(String id) =>
      _engines[id] ?? (throw StateError('No engine registered for $id'));

  List<String> get gameIds => List<String>.unmodifiable(_engines.keys);

  Future<void> initializeAll() async {
    for (final engine in _engines.values) { await engine.initialize(); }
  }
}
