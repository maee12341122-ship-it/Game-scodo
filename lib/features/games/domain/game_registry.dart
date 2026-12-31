import 'engine_contract.dart';
import 'futoshiki_engine.dart';
import 'kakuro_engine.dart';
import 'memory_match_engine.dart';
import 'nonogram_engine.dart';
import 'shikaku_engine.dart';
import 'skyscrapers_engine.dart';
import 'sokoban_engine.dart';
import 'sudoku_engine.dart';

class GameRegistry {
  GameRegistry(Iterable<GameEngine> engines) {
    for (final engine in engines) {
      register(engine);
    }
  }

  factory GameRegistry.core() => GameRegistry(<GameEngine>[
        SudokuEngine(),
        NonogramEngine(),
        KakuroEngine(),
        FutoshikiEngine(),
        ShikakuEngine(),
        SkyscrapersEngine(),
        SokobanEngine(),
        MemoryMatchEngine(),
      ]);

  final Map<String, GameEngine> _engines = <String, GameEngine>{};

  void register(GameEngine engine) {
    final id = engine.gameId.trim();
    if (id.isEmpty) throw ArgumentError.value(engine.gameId, 'gameId');
    if (_engines.containsKey(id)) {
      throw StateError('A game engine is already registered for $id.');
    }
    _engines[id] = engine;
  }

  GameEngine engineFor(String gameId) {
    final engine = _engines[gameId];
    if (engine == null) {
      throw StateError('No game engine registered for $gameId.');
    }
    return engine;
  }

  List<String> get gameIds => List<String>.unmodifiable(_engines.keys);

  Future<void> initializeAll() async {
    for (final engine in _engines.values) {
      await engine.initialize();
    }
  }
}
