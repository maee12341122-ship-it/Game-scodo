import 'dart:math';

import 'quiz_models.dart';

/// Deterministic rule boundary for visual-only hints in local practice.
/// The returned option is guaranteed to be wrong and is never persisted as
/// an answer key. Competitive/server-backed rounds must not call this helper.
abstract final class QuizHintActions {
  static int? eliminateOneWrongOption({
    required QuizQuestion question,
    Set<int> alreadyEliminated = const <int>{},
    int? selectedIndex,
    Random? random,
  }) {
    if (!question.hasValidAnswer || question.options.length < 2) return null;
    final candidates = <int>[
      for (var index = 0; index < question.options.length; index++)
        if (index != question.correctIndex &&
            index != selectedIndex &&
            !alreadyEliminated.contains(index))
          index,
    ];
    if (candidates.isEmpty) return null;
    final rng = random ?? Random.secure();
    return candidates[rng.nextInt(candidates.length)];
  }
}
