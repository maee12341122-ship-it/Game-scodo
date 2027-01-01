import 'package:flutter_test/flutter_test.dart';
import 'package:maydan_quiz/quiz/quiz_models.dart';

void main() {
  group('QuizRunSummary XP accounting', () {
    const question = QuizQuestion(
      id: 'fixture-question',
      categoryId: 'culture',
      prompt: 'سؤال تجريبي؟',
      options: ['أ', 'ب', 'ج', 'د'],
      correctIndex: 0,
      explanation: 'شرح تجريبي',
      sourceLabel: 'اختبار',
    );

    test('local guest XP follows the local training formula', () {
      const summary = QuizRunSummary(
        categoryId: 'culture',
        answers: [
          QuizAnswerRecord(
            question: question,
            selectedIndex: 0,
            isCorrect: true,
            points: 100,
            elapsedSeconds: 4,
          ),
          QuizAnswerRecord(
            question: question,
            selectedIndex: 1,
            isCorrect: false,
            points: 0,
            elapsedSeconds: 8,
          ),
        ],
        score: 100,
        elapsedSeconds: 12,
      );

      expect(summary.serverVerified, isFalse);
      expect(summary.xpEarned, 12);
    });

    test('daily challenge summary keeps its daily identity', () {
      const summary = QuizRunSummary(
        categoryId: 'mixed',
        answers: [],
        score: 500,
        elapsedSeconds: 0,
        serverVerified: true,
        bonusXp: 50,
        isDailyChallenge: true,
      );

      expect(summary.isDailyChallenge, isTrue);
      expect(summary.xpEarned, 550);
    });

    test('daily server XP includes the server-issued reward bonus', () {
      const summary = QuizRunSummary(
        categoryId: 'mixed',
        answers: [
          QuizAnswerRecord(
            question: question,
            selectedIndex: 0,
            isCorrect: true,
            points: 100,
            elapsedSeconds: 4,
          ),
        ],
        score: 100,
        elapsedSeconds: 20,
        serverVerified: true,
        bonusXp: 50,
      );

      expect(summary.xpEarned, 150);
    });

    test('server-verified XP uses the authoritative score', () {
      const summary = QuizRunSummary(
        categoryId: 'culture',
        answers: [
          QuizAnswerRecord(
            question: question,
            selectedIndex: 0,
            isCorrect: true,
            points: 100,
            elapsedSeconds: 4,
          ),
          QuizAnswerRecord(
            question: question,
            selectedIndex: 1,
            isCorrect: false,
            points: 0,
            elapsedSeconds: 8,
          ),
        ],
        score: 100,
        elapsedSeconds: 12,
        serverVerified: true,
      );

      expect(summary.serverVerified, isTrue);
      expect(summary.xpEarned, 100);
    });
  });
}
