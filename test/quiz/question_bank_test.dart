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
      expect(QuizQuestionBank.questions, hasLength(188));
      for (final question in QuizQuestionBank.questions) {
        expect(question.options, hasLength(4), reason: question.id);
        expect(question.hasValidAnswer, isTrue, reason: question.id);
        expect(question.prompt.trim().length, greaterThan(8), reason: question.id);
        expect(question.explanation.trim(), isNotEmpty, reason: question.id);
        expect(question.sourceLabel.trim(), isNotEmpty, reason: question.id);
        expect(question.difficulty, inInclusiveRange(1, 5), reason: question.id);
        if (question.sourceUrl != null) {
          expect(Uri.tryParse(question.sourceUrl!)?.scheme, 'https', reason: question.id);
          expect(Uri.tryParse(question.sourceUrl!)?.host, isNotEmpty, reason: question.id);
        }
      }
    });

    test('question identifiers are unique', () {
      final ids = QuizQuestionBank.questions.map((item) => item.id).toSet();
      expect(ids.length, QuizQuestionBank.questions.length);
    });

    test('each category has a playable question pack without changing the Islamic pilot size', () {
      for (final category in QuizQuestionBank.categories) {
        final expected = category.id == 'islamic' ? 20 : 24;
        expect(QuizQuestionBank.byCategory(category.id), hasLength(expected));
        expect(QuizQuestionBank.forTraining(category.id), hasLength(expected));
      }
    });

    test('training presets filter the bank by increasing difficulty', () {
      final all = QuizQuestionBank.forTraining('culture');
      final beginner = QuizQuestionBank.forTraining('culture', difficultyMode: 1);
      final advanced = QuizQuestionBank.forTraining('culture', difficultyMode: 2);
      final expert = QuizQuestionBank.forTraining('culture', difficultyMode: 3);
      expect(all, hasLength(24));
      expect(beginner, isNotEmpty);
      expect(advanced, isNotEmpty);
      expect(expert, isNotEmpty);
      expect(beginner.every((q) => q.difficulty <= 2), isTrue);
      expect(advanced.every((q) => q.difficulty >= 3 && q.difficulty <= 4), isTrue);
      expect(expert.every((q) => q.difficulty >= 4), isTrue);
      expect(beginner.length, lessThan(all.length));
      expect(advanced.length, lessThan(all.length));
      expect(expert.length, lessThan(all.length));
    });

    test('the new fact-based practice batch has directly traceable URLs', () {
      final sourced = QuizQuestionBank.questions.where((q) => q.sourceUrl != null).toList();
      expect(sourced, hasLength(28));
      expect(sourced.map((q) => q.id).toSet(), hasLength(28));
      expect(sourced.every((q) => q.sourceLabel.trim().isNotEmpty), isTrue);
      expect(sourced.every((q) => q.explanation.trim().length >= 20), isTrue);
      expect(sourced.every((q) => Uri.tryParse(q.sourceUrl!)?.isAbsolute == true), isTrue);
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
