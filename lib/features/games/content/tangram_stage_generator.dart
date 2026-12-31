import '../domain/tangram_engine.dart';

class GeneratedTangramStage {
  const GeneratedTangramStage({
    required this.stageNumber,
    required this.stageId,
    required this.difficulty,
    required this.seed,
    required this.puzzle,
    required this.solution,
  });

  final int stageNumber;
  final String stageId;
  final String difficulty;
  final int seed;
  final TangramPuzzle puzzle;
  final Map<String, TangramPlacement> solution;

  Map<String, Object?> toPublicPayload() => <String, Object?>{
        'width': TangramStageGenerator.boardSize,
        'height': TangramStageGenerator.boardSize,
        'target': puzzle.target
            .map((point) => <int>[point.x, point.y])
            .toList(),
        'pieces': puzzle.pieces
            .map((piece) => <String, Object>{
                  'id': piece.id,
                  'vertices': piece.vertices
                      .map((point) => <int>[point.x, point.y])
                      .toList(),
                })
            .toList(),
      };

  Map<String, Object?> toPrivateAnswer() => <String, Object?>{
        'placements': <String, List<Object>>{
          for (final entry in solution.entries)
            entry.key: <Object>[
              entry.value.x,
              entry.value.y,
              entry.value.turns,
              entry.value.flipped,
            ],
        },
      };
}

/// Generates classic seven-piece tangram puzzles. The base seven tans form a
/// proven exact square; levels vary scale, board offset and global orientation.
class TangramStageGenerator {
  static const int packSize = 500;
  static const int contentVersion = 2;
  static const int boardSize = 16;
  static const List<String> pieceIds = <String>[
    'large_a',
    'large_b',
    'medium',
    'small_a',
    'small_b',
    'square',
    'parallelogram',
  ];

  const TangramStageGenerator();

  List<GeneratedTangramStage> generatePack({int count = packSize}) {
    if (count < 1 || count > packSize) {
      throw RangeError.range(count, 1, packSize, 'count');
    }
    return List<GeneratedTangramStage>.unmodifiable(
      List<GeneratedTangramStage>.generate(count, (index) => _generate(index + 1)),
    );
  }

  GeneratedTangramStage _generate(int number) {
    final scale = ((number - 1) % 3) + 1;
    final stageIndex = (number - 1) ~/ 3;
    final side = 4 * scale;
    final offsetRange = boardSize - side + 1;
    final offsetCount = offsetRange * offsetRange;
    final transformIndex = stageIndex ~/ offsetCount;
    final offsetIndex = stageIndex % offsetCount;
    final offsetX = offsetIndex % offsetRange;
    final offsetY = offsetIndex ~/ offsetRange;
    final turns = transformIndex % 4;
    final flipped = transformIndex >= 4;

    final rawTarget = <TangramPoint>[
      TangramPoint(0, 0),
      TangramPoint(side, 0),
      TangramPoint(side, side),
      TangramPoint(0, side),
    ];
    final transformedTarget = rawTarget
        .map((point) => _transform(
              point,
              scale: 1,
              turns: turns,
              flipped: flipped,
            ))
        .toList();
    final minX = transformedTarget.map((point) => point.x).reduce(_min);
    final minY = transformedTarget.map((point) => point.y).reduce(_min);
    final shiftX = offsetX - minX;
    final shiftY = offsetY - minY;
    final target = transformedTarget
        .map((point) => TangramPoint(point.x + shiftX, point.y + shiftY))
        .toList();

    final definitions = _baseDefinitions(scale);
    final origins = _baseOrigins(scale);
    final solution = <String, TangramPlacement>{};
    for (final id in pieceIds) {
      final movedOrigin = _transform(
        origins[id]!,
        scale: 1,
        turns: turns,
        flipped: flipped,
      );
      solution[id] = TangramPlacement(
        x: movedOrigin.x + shiftX,
        y: movedOrigin.y + shiftY,
        turns: turns,
        flipped: flipped,
      );
    }

    final stage = GeneratedTangramStage(
      stageNumber: number,
      stageId:
          'tangram.classic.generated.${number.toString().padLeft(3, '0')}',
      difficulty: _difficulty(scale),
      seed: _seed(number, scale, offsetX, offsetY, turns, flipped),
      puzzle: TangramPuzzle(target: target, pieces: definitions),
      solution: Map<String, TangramPlacement>.unmodifiable(solution),
    );
    if (!validateCanonicalPlacement(stage)) {
      throw StateError('Invalid seven-piece Tangram level: ${stage.stageId}');
    }
    return stage;
  }

