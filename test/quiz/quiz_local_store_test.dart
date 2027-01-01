import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:maydan_quiz/quiz/quiz_local_store.dart';
import 'package:maydan_quiz/quiz/quiz_models.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late QuizLocalStore store;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    store = QuizLocalStore(await SharedPreferences.getInstance());
  });

  test('saves completed results and calculates aggregate accuracy', () async {
    const question = QuizQuestion(
      id: 'test-1',
      categoryId: 'culture',
      prompt: 'ما عاصمة فرنسا؟',
      options: ['باريس', 'روما', 'مدريد', 'برلين'],
      correctIndex: 0,
      explanation: 'باريس عاصمة فرنسا.',
      sourceLabel: 'Test fixture',
    );

    const result = QuizRunSummary(
      categoryId: 'culture',
      answers: [
        QuizAnswerRecord(
          question: question,
          selectedIndex: 0,
          isCorrect: true,
          points: 130,
          elapsedSeconds: 10,
        ),
        QuizAnswerRecord(
          question: question,
          selectedIndex: 1,
          isCorrect: false,
          points: 0,
          elapsedSeconds: 12,
        ),
      ],
      score: 130,
      elapsedSeconds: 22,
    );

    await store.recordResult(result);

    final stats = await store.loadStats();
    expect(stats.totalQuizzes, 1);
    expect(stats.totalCorrect, 1);
    expect(stats.totalQuestions, 2);
    expect(stats.accuracy, 50);
    expect(stats.bestScore, 130);
    expect(stats.totalXp, result.xpEarned);

    final history = await store.loadRecentResults();
    expect(history, hasLength(1));
    expect(history.single['score'], 130);
  });

  test('keeps recent result history bounded', () async {
    const question = QuizQuestion(
      id: 'test-2',
      categoryId: 'sports',
      prompt: 'سؤال تجريبي طويل',
      options: ['أ', 'ب'],
      correctIndex: 0,
      explanation: 'تفسير',
      sourceLabel: 'Test fixture',
    );
    for (var i = 0; i < 35; i++) {
      await store.recordResult(
        QuizRunSummary(
          categoryId: 'sports',
          answers: [
            QuizAnswerRecord(
              question: question,
              selectedIndex: 0,
              isCorrect: true,
              points: 100,
              elapsedSeconds: 4,
            ),
          ],
          score: 100 + i,
          elapsedSeconds: 4,
        ),
      );
    }
    expect(await store.loadRecentResults(), hasLength(30));
    expect((await store.loadStats()).totalQuizzes, 35);
  });
}
