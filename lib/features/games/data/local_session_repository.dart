import 'dart:convert';

import 'package:drift/drift.dart';
import 'package:uuid/uuid.dart';

import '../../../core/database/app_database.dart';

class LocalSessionRepository {
  LocalSessionRepository(this._database);

  final AppDatabase _database;

  Future<LocalGameSession?> latest({
    required String gameId,
    required String stageId,
    required String? userId,
  }) {
    final query = _database.select(_database.localGameSessions)
      ..where((row) =>
          row.gameId.equals(gameId) &
          row.stageId.equals(stageId) &
          (userId == null ? row.userId.isNull() : row.userId.equals(userId)))
      ..orderBy([(row) => OrderingTerm.desc(row.updatedAt)])
      ..limit(1);
    return query.getSingleOrNull();
  }

  Future<void> save({
    required String sessionId,
    required String gameId,
    required String stageId,
    required String state,
    required Map<String, Object?> snapshot,
    String? userId,
    int elapsedSeconds = 0,
    int moveCount = 0,
    int errorCount = 0,
    int hintCount = 0,
    int contentVersion = 1,
  }) async {
    final now = DateTime.now().toUtc();
    final sessionJson = jsonEncode(snapshot);
    final outboxPayload = jsonEncode(<String, Object?>{
      'sessionId': sessionId,
      'gameId': gameId,
      'stageId': stageId,
      'state': state,
      'snapshot': snapshot,
      'elapsedSeconds': elapsedSeconds,
      'moveCount': moveCount,
      'errorCount': errorCount,
      'hintCount': hintCount,
      'contentVersion': contentVersion,
    });

    await _database.transaction(() async {
      await _database.into(_database.localGameSessions).insertOnConflictUpdate(
            LocalGameSessionsCompanion.insert(
              sessionId: sessionId,
              userId: Value(userId),
              gameId: gameId,
              stageId: stageId,
              sessionState: state,
              snapshotJson: sessionJson,
              elapsedSeconds: Value(elapsedSeconds),
              moveCount: Value(moveCount),
              errorCount: Value(errorCount),
              hintCount: Value(hintCount),
              contentVersion: Value(contentVersion),
              updatedAt: now,
            ),
          );

      final pendingQuery = _database.select(_database.syncOutbox)
        ..where((row) =>
            row.entityType.equals('game_session') &
            row.entityId.equals(sessionId) &
            row.syncStatus.equals('pending'))
        ..orderBy([(row) => OrderingTerm.desc(row.createdAt)])
        ..limit(1);
      final pending = await pendingQuery.getSingleOrNull();

      if (pending != null) {
        await (_database.update(_database.syncOutbox)
              ..where((row) => row.operationId.equals(pending.operationId)))
            .write(
          SyncOutboxCompanion(
            payloadJson: Value(outboxPayload),
            nextAttemptAt: const Value(null),
            lastError: const Value(null),
            createdAt: Value(now),
          ),
        );
      } else {
        await _database.into(_database.syncOutbox).insert(
              SyncOutboxCompanion.insert(
                operationId: const Uuid().v4(),
                entityType: 'game_session',
                entityId: sessionId,
                operationType: 'sync_game_session',
                payloadJson: outboxPayload,
                createdAt: now,
              ),
            );
      }
    });
  }
}
