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
      expect(QuizQuestionBank.questions, hasLength(160));
      for (final question in QuizQuestionBank.questions) {
        expect(question.options, hasLength(4), reason: question.id);
        expect(question.hasValidAnswer, isTrue, reason: question.id);
        expect(question.prompt.trim().length, greaterThan(8), reason: question.id);
        expect(question.explanation.trim(), isNotEmpty, reason: question.id);
        expect(question.sourceLabel.trim(), isNotEmpty, reason: question.id);
        expect(question.difficulty, inInclusiveRange(1, 5), reason: question.id);
      }
    });

    test('question identifiers are unique', () {
      final ids = QuizQuestionBank.questions.map((item) => item.id).toSet();
      expect(ids.length, QuizQuestionBank.questions.length);
    });

    test('each initial category has a playable question pack', () {
      for (final category in QuizQuestionBank.categories) {
        expect(QuizQuestionBank.byCategory(category.id), hasLength(20));
        expect(QuizQuestionBank.forTraining(category.id), hasLength(20));
      }
    });

    test('training presets provide a progressively harder question pool', () {
      expect(QuizQuestionBank.forTraining('culture', difficultyMode: 1).length, 10);
      expect(QuizQuestionBank.forTraining('culture', difficultyMode: 2).length, 7);
      expect(QuizQuestionBank.forTraining('culture', difficultyMode: 3).length, 6);
    });

    test('party board maps point values to the matching difficulty tier', () {
      for (var points = 100; points <= 500; points += 100) {
        final question = QuizQuestionBank.partyQuestion('sports', points);
        expect(question, isNotNull);
        expect(question!.difficulty, points ~/ 100);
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
