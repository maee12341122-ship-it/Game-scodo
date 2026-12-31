import '../domain/skyscrapers_engine.dart';

class GeneratedSkyscrapersStage {
  const GeneratedSkyscrapersStage({
    required this.stageNumber,
    required this.stageId,
    required this.difficulty,
    required this.seed,
    required this.puzzle,
    required this.solution,
    required this.givenCount,
    required this.edgeClueCount,
  });

  final int stageNumber;
  final String stageId;
  final String difficulty;
  final int seed;
  final SkyscrapersPuzzle puzzle;
  final List<List<int>> solution;
  final int givenCount;
  final int edgeClueCount;

  Map<String, Object?> toPublicPayload() => <String, Object?>{
        'size': puzzle.size,
        'givens': puzzle.givens,
        'top': puzzle.top,
        'bottom': puzzle.bottom,
        'left': puzzle.left,
        'right': puzzle.right,
      };

  List<List<int>> toPrivateAnswer() => solution;
}

/// Creates deterministic 4×4 Latin-square skyscraper puzzles. Edge clues are
/// calculated from the transformed solution, then each puzzle is accepted
/// only when the engine proves there is exactly one solution.
class SkyscrapersStageGenerator {
  static const int packSize = 500;
  static const int contentVersion = 2;
  static const int _mask32 = 0xFFFFFFFF;
  static const int _seedBase = 0x5C7A1E25;
  static const int _stageMultiplier = 0x9E3779B9;
  static const int _retryMultiplier = 0x85EBCA6B;

  static const List<List<int>> _baseSolution = <List<int>>[
    <int>[1, 2, 3, 4],
    <int>[3, 4, 1, 2],
    <int>[2, 3, 4, 1],
    <int>[4, 1, 2, 3],
  ];

  const SkyscrapersStageGenerator();

  List<GeneratedSkyscrapersStage> generatePack({int count = packSize}) {
    if (count < 1 || count > packSize) {
      throw RangeError.range(count, 1, packSize, 'count');
    }
    final engine = SkyscrapersEngine();
    final seen = <String>{};
    final stages = <GeneratedSkyscrapersStage>[];
    for (var number = 1; number <= count; number++) {
      stages.add(_generateUnique(number, seen, engine));
    }
    return List<GeneratedSkyscrapersStage>.unmodifiable(stages);
  }

  GeneratedSkyscrapersStage _generateUnique(
    int number,
    Set<String> seen,
    SkyscrapersEngine engine,
  ) {
    final (givenCount, edgeClueCount, difficulty) = _tier(number);
    for (var attempt = 0; attempt < 10000; attempt++) {
      final seed = _seedFor(number, attempt);
      final random = _SkyscrapersXorShift32(seed);
      final solution = _transform(_baseSolution, random);
      final fullClues = _visibilityClues(solution);
      final selectedEdges = random.shuffle(
        List<int>.generate(16, (index) => index),
      ).take(edgeClueCount).toSet();
      final selectedGivens = random.shuffle(
        List<int>.generate(16, (index) => index),
      ).take(givenCount).toSet();

      final givens = List<List<int>>.generate(
        4,
        (row) => List<int>.generate(
          4,
          (column) => selectedGivens.contains(row * 4 + column)
              ? solution[row][column]
              : 0,
        ),
      );
      final top = List<int>.filled(4, 0);
      final bottom = List<int>.filled(4, 0);
      final left = List<int>.filled(4, 0);
      final right = List<int>.filled(4, 0);
      for (final edge in selectedEdges) {
        final clue = fullClues[edge];
        switch (clue.side) {
          case _SkyscrapersSide.top:
            top[clue.index] = clue.value;
            break;
          case _SkyscrapersSide.bottom:
            bottom[clue.index] = clue.value;
            break;
          case _SkyscrapersSide.left:
            left[clue.index] = clue.value;
            break;
          case _SkyscrapersSide.right:
            right[clue.index] = clue.value;
            break;
        }
      }

      final puzzle = SkyscrapersPuzzle(
        size: 4,
        givens: givens,
        top: top,
        bottom: bottom,
        left: left,
        right: right,
      );
      if (engine.countSolutions(puzzle) != 1) continue;

      final fingerprint = <String>[
        givens.map((row) => row.join()).join('|'),
        top.join(','),
        bottom.join(','),
        left.join(','),
        right.join(','),
      ].join(';');
      if (!seen.add(fingerprint)) continue;

      return GeneratedSkyscrapersStage(
        stageNumber: number,
        stageId:
            'skyscrapers.standard.generated.${number.toString().padLeft(3, '0')}',
        difficulty: difficulty,
        seed: seed,
        puzzle: puzzle,
        solution: solution,
        givenCount: givenCount,
        edgeClueCount: edgeClueCount,
      );
    }
    throw StateError('Unable to generate a unique Skyscrapers stage $number.');
  }

