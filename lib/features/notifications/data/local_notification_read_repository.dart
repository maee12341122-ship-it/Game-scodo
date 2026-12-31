import 'dart:convert';

import 'package:drift/drift.dart';
import 'package:uuid/uuid.dart';

import '../../../core/database/app_database.dart';

class LocalNotificationReadRepository {
  LocalNotificationReadRepository(this._database);

  final AppDatabase _database;

  Future<bool> queueRead({
    required String userId,
    required String notificationId,
    required String readAt,
  }) async {
    if (userId.trim().isEmpty || notificationId.trim().isEmpty) {
      throw ArgumentError('Notification read ownership and ID are required.');
    }
    final existing = await (_database.select(_database.syncOutbox)
          ..where((row) =>
              row.operationType.equals('mark_notification_read') &
              row.entityId.equals(notificationId) &
              row.syncStatus.isIn(
                const <String>['pending', 'syncing', 'failed'],
              )))
        .get();
    for (final event in existing) {
      try {
        final payload = jsonDecode(event.payloadJson) as Map<String, dynamic>;
        if (payload['userId']?.toString() != userId) continue;
        if (event.syncStatus == 'failed') {
          await (_database.update(_database.syncOutbox)
                ..where((row) => row.operationId.equals(event.operationId)))
              .write(
            const SyncOutboxCompanion(
              syncStatus: Value('pending'),
              attempts: Value(0),
              lastError: Value(null),
              nextAttemptAt: Value(null),
            ),
          );
          return true;
        }
        return false;
      } on FormatException {
        // Ignore malformed legacy records and preserve account isolation.
      } on TypeError {
        // Ignore malformed legacy records and preserve account isolation.
      }
    }

    final operationId = const Uuid().v4();
    final payload = jsonEncode(<String, Object?>{
      'userId': userId,
      'notificationId': notificationId,
      'readAt': readAt,
    });
    await _database.into(_database.syncOutbox).insert(
          SyncOutboxCompanion.insert(
            operationId: operationId,
            entityType: 'notification_read',
            entityId: notificationId,
            operationType: 'mark_notification_read',
            payloadJson: payload,
            createdAt: DateTime.now().toUtc(),
          ),
        );
    return true;
  }

  Future<Map<String, String>> pendingReadAtForUser(String userId) async {
    final events = await (_database.select(_database.syncOutbox)
          ..where((row) =>
              row.operationType.equals('mark_notification_read') &
              row.syncStatus.isIn(
                const <String>['pending', 'syncing', 'failed'],
              )))
        .get();
    final pending = <String, String>{};
    for (final event in events) {
      try {
        final payload = jsonDecode(event.payloadJson) as Map<String, dynamic>;
        if (payload['userId']?.toString() == userId) {
          final readAt = payload['readAt']?.toString();
          if (readAt != null) pending[event.entityId] = readAt;
        }
      } on FormatException {
        // Invalid local payloads remain available for inspection.
      } on TypeError {
        // Invalid local payloads remain available for inspection.
      }
    }
    return pending;
  }

  Future<String?> statusForUser({
    required String userId,
    required String notificationId,
  }) async {
    final events = await (_database.select(_database.syncOutbox)
          ..where((row) =>
              row.operationType.equals('mark_notification_read') &
              row.entityId.equals(notificationId))
          ..orderBy([(row) => OrderingTerm.desc(row.createdAt)]))
        .get();
    for (final event in events) {
      try {
        final payload = jsonDecode(event.payloadJson) as Map<String, dynamic>;
        if (payload['userId']?.toString() == userId) {
          return event.syncStatus;
        }
      } on FormatException {
        // Invalid local payloads remain available for inspection.
      } on TypeError {
        // Invalid local payloads remain available for inspection.
      }
    }
    return null;
  }
}
