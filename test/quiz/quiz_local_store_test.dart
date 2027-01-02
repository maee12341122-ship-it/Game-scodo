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
  test('persists, restores and clears a resumable guest round draft', () async {
    final draft = <String, Object?>{
      'questionCount': 5,
      'trainingDifficulty': 1,
      'questionIds': ['cu-001', 'cu-006', 'cu-007', 'cu-014', 'cu-002'],
      'currentIndex': 2,
      'score': 245,
      'secondsLeft': 13,
      'selectedIndex': null,
      'locked': false,
      'startedAt': '2027-01-01T06:00:00.000Z',
      'answers': [
        {
          'questionId': 'cu-001',
          'selectedIndex': 1,
          'isCorrect': true,
          'points': 115,
          'elapsedSeconds': 5,
        },
        {
          'questionId': 'cu-006',
          'selectedIndex': 0,
          'isCorrect': true,
          'points': 130,
          'elapsedSeconds': 4,
        },
      ],
    };

    await store.saveDraftSession('culture', draft);
    expect(await store.loadDraftSession('culture'), equals(draft));
    expect(await store.loadDraftSession('sports'), isNull);

    await store.clearDraftSession('culture');
    expect(await store.loadDraftSession('culture'), isNull);
  });

  test('removes a corrupted draft without blocking future local sessions', () async {
    final preferences = await SharedPreferences.getInstance();
    await preferences.setString('maydan.player.draft.v1.science', '{broken-json');
    expect(await store.loadDraftSession('science'), isNull);
    expect(preferences.getString('maydan.player.draft.v1.science'), isNull);
  });
  test('unlocks local badges only from completed practice rounds and preserves them', () async {
    QuizRunSummary resultFor(String category, {bool correct = true}) {
      final question = QuizQuestion(
        id: 'badge-$category',
        categoryId: category,
        prompt: 'سؤال تجريبي عن $category',
        options: const ['أ', 'ب', 'ج', 'د'],
        correctIndex: 0,
        explanation: 'تفسير تجريبي.',
        sourceLabel: 'Fixture',
      );
      return QuizRunSummary(
        categoryId: category,
        answers: [
          QuizAnswerRecord(
            question: question,
            selectedIndex: correct ? 0 : 1,
            isCorrect: correct,
            points: correct ? 100 : 0,
            elapsedSeconds: 4,
          ),
        ],
        score: correct ? 100 : 0,
        elapsedSeconds: 4,
      );
    }

    await store.recordResult(resultFor('culture'));
    var ids = await store.loadUnlockedBadgeIds();
    expect(ids, containsAll({'first_round', 'perfect_round'}));

    await store.recordResult(resultFor('sports', correct: false));
    await store.recordResult(resultFor('science', correct: false));
    await store.recordResult(resultFor('history', correct: false));
    await store.recordResult(resultFor('technology', correct: false));

    ids = await store.loadUnlockedBadgeIds();
    expect(ids, contains('five_fields'));
    expect(ids, contains('first_round'));
    expect(ids, contains('perfect_round'));
    expect((await store.loadUnlockedBadges()).map((badge) => badge.id), contains('five_fields'));
  });

}
