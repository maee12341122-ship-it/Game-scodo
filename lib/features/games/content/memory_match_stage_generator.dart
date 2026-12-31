import 'dart:convert';

import '../domain/memory_match_engine.dart';

class GeneratedMemoryMatchStage {
  const GeneratedMemoryMatchStage({
    required this.stageNumber,
    required this.stageId,
    required this.difficulty,
    required this.seed,
    required this.stage,
  });

  final int stageNumber;
  final String stageId;
  final String difficulty;
  final int seed;
  final MemoryMatchStage stage;

  Map<String, Object?> toPublicPayload() => <String, Object?>{
        'cards': List<String>.from(stage.cards),
        'pairCount': stage.cards.length ~/ 2,
        'matchingRule': 'exact_identity',
      };

  Map<String, Object?> toPrivateAnswer() => <String, Object?>{
        'matchedIndices': List<int>.generate(stage.cards.length, (i) => i),
        'cardCount': stage.cards.length,
      };
}

/// Deterministically creates shuffled pair decks. A stage is kept only when
/// every identity appears exactly twice and its full deck permutation is new.
class MemoryMatchStageGenerator {
  static const int packSize = 500;
  static const int contentVersion = 2;
  static const int _mask32 = 0xFFFFFFFF;
  static const int _seedBase = 0x4D454D4F;
  static const int _stageMultiplier = 0x9E3779B9;
  static const int _retryMultiplier = 0x85EBCA6B;
  static const List<String> _identities = <String>[
    'orbit',
    'moon',
    'star',
    'comet',
    'nebula',
    'quasar',
    'galaxy',
    'pulsar',
  ];

  const MemoryMatchStageGenerator();

  List<GeneratedMemoryMatchStage> generatePack({int count = packSize}) {
    if (count < 1 || count > packSize) {
      throw RangeError.range(count, 1, packSize, 'count');
    }
    final seen = <String>{};
    final stages = <GeneratedMemoryMatchStage>[];
    for (var number = 1; number <= count; number++) {
      stages.add(_generateUnique(number, seen));
    }
    return List<GeneratedMemoryMatchStage>.unmodifiable(stages);
  }

  GeneratedMemoryMatchStage _generateUnique(int number, Set<String> seen) {
    final (pairs, difficulty) = _tier(number);
    for (var attempt = 0; attempt < 10000; attempt++) {
      final seed = _seedFor(number, attempt);
      final random = _MemoryXorShift32(seed);
      final identities = random.shuffle(
        _identities.take(pairs).toList(),
      );
      final cards = <String>[
        for (final identity in identities) ...<String>[identity, identity],
      ];
      final shuffled = random.shuffle(cards);
      final fingerprint = jsonEncode(shuffled);
      if (!seen.add(fingerprint)) continue;

      final stage = MemoryMatchStage(
        cards: shuffled,
        pairCount: pairs,
      );
      if (!_isValidDeck(stage.cards)) continue;

      return GeneratedMemoryMatchStage(
        stageNumber: number,
        stageId:
            'memory_match.standard.generated.${number.toString().padLeft(3, '0')}',
        difficulty: difficulty,
        seed: seed,
        stage: stage,
      );
    }
    throw StateError(
      'Unable to generate a unique Memory Match deck for stage $number.',
    );
  }

  bool _isValidDeck(List<String> cards) {
    if (cards.isEmpty || cards.length.isOdd) return false;
    final counts = <String, int>{};
    for (final card in cards) {
      counts.update(card, (value) => value + 1, ifAbsent: () => 1);
    }
    return counts.values.every((count) => count == 2);
  }

  (int, String) _tier(int number) {
    if (number <= 100) return (4, 'beginner');
    if (number <= 200) return (5, 'easy');
    if (number <= 300) return (6, 'medium');
    if (number <= 400) return (7, 'advanced');
    return (8, 'expert');
  }

  int _seedFor(int number, int attempt) {
    final stagePart = (number * _stageMultiplier) & _mask32;
    final retryPart = (attempt * _retryMultiplier) & _mask32;
    final seed = (_seedBase ^ stagePart ^ retryPart) & _mask32;
    return seed == 0 ? 0x9E3779B9 : seed;
  }
}

class _MemoryXorShift32 {
  _MemoryXorShift32(int seed) : _state = seed & 0xFFFFFFFF;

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
      final current = result[index];
      result[index] = result[swapIndex];
      result[swapIndex] = current;
    }
    return result;
  }
}
