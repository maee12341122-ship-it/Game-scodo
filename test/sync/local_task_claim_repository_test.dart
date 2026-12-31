import 'package:drift/drift.dart';
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mind_orbit/core/database/app_database.dart';
import 'package:mind_orbit/features/tasks/data/local_task_claim_repository.dart';

void main() {
  late AppDatabase database;
  late LocalTaskClaimRepository repository;

  setUp(() {
    database = AppDatabase(executor: NativeDatabase.memory());
    repository = LocalTaskClaimRepository(database);
  });

  tearDown(() async {
    await database.close();
  });

  test('queues one idempotent local task reward request', () async {
    final first = await repository.queueClaim(
      userId: 'user-a',
      userTaskId: 'task-123',
      taskTemplateId: 'daily-solve',
    );
    final duplicate = await repository.queueClaim(
      userId: 'user-a',
      userTaskId: 'task-123',
      taskTemplateId: 'daily-solve',
    );

    expect(first, isTrue);
    expect(duplicate, isFalse);

    final outbox = await database.select(database.syncOutbox).get();
    final localEvents = await database.select(database.localTaskEvents).get();
    expect(outbox, hasLength(1));
    expect(outbox.single.operationType, 'claim_task_reward');
    expect(outbox.single.entityId, 'task-123');
    expect(outbox.single.syncStatus, 'pending');
    expect(localEvents, hasLength(1));
    expect(localEvents.single.eventType, 'claim_reward');
    expect(localEvents.single.verificationStatus, 'pending');
  });

  test('pending claims are isolated by account and disappear after sync', () async {
    await repository.queueClaim(
      userId: 'user-a',
      userTaskId: 'task-a',
      taskTemplateId: 'daily-solve',
    );
    await repository.queueClaim(
      userId: 'user-b',
      userTaskId: 'task-b',
      taskTemplateId: 'daily-play',
    );

    expect(
      await repository.pendingClaimsForUser('user-a'),
      <String>{'task-a'},
    );
    expect(
      await repository.pendingClaimsForUser('user-b'),
      <String>{'task-b'},
    );

    final first = await (database.select(database.syncOutbox)
          ..where((row) => row.entityId.equals('task-a')))
        .getSingle();
    await (database.update(database.syncOutbox)
          ..where((row) => row.operationId.equals(first.operationId)))
        .write(const SyncOutboxCompanion(syncStatus: Value('synced')));
    await repository.setVerificationStatus(first.operationId, 'verified');

    expect(
      await repository.pendingClaimsForUser('user-a'),
      isEmpty,
    );
    final event = await (database.select(database.localTaskEvents)
          ..where((row) => row.eventId.equals(first.operationId)))
        .getSingle();
    expect(event.verificationStatus, 'verified');
    expect(
      await repository.claimStatusForUser(
        userId: 'user-a',
        userTaskId: 'task-a',
      ),
      'verified',
    );
  });

  test('rejects incomplete ownership or task identifiers', () async {
    expect(
      () => repository.queueClaim(
        userId: '',
        userTaskId: 'task-a',
        taskTemplateId: 'daily-solve',
      ),
      throwsArgumentError,
    );
  });
}
