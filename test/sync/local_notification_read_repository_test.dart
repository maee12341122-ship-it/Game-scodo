import 'package:drift/drift.dart' hide isNull;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mind_orbit/core/database/app_database.dart';
import 'package:mind_orbit/features/notifications/data/local_notification_read_repository.dart';

void main() {
  late AppDatabase database;
  late LocalNotificationReadRepository repository;

  setUp(() {
    database = AppDatabase(executor: NativeDatabase.memory());
    repository = LocalNotificationReadRepository(database);
  });

  tearDown(() async {
    await database.close();
  });

  test('queues one pending read per notification and account', () async {
    const readAt = '2027-01-01T00:00:00.000Z';
    final first = await repository.queueRead(
      userId: 'user-a',
      notificationId: 'notification-1',
      readAt: readAt,
    );
    final duplicate = await repository.queueRead(
      userId: 'user-a',
      notificationId: 'notification-1',
      readAt: readAt,
    );

    expect(first, isTrue);
    expect(duplicate, isFalse);
    expect(
      await repository.pendingReadAtForUser('user-a'),
      <String, String>{'notification-1': readAt},
    );
    expect(await repository.pendingReadAtForUser('user-b'), isEmpty);
  });

  test('retries a failed read receipt without changing its UUID', () async {
    await repository.queueRead(
      userId: 'user-a',
      notificationId: 'notification-retry',
      readAt: '2027-01-01T00:00:00.000Z',
    );
    final original = await database.select(database.syncOutbox).getSingle();
    await (database.update(database.syncOutbox)
          ..where((row) => row.operationId.equals(original.operationId)))
        .write(
      const SyncOutboxCompanion(
        syncStatus: Value('failed'),
        attempts: Value(8),
        lastError: Value('temporary_network_failure'),
      ),
    );

    final retried = await repository.queueRead(
      userId: 'user-a',
      notificationId: 'notification-retry',
      readAt: '2027-01-01T00:01:00.000Z',
    );
    final after = await database.select(database.syncOutbox).get();

    expect(retried, isTrue);
    expect(after, hasLength(1));
    expect(after.single.operationId, original.operationId);
    expect(after.single.syncStatus, 'pending');
    expect(after.single.attempts, 0);
    expect(
      (await repository.pendingReadAtForUser('user-a'))['notification-retry'],
      '2027-01-01T00:00:00.000Z',
    );
  });

  test('read operations remain owner-scoped and report sync status', () async {
    await repository.queueRead(
      userId: 'user-a',
      notificationId: 'notification-1',
      readAt: '2027-01-01T00:00:00.000Z',
    );
    final event = await database.select(database.syncOutbox).getSingle();
    await (database.update(database.syncOutbox)
          ..where((row) => row.operationId.equals(event.operationId)))
        .write(const SyncOutboxCompanion(syncStatus: Value('synced')));

    expect(
      await repository.statusForUser(
        userId: 'user-a',
        notificationId: 'notification-1',
      ),
      'synced',
    );
    expect(
      await repository.statusForUser(
        userId: 'user-b',
        notificationId: 'notification-1',
      ),
      isNull,
    );
    expect(
      await repository.pendingReadAtForUser('user-a'),
      isEmpty,
    );
  });
}
