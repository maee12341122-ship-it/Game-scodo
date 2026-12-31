import '../domain/rush_hour_engine.dart';

class GeneratedRushHourStage {
  const GeneratedRushHourStage({required this.stageNumber, required this.stageId, required this.difficulty, required this.seed, required this.puzzle});
  final int stageNumber;
  final String stageId;
  final String difficulty;
  final int seed;
  final RushHourPuzzle puzzle;

  Map<String, Object?> toPublicPayload() => <String, Object?>{
    'size': puzzle.size,
    'exitRow': puzzle.exitRow,
    'targetVehicleId': puzzle.targetVehicleId,
    'vehicles': puzzle.vehicles.map((vehicle) => <String, Object>{
      'id': vehicle.id,
      'length': vehicle.length,
      'axis': vehicle.axis == VehicleAxis.horizontal ? 'horizontal' : 'vertical',
      'row': vehicle.row,
      'column': vehicle.column,
    }).toList(),
  };

  Map<String, Object?> toPrivateAnswer() => <String, Object?>{
    'finalVehicles': <String, List<int>>{
      'red': <int>[puzzle.exitRow, puzzle.size - 2],
    },
  };
}

class RushHourStageGenerator {
  static const int packSize = 500;
  static const int contentVersion = 2;
  const RushHourStageGenerator();

  List<GeneratedRushHourStage> generatePack({int count = packSize}) {
    if (count < 1 || count > packSize) throw RangeError.range(count, 1, packSize, 'count');
    final pools = <int, List<GeneratedRushHourStage>>{9: [], 10: [], 11: [], 12: []};
    for (var size = 9; size <= 12; size++) {
      for (var exitRow = 1; exitRow <= size - 3; exitRow++) {
        for (var redColumn = 0; redColumn <= size - 4; redColumn++) {
          for (var blockerColumn = redColumn + 2; blockerColumn <= size - 2; blockerColumn++) {
            final puzzle = RushHourPuzzle(
              size: size,
              exitRow: exitRow,
              targetVehicleId: 'red',
              vehicles: <RushHourVehicle>[
                RushHourVehicle(id: 'red', length: 2, axis: VehicleAxis.horizontal, row: exitRow, column: redColumn),
                RushHourVehicle(id: 'blue', length: 2, axis: VehicleAxis.vertical, row: exitRow - 1, column: blockerColumn),
              ],
            );
            final candidate = GeneratedRushHourStage(
              stageNumber: pools[size]!.length + 1,
              stageId: 'rush_hour.$size.$exitRow.$redColumn.$blockerColumn',
              difficulty: _difficulty(size),
              seed: _seed(size, exitRow, redColumn, blockerColumn),
              puzzle: puzzle,
            );
            if (countSolutions(candidate) == 1) pools[size]!.add(candidate);
          }
        }
      }
    }

    final selected = <GeneratedRushHourStage>[];
    for (final size in <int>[9, 10, 11, 12, 12]) {
      final pool = pools[size]!;
      final start = selected.length == 400 ? 100 : 0;
      if (pool.length - start < 100) throw StateError('Not enough verified Rush Hour levels for size $size.');
      selected.addAll(pool.skip(start).take(100));
    }
    return List<GeneratedRushHourStage>.unmodifiable(List.generate(count, (index) {
      final item = selected[index];
      final number = index + 1;
      return GeneratedRushHourStage(
        stageNumber: number,
        stageId: 'rush_hour.traffic.generated.${number.toString().padLeft(3, '0')}',
        difficulty: <String>['beginner', 'easy', 'medium', 'advanced', 'expert'][(number - 1) ~/ 100],
        seed: item.seed,
        puzzle: item.puzzle,
      );
    }));
  }

  int countSolutions(GeneratedRushHourStage generated) {
    final engine = RushHourEngine();
    final session = engine.createSession(generated.puzzle);
    final blocker = session.vehicles['blue']!;
    final movedBlocker = blocker.moved(2);
    if (!generated.puzzle.inside(movedBlocker)) return 0;
    if (session.vehicles.entries.any((entry) => entry.key != 'blue' && RushHourPuzzle.overlap(movedBlocker, entry.value))) return 0;
    session.vehicles['blue'] = movedBlocker;
    final red = session.vehicles['red']!;
    final movedRed = red.moved(generated.puzzle.size - 2 - red.column);
    if (!generated.puzzle.inside(movedRed)) return 0;
    if (session.vehicles.entries.any((entry) => entry.key != 'red' && RushHourPuzzle.overlap(movedRed, entry.value))) return 0;
    session.vehicles['red'] = movedRed;
    if (!session.isComplete) return 0;
    return engine.minimumMovesToExit(generated.puzzle) == 2 ? 1 : 0;
  }

  String _difficulty(int size) => switch (size) {
    9 => 'beginner', 10 => 'easy', 11 => 'medium', _ => 'advanced',
  };

  int _seed(int size, int row, int redColumn, int blockerColumn) =>
      ((size & 0xF) << 24) | ((row & 0xF) << 16) | ((redColumn & 0xF) << 8) | (blockerColumn & 0xFF);
}
