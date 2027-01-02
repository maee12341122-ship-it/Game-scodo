import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:maydan_quiz/quiz/quiz_hint_actions.dart';
import 'package:maydan_quiz/quiz/quiz_models.dart';

void main() {
  const question = QuizQuestion(
    id: 'hint-test',
    categoryId: 'culture',
    prompt: 'اختر الإجابة الصحيحة.',
    options: ['خاطئ 1', 'صحيح', 'خاطئ 2', 'خاطئ 3'],
    correctIndex: 1,
    explanation: 'اختبار.',
    sourceLabel: 'Fixture',
  );

  test('eliminates only a wrong unselected option', () {
    final selected = QuizHintActions.eliminateOneWrongOption(
      question: question,
      selectedIndex: 0,
      random: Random(7),
    );

    expect(selected, isNotNull);
    expect(selected, isNot(1));
    expect(selected, isNot(0));
  });

  test('never returns a previously removed option', () {
    final first = QuizHintActions.eliminateOneWrongOption(
      question: question,
      random: Random(2),
    )!;

    final second = QuizHintActions.eliminateOneWrongOption(
      question: question,
      alreadyEliminated: {first},
      random: Random(2),
    );

    expect(second, isNotNull);
    expect(second, isNot(first));
    expect(second, isNot(1));
  });

  test('returns null when no wrong options remain', () {
    expect(
      QuizHintActions.eliminateOneWrongOption(
        question: question,
        alreadyEliminated: {0, 2, 3},
      ),
      isNull,
    );
  });

  test('rejects an invalid answer key instead of hiding an arbitrary option', () {
    const invalid = QuizQuestion(
      id: 'invalid',
      categoryId: 'culture',
      prompt: 'سؤال غير صالح',
      options: ['أ', 'ب'],
      correctIndex: 4,
      explanation: 'x',
      sourceLabel: 'Fixture',
    );
    expect(
      QuizHintActions.eliminateOneWrongOption(question: invalid),
      isNull,
    );
  });
}
