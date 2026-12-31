import 'package:drift/drift.dart';
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:mind_orbit/core/database/app_database.dart';
import 'package:mind_orbit/features/games/data/local_session_repository.dart';

void main() {
  late AppDatabase database;
  late LocalSessionRepository sessions;

  setUp(() {
    database = AppDatabase(executor: NativeDatabase.memory());
    sessions = LocalSessionRepository(database);
  });

  tearDown(() async {
    await database.close();
  });

  test('guest stage completion increments local progress once', () async {
    const answer = <String, Object?>{'solution': <int>[1, 2, 3, 4]};

    await sessions.save(
      sessionId: 'guest-session-one',
      gameId: 'sudoku',
      stageId: 'sudoku.demo',
      state: 'completed',
      snapshot: const <String, Object?>{'board': <int>[1, 2, 3, 4]},
      moveCount: 5,
      completionAnswer: answer,
    );

    // Reopening and completing the same stage must not count it twice.
    await sessions.save(
      sessionId: 'guest-session-two',
      gameId: 'sudoku',
      stageId: 'sudoku.demo',
      state: 'completed',
      snapshot: const <String, Object?>{'board': <int>[1, 2, 3, 4]},
      moveCount: 4,
      completionAnswer: answer,
    );

    final progress = await (database.select(database.localGameProgress)
          ..where((row) => row.gameId.equals('sudoku')))
        .getSingle();
    final results = await (database.select(database.localStageResults)
          ..where((row) =>
              row.gameId.equals('sudoku') &
              row.stageId.equals('sudoku.demo')))
        .get();
    final cloudCompletions = await (database.select(database.syncOutbox)
          ..where((row) => row.operationType.equals('complete_verified_stage')))
        .get();

    expect(progress.completedStages, 1);
    expect(progress.totalStars, 1);
    expect(progress.currentStageNumber, 2);
    expect(progress.bestScore, 5);
    expect(results, hasLength(1));
    expect(cloudCompletions, isEmpty);
  });

  test('authenticated completion queues one stable verification event', () async {
    const answer = <String, Object?>{'solution': <int>[1, 2, 3, 4]};

    await sessions.save(
      sessionId: 'account-session-one',
      gameId: 'sudoku',
      stageId: 'sudoku.demo',
      state: 'completed',
      userId: 'account-user',
      snapshot: const <String, Object?>{'board': <int>[1, 2, 3, 4]},
      completionAnswer: answer,
    );

    await sessions.save(
      sessionId: 'account-session-two',
      gameId: 'sudoku',
      stageId: 'sudoku.demo',
      state: 'completed',
      userId: 'account-user',
      snapshot: const <String, Object?>{'board': <int>[1, 2, 3, 4]},
      completionAnswer: answer,
    );

    final results = await database.select(database.localStageResults).get();
    final cloudCompletions = await (database.select(database.syncOutbox)
          ..where((row) => row.operationType.equals('complete_verified_stage')))
        .get();
    final guestProgress = await database.select(database.localGameProgress).get();

    expect(results, hasLength(1));
    expect(results.single.localResultId, contains('account-user'));
    expect(cloudCompletions, hasLength(1));
    expect(cloudCompletions.single.syncStatus, 'pending');
    expect(guestProgress, isEmpty);
  });
}
