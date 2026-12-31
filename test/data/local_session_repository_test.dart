import 'dart:convert';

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
    final guest = await database.select(database.localGuestProfiles).getSingle();
    expect(guest.experience, 10);
    expect(guest.playerLevel, 1);
    expect(guest.localCoins, 2);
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
  test('session sync outbox keeps the active stage content version', () async {
    await sessions.save(
      sessionId: 'futoshiki-session-v3',
      gameId: 'futoshiki',
      stageId: 'futoshiki.classic.generated.v3.001',
      state: 'in_progress',
      userId: 'account-user',
      contentVersion: 3,
      snapshot: const <String, Object?>{
        'board': <List<int>>[
          <int>[0, 2, 0, 0],
          <int>[3, 4, 0, 2],
          <int>[2, 3, 4, 0],
          <int>[0, 0, 2, 3],
        ],
      },
    );

    final local = await (database.select(database.localGameSessions)
          ..where((row) => row.sessionId.equals('futoshiki-session-v3')))
        .getSingle();
    final event = await (database.select(database.syncOutbox)
          ..where((row) => row.operationType.equals('sync_game_session')))
        .getSingle();
    final payload = jsonDecode(event.payloadJson) as Map<String, dynamic>;

    expect(local.contentVersion, 3);
    expect(payload['contentVersion'], 3);
    expect(event.syncStatus, 'pending');
  });

  test('guest progress advances from the actual completed stage without regressing', () async {
    const answer = <String, Object?>{'board': <int>[1, 2, 3, 4]};

    await sessions.save(
      sessionId: 'guest-stage-250',
      gameId: 'sudoku',
      stageId: 'sudoku.generated.250',
      state: 'completed',
      stageNumber: 250,
      snapshot: const <String, Object?>{'board': <int>[1, 2, 3, 4]},
      moveCount: 9,
      completionAnswer: answer,
    );

    var progress = await (database.select(database.localGameProgress)
          ..where((row) => row.gameId.equals('sudoku')))
        .getSingle();
    expect(progress.currentStageNumber, 251);
    expect(progress.completedStages, 1);

    await sessions.save(
      sessionId: 'guest-stage-100',
      gameId: 'sudoku',
      stageId: 'sudoku.generated.100',
      state: 'completed',
      stageNumber: 100,
      snapshot: const <String, Object?>{'board': <int>[1, 2, 3, 4]},
      moveCount: 7,
      completionAnswer: answer,
    );

    progress = await (database.select(database.localGameProgress)
          ..where((row) => row.gameId.equals('sudoku')))
        .getSingle();
    expect(progress.currentStageNumber, 251);
    expect(progress.completedStages, 2);
    expect(progress.totalStars, 2);
    final guest = await database.select(database.localGuestProfiles).getSingle();
    // Stage 250 grants 20 XP and 5 coins; stage 100 grants 10 XP and 2 coins.
    expect(guest.experience, 30);
    expect(guest.localCoins, 7);
    expect(guest.playerLevel, 1);
  });

}
