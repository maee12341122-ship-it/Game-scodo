import 'dart:convert';

import 'package:drift/drift.dart';
import 'package:uuid/uuid.dart';

import '../../../core/database/app_database.dart';

class LocalTaskClaimRepository {
  LocalTaskClaimRepository(this._database);

  final AppDatabase _database;

  Future<bool> queueClaim({
    required String userId,
    required String userTaskId,
    required String taskTemplateId,
  }) async {
    if (userId.trim().isEmpty ||
        userTaskId.trim().isEmpty ||
        taskTemplateId.trim().isEmpty) {
      throw ArgumentError('Task claim ownership and identifiers are required.');
    }
    final existing = await (_database.select(_database.syncOutbox)
          ..where((row) =>
              row.operationType.equals('claim_task_reward') &
              row.entityId.equals(userTaskId) &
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
          await (_database.update(_database.localTaskEvents)
                ..where((row) => row.eventId.equals(event.operationId)))
              .write(
            const LocalTaskEventsCompanion(
              verificationStatus: Value('pending'),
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
    final now = DateTime.now().toUtc();
    final payload = jsonEncode(<String, Object?>{
      'userId': userId,
      'userTaskId': userTaskId,
      'taskTemplateId': taskTemplateId,
    });

    await _database.transaction(() async {
      await _database.into(_database.localTaskEvents).insert(
            LocalTaskEventsCompanion.insert(
              eventId: operationId,
              taskTemplateId: taskTemplateId,
              eventType: 'claim_reward',
              payloadJson: payload,
              verificationStatus: const Value('pending'),
              createdAt: now,
            ),
          );
      await _database.into(_database.syncOutbox).insert(
            SyncOutboxCompanion.insert(
              operationId: operationId,
              entityType: 'task_reward_claim',
              entityId: userTaskId,
              operationType: 'claim_task_reward',
              payloadJson: payload,
              createdAt: now,
            ),
          );
    });
    return true;
  }

  Future<Set<String>> pendingClaimsForUser(String userId) async {
    final events = await (_database.select(_database.syncOutbox)
          ..where((row) =>
              row.operationType.equals('claim_task_reward') &
              row.syncStatus.isIn(
                const <String>['pending', 'syncing', 'failed'],
              )))
        .get();
    final pending = <String>{};
    for (final event in events) {
      try {
        final payload = jsonDecode(event.payloadJson) as Map<String, dynamic>;
        if (payload['userId']?.toString() == userId) {
          pending.add(event.entityId);
        }
      } on FormatException {
        // Invalid local payloads are left for the sync worker to reject.
      } on TypeError {
        // Invalid local payloads are left for the sync worker to reject.
      }
    }
    return pending;
  }

  Future<String?> claimStatusForUser({
    required String userId,
    required String userTaskId,
  }) async {
    final events = await (_database.select(_database.localTaskEvents)
          ..where((row) => row.eventType.equals('claim_reward'))
          ..orderBy([(row) => OrderingTerm.desc(row.createdAt)]))
        .get();
    for (final event in events) {
      try {
        final payload = jsonDecode(event.payloadJson) as Map<String, dynamic>;
        if (payload['userId']?.toString() == userId &&
            payload['userTaskId']?.toString() == userTaskId) {
          return event.verificationStatus;
        }
      } on FormatException {
        // Invalid local payloads are left for inspection.
      } on TypeError {
        // Invalid local payloads are left for inspection.
      }
    }
    return null;
  }

  Future<void> setVerificationStatus(
    String operationId,
    String status,
  ) async {
    await (_database.update(_database.localTaskEvents)
          ..where((row) => row.eventId.equals(operationId)))
        .write(
      LocalTaskEventsCompanion(
        verificationStatus: Value(status),
      ),
    );
  }
}
