/// Safe one-step local practice hint: remove one incorrect option without
/// selecting or exposing the correct answer.
abstract final class LocalHintAction {
  static Set<int> eliminateOneWrongOption({
    required int optionCount,
    required int correctIndex,
    Set<int> alreadyEliminated = const <int>{},
  }) {
    if (optionCount < 2 ||
        correctIndex < 0 ||
        correctIndex >= optionCount) {
      return alreadyEliminated;
    }
    final next = List<int>.generate(optionCount, (index) => index).firstWhere(
      (index) => index != correctIndex && !alreadyEliminated.contains(index),
      orElse: () => -1,
    );
    if (next < 0) return alreadyEliminated;
    return <int>{...alreadyEliminated, next};
  }
}
