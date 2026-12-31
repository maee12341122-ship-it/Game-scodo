import 'dart:convert';

import 'package:drift/drift.dart';
import 'package:uuid/uuid.dart';

import '../../../core/database/app_database.dart';

class LocalAchievementClaimRepository {
  LocalAchievementClaimRepository(this._database);

  final AppDatabase _database;

  Future<bool> queueClaim({
    required String userId,
    required String achievementId,
  }) async {
    if (userId.trim().isEmpty || achievementId.trim().isEmpty) {
      throw ArgumentError('Achievement claim ownership and ID are required.');
    }
    final existing = await (_database.select(_database.syncOutbox)
          ..where((row) =>
              row.operationType.equals('claim_achievement') &
              row.entityId.equals(achievementId) &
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
      'achievementId': achievementId,
    });
    await _database.into(_database.syncOutbox).insert(
          SyncOutboxCompanion.insert(
            operationId: operationId,
            entityType: 'achievement_reward_claim',
            entityId: achievementId,
            operationType: 'claim_achievement',
            payloadJson: payload,
            createdAt: DateTime.now().toUtc(),
          ),
        );
    return true;
  }

  Future<Set<String>> pendingClaimsForUser(String userId) async {
    final events = await (_database.select(_database.syncOutbox)
          ..where((row) =>
              row.operationType.equals('claim_achievement') &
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
        // Invalid local payloads are left for inspection.
      } on TypeError {
        // Invalid local payloads are left for inspection.
      }
    }
    return pending;
  }

  Future<String?> claimStatusForUser({
    required String userId,
    required String achievementId,
  }) async {
    final events = await (_database.select(_database.syncOutbox)
          ..where((row) =>
              row.operationType.equals('claim_achievement') &
              row.entityId.equals(achievementId))
          ..orderBy([(row) => OrderingTerm.desc(row.createdAt)]))
        .get();
    for (final event in events) {
      try {
        final payload = jsonDecode(event.payloadJson) as Map<String, dynamic>;
        if (payload['userId']?.toString() == userId) {
          return event.syncStatus;
        }
      } on FormatException {
        // Invalid local payloads are left for inspection.
      } on TypeError {
        // Invalid local payloads are left for inspection.
      }
    }
    return null;
  }
}
