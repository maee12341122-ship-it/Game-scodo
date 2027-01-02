import 'package:flutter_test/flutter_test.dart';
import 'package:maydan_quiz/quiz/local_hint_action.dart';

void main() {
  group('LocalHintAction', () {
    test('eliminates one wrong option and never the correct answer', () {
      final result = LocalHintAction.eliminateOneWrongOption(
        optionCount: 4,
        correctIndex: 2,
      );
      expect(result, hasLength(1));
      expect(result.contains(2), isFalse);
    });

    test('does not repeat an eliminated option', () {
      final first = LocalHintAction.eliminateOneWrongOption(
        optionCount: 4,
        correctIndex: 2,
      );
      final second = LocalHintAction.eliminateOneWrongOption(
        optionCount: 4,
        correctIndex: 2,
        alreadyEliminated: first,
      );
      expect(second, hasLength(2));
      expect(second.contains(2), isFalse);
    });

    test('keeps the original set when the question is malformed or exhausted', () {
      const old = <int>{0, 1, 3};
      expect(
        LocalHintAction.eliminateOneWrongOption(
          optionCount: 4,
          correctIndex: 2,
          alreadyEliminated: old,
        ),
        same(old),
      );
      expect(
        LocalHintAction.eliminateOneWrongOption(
          optionCount: 1,
          correctIndex: 0,
        ),
        isEmpty,
      );
      expect(
        LocalHintAction.eliminateOneWrongOption(
          optionCount: 4,
          correctIndex: 9,
        ),
        isEmpty,
      );
    });
  });
}
