import 'package:flutter_test/flutter_test.dart';
import 'package:maydan_quiz/quiz/question_bank.dart';

void main() {
  group('QuizQuestionBank', () {
    test('contains eight distinct Arabic categories', () {
      expect(QuizQuestionBank.categories, hasLength(8));
      final ids = QuizQuestionBank.categories.map((item) => item.id).toSet();
      expect(ids, hasLength(8));
    });

    test('every prototype question has four options and a valid answer', () {
      expect(QuizQuestionBank.questions, isNotEmpty);
      for (final question in QuizQuestionBank.questions) {
        expect(question.options, hasLength(4), reason: question.id);
        expect(question.hasValidAnswer, isTrue, reason: question.id);
        expect(question.prompt.trim().length, greaterThan(8), reason: question.id);
        expect(question.explanation.trim(), isNotEmpty, reason: question.id);
        expect(question.sourceLabel.trim(), isNotEmpty, reason: question.id);
      }
    });

    test('question identifiers are unique', () {
      final ids = QuizQuestionBank.questions.map((item) => item.id).toSet();
      expect(ids.length, QuizQuestionBank.questions.length);
    });

    test('each initial category has a playable question pack', () {
      for (final category in QuizQuestionBank.categories) {
        expect(QuizQuestionBank.byCategory(category.id), isNotEmpty);
      }
    });

    test('daily challenge mixes questions from all categories', () {
      expect(QuizQuestionBank.categoryById('mixed').title, 'تحدي اليوم');
      expect(
        QuizQuestionBank.byCategory('mixed'),
        hasLength(QuizQuestionBank.questions.length),
      );
      expect(
        QuizQuestionBank.byCategory('mixed').map((item) => item.categoryId).toSet(),
        hasLength(QuizQuestionBank.categories.length),
      );
    });
  });
}