  bool validateCanonicalPlacement(GeneratedTangramStage stage) {
    final engine = TangramEngine();
    final session = engine.createSession(stage.puzzle);
    for (final entry in stage.solution.entries) {
      final result = engine.applyMove(
        session,
        TangramMove(
          pieceId: entry.key,
          x: entry.value.x,
          y: entry.value.y,
          turns: entry.value.turns,
          flipped: entry.value.flipped,
        ),
      );
      if (!result.accepted) return false;
    }
    return engine.validate(session).isComplete;
  }

  List<TangramPieceDefinition> _baseDefinitions(int scale) =>
      <TangramPieceDefinition>[
        TangramPieceDefinition(
          id: 'large_a',
          vertices: _points(<List<int>>[
            <int>[0, 0], <int>[0, 4], <int>[2, 2],
          ], scale),
        ),
        TangramPieceDefinition(
          id: 'large_b',
          vertices: _points(<List<int>>[
            <int>[0, 2], <int>[4, 2], <int>[2, 0],
          ], scale),
        ),
        TangramPieceDefinition(
          id: 'medium',
          vertices: _points(<List<int>>[
            <int>[0, 0], <int>[2, 0], <int>[2, 2],
          ], scale),
        ),
        TangramPieceDefinition(
          id: 'small_a',
          vertices: _points(<List<int>>[
            <int>[0, 0], <int>[2, 0], <int>[1, 1],
          ], scale),
        ),
        TangramPieceDefinition(
          id: 'small_b',
          vertices: _points(<List<int>>[
            <int>[1, 0], <int>[1, 2], <int>[0, 1],
          ], scale),
        ),
        TangramPieceDefinition(
          id: 'square',
          vertices: _points(<List<int>>[
            <int>[0, 1], <int>[1, 0], <int>[2, 1], <int>[1, 2],
          ], scale),
        ),
        TangramPieceDefinition(
          id: 'parallelogram',
          vertices: _points(<List<int>>[
            <int>[0, 0], <int>[2, 0], <int>[3, 1], <int>[1, 1],
          ], scale),
        ),
      ];

  List<TangramPoint> _points(List<List<int>> values, int scale) =>
      values
          .map((point) =>
              TangramPoint(point[0] * scale, point[1] * scale))
          .toList();

  Map<String, TangramPoint> _baseOrigins(int scale) => <String, TangramPoint>{
        'large_a': TangramPoint(0, 0),
        'large_b': TangramPoint(0, 2 * scale),
        'medium': TangramPoint(2 * scale, 0),
        'small_a': TangramPoint(scale, scale),
        'small_b': TangramPoint(3 * scale, 2 * scale),
        'square': TangramPoint(2 * scale, scale),
        'parallelogram': TangramPoint(0, 0),
      };

  TangramPoint _transform(
    TangramPoint point, {
    required int scale,
    required int turns,
    required bool flipped,
  }) {
    var x = point.x * scale;
    var y = point.y * scale;
    if (flipped) x = -x;
    for (var index = 0; index < turns; index++) {
      final oldX = x;
      x = -y;
      y = oldX;
    }
    return TangramPoint(x, y);
  }

  int _min(int a, int b) => a < b ? a : b;

  String _difficulty(int scale) => switch (scale) {
        1 => 'beginner',
        2 => 'medium',
        _ => 'expert',
      };

  int _seed(
    int number,
    int scale,
    int offsetX,
    int offsetY,
    int turns,
    bool flipped,
  ) =>
      number * 65536 +
      scale * 4096 +
      offsetX * 256 +
      offsetY * 16 +
      turns * 2 +
      (flipped ? 1 : 0);
}
