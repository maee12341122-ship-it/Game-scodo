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
  }) {
    final query = _database.select(_database.localGameSessions)
      ..where((row) => row.gameId.equals(gameId) & row.stageId.equals(stageId))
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
  }) async {
    final now = DateTime.now().toUtc();
    final json = jsonEncode(snapshot);
    await _database.transaction(() async {
      await _database.into(_database.localGameSessions).insertOnConflictUpdate(
            LocalGameSessionsCompanion.insert(
              sessionId: sessionId,
              gameId: gameId,
              stageId: stageId,
              sessionState: state,
              snapshotJson: json,
              updatedAt: now,
            ),
          );
      await _database.into(_database.syncOutbox).insert(
            SyncOutboxCompanion.insert(
              operationId: Uuid().v4(),
              entityType: 'game_session',
              entityId: sessionId,
              operationType: 'upsert_snapshot',
              payloadJson: json,
              createdAt: now,
            ),
          );
    });
  }
}
