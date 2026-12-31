import 'dart:convert';

import '../domain/kakuro_engine.dart';

class GeneratedKakuroStage {
  const GeneratedKakuroStage({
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
  final KakuroPuzzle puzzle;
  final List<List<int>> solution;

  Map<String, Object?> toPublicPayload() => <String, Object?>{
        'width': 2,
        'height': 2,
        'runs': puzzle.runs
            .map((run) => <String, Object>{
                  'direction': run.direction == KakuroRunDirection.across
                      ? 'across'
                      : 'down',
                  'target': run.target,
                  'cells': run.cells
                      .map((cell) => <int>[cell.row, cell.column])
                      .toList(),
                })
            .toList(),
      };

  List<List<int>> toPrivateAnswer() =>
      solution.map((row) => List<int>.from(row)).toList();
}

/// Enumerates every valid 2x2 Kakuro assignment and keeps clue sets that
/// admit exactly one assignment. The finite search yields 580 distinct
/// uniquely-solvable clue sets; the published pack uses the first 500 in
/// deterministic clue order.
class KakuroStageGenerator {
  static const int packSize = 500;
  static const int contentVersion = 2;
  static const int _seedBase = 0x4B414B52;
  static const int _seedMultiplier = 0x9E3779B9;
  static const int _mask32 = 0xFFFFFFFF;

  const KakuroStageGenerator();

  List<GeneratedKakuroStage> generatePack({int count = packSize}) {
    if (count < 1 || count > packSize) {
      throw RangeError.range(count, 1, packSize, 'count');
    }

    final grouped = <String, List<_KakuroAssignment>>{};
    for (var a = 1; a <= 9; a++) {
      for (var b = 1; b <= 9; b++) {
        if (a == b) continue;
        for (var c = 1; c <= 9; c++) {
          if (c == a) continue;
          for (var d = 1; d <= 9; d++) {
            if (d == b || d == c) continue;
            final assignment = _KakuroAssignment(
              a: a,
              b: b,
              c: c,
              d: d,
            );
            grouped.putIfAbsent(assignment.clueKey, () => <_KakuroAssignment>[])
                .add(assignment);
          }
        }
      }
    }

    final unique = grouped.entries
        .where((entry) => entry.value.length == 1)
        .toList()
      ..sort((a, b) => a.key.compareTo(b.key));

    if (unique.length < count) {
      throw StateError(
        'Only ${unique.length} unique Kakuro clue sets were found.',
      );
    }

    return List<GeneratedKakuroStage>.unmodifiable(
      List<GeneratedKakuroStage>.generate(count, (index) {
        final assignment = unique[index].value.single;
        final number = index + 1;
        return GeneratedKakuroStage(
          stageNumber: number,
          stageId:
              'kakuro.basic.generated.${number.toString().padLeft(3, '0')}',
          difficulty: _difficulty(number),
          seed: (_seedBase ^ (number * _seedMultiplier)) & _mask32,
          puzzle: _puzzle(assignment),
          solution: assignment.board,
        );
      }),
    );
  }

  int countSolutions(GeneratedKakuroStage stage) {
    final target = stage.puzzle.runs.map((run) => run.target).toList();
    var count = 0;
    for (var a = 1; a <= 9; a++) {
      for (var b = 1; b <= 9; b++) {
        if (a == b || a + b != target[0]) continue;
        for (var c = 1; c <= 9; c++) {
          if (c == a || c + a != target[2]) continue;
          for (var d = 1; d <= 9; d++) {
            if (d == b || d == c) continue;
            if (c + d == target[1] && b + d == target[3]) {
              count++;
            }
          }
        }
      }
    }
    return count;
  }

  KakuroPuzzle _puzzle(_KakuroAssignment assignment) => KakuroPuzzle(
        width: 2,
        height: 2,
        runs: <KakuroRun>[
          KakuroRun(
            direction: KakuroRunDirection.across,
            target: assignment.a + assignment.b,
            cells: const <KakuroCell>[
              KakuroCell(0, 0),
              KakuroCell(0, 1),
            ],
          ),
          KakuroRun(
            direction: KakuroRunDirection.across,
            target: assignment.c + assignment.d,
            cells: const <KakuroCell>[
              KakuroCell(1, 0),
              KakuroCell(1, 1),
            ],
          ),
          KakuroRun(
            direction: KakuroRunDirection.down,
            target: assignment.a + assignment.c,
            cells: const <KakuroCell>[
              KakuroCell(0, 0),
              KakuroCell(1, 0),
            ],
          ),
          KakuroRun(
            direction: KakuroRunDirection.down,
            target: assignment.b + assignment.d,
            cells: const <KakuroCell>[
              KakuroCell(0, 1),
              KakuroCell(1, 1),
            ],
          ),
        ],
      );

  String _difficulty(int number) {
    if (number <= 100) return 'beginner';
    if (number <= 200) return 'easy';
    if (number <= 300) return 'medium';
    if (number <= 400) return 'advanced';
    return 'expert';
  }
}

class _KakuroAssignment {
  const _KakuroAssignment({
    required this.a,
    required this.b,
    required this.c,
    required this.d,
  });

  final int a;
  final int b;
  final int c;
  final int d;

  String get clueKey => <int>[
        a + b,
        c + d,
        a + c,
        b + d,
      ].join(',');

  List<List<int>> get board => <List<int>>[
        <int>[a, b],
        <int>[c, d],
      ];
}
