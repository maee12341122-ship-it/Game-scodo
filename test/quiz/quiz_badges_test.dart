import 'package:flutter_test/flutter_test.dart';
import 'package:maydan_quiz/quiz/quiz_badges.dart';

void main() {
  test('unlocks the first-round and perfect-round badges from local results', () {
    final unlocked = QuizBadgeCatalog.unlocked(
      totalQuizzes: 1,
      totalQuestions: 5,
      accuracy: 100,
      playedCategories: {'culture'},
    );

    expect(unlocked, containsAll({'first_round', 'perfect_round'}));
    expect(unlocked, isNot(contains('hundred_answers')));
  });

  test('progress badges use cumulative local totals and distinct fields', () {
    final unlocked = QuizBadgeCatalog.unlocked(
      totalQuizzes: 10,
      totalQuestions: 100,
      accuracy: 70,
      playedCategories: {'culture', 'sports', 'science', 'history', 'technology'},
    );

    expect(
      unlocked,
      containsAll({
        'first_round',
        'hundred_answers',
        'ten_rounds',
        'five_fields',
      }),
    );
    expect(unlocked, isNot(contains('perfect_round')));
  });
}