  (int, int, String) _tier(int number) {
    if (number <= 100) return (8, 12, 'beginner');
    if (number <= 200) return (7, 10, 'easy');
    if (number <= 300) return (6, 8, 'medium');
    if (number <= 400) return (5, 6, 'advanced');
    return (4, 4, 'expert');
  }

  int _seedFor(int number, int attempt) {
    final stagePart = (number * _stageMultiplier) & _mask32;
    final retryPart = (attempt * _retryMultiplier) & _mask32;
    final seed = (_seedBase ^ stagePart ^ retryPart) & _mask32;
    return seed == 0 ? 0x9E3779B9 : seed;
  }

  List<List<int>> _transform(
    List<List<int>> source,
    _SkyscrapersXorShift32 random,
  ) {
    final transpose = random.nextInt(2) == 1;
    final rowOrder = <int>[];
    for (final band in random.shuffle(<int>[0, 1])) {
      for (final within in random.shuffle(<int>[0, 1])) {
        rowOrder.add(band * 2 + within);
      }
    }
    final columnOrder = <int>[];
    for (final stack in random.shuffle(<int>[0, 1])) {
      for (final within in random.shuffle(<int>[0, 1])) {
        columnOrder.add(stack * 2 + within);
      }
    }
    final symbols = random.shuffle(<int>[1, 2, 3, 4]);
    return List<List<int>>.generate(4, (row) {
      return List<int>.generate(4, (column) {
        final sourceRow = transpose
            ? columnOrder[column]
            : rowOrder[row];
        final sourceColumn = transpose
            ? rowOrder[row]
            : columnOrder[column];
        final value = source[sourceRow][sourceColumn];
        return symbols[value - 1];
      });
    });
  }

  List<_SkyscrapersEdgeClue> _visibilityClues(
    List<List<int>> solution,
  ) {
    int visible(Iterable<int> values) {
      var tallest = 0;
      var count = 0;
      for (final value in values) {
        if (value > tallest) {
          tallest = value;
          count++;
        }
      }
      return count;
    }

    final clues = <_SkyscrapersEdgeClue>[];
    for (var index = 0; index < 4; index++) {
      final column = <int>[
        for (var row = 0; row < 4; row++) solution[row][index],
      ];
      final row = solution[index];
      clues.addAll(<_SkyscrapersEdgeClue>[
        _SkyscrapersEdgeClue(
          _SkyscrapersSide.top,
          index,
          visible(column),
        ),
        _SkyscrapersEdgeClue(
          _SkyscrapersSide.bottom,
          index,
          visible(column.reversed),
        ),
        _SkyscrapersEdgeClue(
          _SkyscrapersSide.left,
          index,
          visible(row),
        ),
        _SkyscrapersEdgeClue(
          _SkyscrapersSide.right,
          index,
          visible(row.reversed),
        ),
      ]);
    }
    return clues;
  }
}

enum _SkyscrapersSide { top, bottom, left, right }

class _SkyscrapersEdgeClue {
  const _SkyscrapersEdgeClue(this.side, this.index, this.value);
  final _SkyscrapersSide side;
  final int index;
  final int value;
}

class _SkyscrapersXorShift32 {
  _SkyscrapersXorShift32(int seed) : _state = seed & 0xFFFFFFFF;

  static const int _mask = 0xFFFFFFFF;
  int _state;

  int _next() {
    var value = _state;
    value ^= (value << 13) & _mask;
    value &= _mask;
    value ^= value >> 17;
    value ^= (value << 5) & _mask;
    _state = value & _mask;
    if (_state == 0) _state = 0x9E3779B9;
    return _state;
  }

  int nextInt(int max) {
    if (max < 1) throw ArgumentError.value(max, 'max');
    return _next() % max;
  }

  List<T> shuffle<T>(List<T> values) {
    final result = List<T>.from(values);
    for (var index = result.length - 1; index > 0; index--) {
      final swapIndex = nextInt(index + 1);
      final value = result[index];
      result[index] = result[swapIndex];
      result[swapIndex] = value;
    }
    return result;
  }
}
