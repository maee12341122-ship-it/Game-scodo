import 'package:drift/drift.dart';
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mind_orbit/core/database/app_database.dart';
import 'package:mind_orbit/features/achievements/data/local_achievement_claim_repository.dart';

void main() {
  late AppDatabase database;
  late LocalAchievementClaimRepository repository;

  setUp(() {
    database = AppDatabase(executor: NativeDatabase.memory());
    repository = LocalAchievementClaimRepository(database);
  });

  tearDown(() async {
    await database.close();
  });

  test('queues one idempotent local achievement reward request', () async {
    final first = await repository.queueClaim(
      userId: 'user-a',
      achievementId: 'first_solver',
    );
    final duplicate = await repository.queueClaim(
      userId: 'user-a',
      achievementId: 'first_solver',
    );

    expect(first, isTrue);
    expect(duplicate, isFalse);
    final outbox = await database.select(database.syncOutbox).get();
    expect(outbox, hasLength(1));
    expect(outbox.single.operationType, 'claim_achievement');
    expect(outbox.single.entityId, 'first_solver');
  });

  test('pending achievement claims are isolated by account', () async {
    await repository.queueClaim(
      userId: 'user-a',
      achievementId: 'first_solver',
    );
    await repository.queueClaim(
      userId: 'user-b',
      achievementId: 'perfect_game',
    );

    expect(
      await repository.pendingClaimsForUser('user-a'),
      <String>{'first_solver'},
    );
    expect(
      await repository.pendingClaimsForUser('user-b'),
      <String>{'perfect_game'},
    );

    final event = await (database.select(database.syncOutbox)
          ..where((row) => row.entityId.equals('first_solver')))
        .getSingle();
    await (database.update(database.syncOutbox)
          ..where((row) => row.operationId.equals(event.operationId)))
        .write(const SyncOutboxCompanion(syncStatus: Value('synced')));

    expect(
      await repository.pendingClaimsForUser('user-a'),
      isEmpty,
    );
    expect(
      await repository.claimStatusForUser(
        userId: 'user-a',
        achievementId: 'first_solver',
      ),
      'synced',
    );
  });
}
