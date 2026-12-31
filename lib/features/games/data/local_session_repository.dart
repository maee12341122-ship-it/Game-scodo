import 'dart:convert';

import 'package:drift/drift.dart';
import 'package:uuid/uuid.dart';

import '../../../core/database/app_database.dart';
import '../../auth/data/local_guest_repository.dart';

class LocalSessionRepository {
  LocalSessionRepository(this._database);

  final AppDatabase _database;

  ({int experience, int coins}) _localRewardForStage(int stageNumber) {
    if (stageNumber <= 100) return (experience: 10, coins: 2);
    if (stageNumber <= 200) return (experience: 15, coins: 3);
    if (stageNumber <= 300) return (experience: 20, coins: 5);
    if (stageNumber <= 400) return (experience: 30, coins: 8);
    return (experience: 40, coins: 12);
  }

  int _levelForExperience(int experience) {
    var level = 1;
    while (level < 100 && experience >= level * level * 100) {
      level++;
    }
    return level;
  }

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
    int stageNumber = 1,
    Object? completionAnswer,
  }) async {
    final now = DateTime.now().toUtc();
    final nextStageNumber = (stageNumber + 1).clamp(1, 501).toInt();
    final ownerId = state == 'completed' && completionAnswer != null
        ? userId ??
            (await LocalGuestRepository(_database).getOrCreate()).guestId
        : null;
    final localResultId = ownerId == null
        ? null
        : '$ownerId::$gameId::$stageId';
    final localReward = _localRewardForStage(stageNumber);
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

      // Keep one local result per owner and stage, even after the player
      // restarts the board and receives a new session ID.
      if (state == 'completed' &&
          completionAnswer != null &&
          localResultId != null) {
        final resultQuery = _database.select(_database.localStageResults)
          ..where((row) => row.localResultId.equals(localResultId!));
        final existingResult = await resultQuery.getSingleOrNull();

        if (existingResult == null) {
          await _database.into(_database.localStageResults).insert(
                LocalStageResultsCompanion.insert(
                  localResultId: localResultId,
                  gameId: gameId,
                  stageId: stageId,
                  score: Value(moveCount),
                  elapsedSeconds: Value(elapsedSeconds),
                  errorCount: Value(errorCount),
                  hintCount: Value(hintCount),
                  verificationStatus: Value(
                    userId == null ? 'local_only' : 'pending_verification',
                  ),
                  completedAt: now,
                ),
              );
        } else if (existingResult.verificationStatus != 'verified') {
          await (_database.update(_database.localStageResults)
                ..where((row) => row.localResultId.equals(localResultId!)))
              .write(
            LocalStageResultsCompanion(
              score: Value(moveCount),
              elapsedSeconds: Value(elapsedSeconds),
              errorCount: Value(errorCount),
              hintCount: Value(hintCount),
              verificationStatus: Value(
                userId == null ? 'local_only' : 'pending_verification',
              ),
              completedAt: Value(now),
            ),
          );
        }

        // Guest progression is device-local. It updates once per completed
        // stage and never creates a cloud reward or wallet operation.
        if (userId == null && existingResult == null) {
          // localResultId is only created together with a non-null guest ID.
          final guestId = ownerId!;
          final guestQuery = _database.select(_database.localGuestProfiles)
            ..where((row) => row.guestId.equals(guestId));
          final guest = await guestQuery.getSingleOrNull();
          if (guest != null) {
            final nextExperience = guest.experience + localReward.experience;
            await (_database.update(_database.localGuestProfiles)
                  ..where((row) => row.guestId.equals(guestId)))
                .write(
              LocalGuestProfilesCompanion(
                experience: Value(nextExperience),
                playerLevel: Value(_levelForExperience(nextExperience)),
                localCoins: Value(guest.localCoins + localReward.coins),
                updatedAt: Value(now),
              ),
            );
          }

          final progressQuery = _database.select(_database.localGameProgress)
            ..where((row) => row.gameId.equals(gameId));
          final progress = await progressQuery.getSingleOrNull();
          if (progress == null) {
            await _database.into(_database.localGameProgress).insert(
                  LocalGameProgressCompanion.insert(
                    gameId: gameId,
                    currentStageNumber: Value(nextStageNumber),
                    completedStages: const Value(1),
                    totalStars: const Value(1),
                    bestScore: Value(moveCount),
                    lastPlayedAt: Value(now),
                    updatedAt: now,
                  ),
                );
          } else {
            await (_database.update(_database.localGameProgress)
                  ..where((row) => row.gameId.equals(gameId)))
                .write(
              LocalGameProgressCompanion(
                currentStageNumber: Value(
                  progress.currentStageNumber < nextStageNumber
                      ? nextStageNumber
                      : progress.currentStageNumber,
                ),
                completedStages: Value(progress.completedStages + 1),
                totalStars: Value(progress.totalStars + 1),
                bestScore: Value(
                  moveCount > progress.bestScore
                      ? moveCount
                      : progress.bestScore,
                ),
                lastPlayedAt: Value(now),
                updatedAt: Value(now),
              ),
            );
          }
        }

        // Authenticated results are sent for server verification. Stable
        // localResultId prevents repeat submissions from awarding twice.
        if (userId != null &&
            (existingResult == null ||
                existingResult.verificationStatus != 'verified')) {
          final completionPayload = jsonEncode(<String, Object?>{
            'stageId': stageId,
            'answer': completionAnswer,
            'sessionId': sessionId,
            'elapsedSeconds': elapsedSeconds,
            'moveCount': moveCount,
            'errorCount': errorCount,
            'hintCount': hintCount,
            'localResultId': localResultId,
          });
          final pendingQuery = _database.select(_database.syncOutbox)
            ..where((row) =>
                row.entityType.equals('stage_result') &
                row.entityId.equals(localResultId!) &
                row.syncStatus.equals('pending'))
            ..orderBy([(row) => OrderingTerm.desc(row.createdAt)])
            ..limit(1);
          final pendingResult = await pendingQuery.getSingleOrNull();

          if (pendingResult != null) {
            await (_database.update(_database.syncOutbox)
                  ..where((row) =>
                      row.operationId.equals(pendingResult.operationId)))
                .write(
              SyncOutboxCompanion(
                payloadJson: Value(completionPayload),
                nextAttemptAt: const Value(null),
                lastError: const Value(null),
                createdAt: Value(now),
              ),
            );
          } else {
            await _database.into(_database.syncOutbox).insert(
                  SyncOutboxCompanion.insert(
                    operationId: const Uuid().v4(),
                    entityType: 'stage_result',
                    entityId: localResultId,
                    operationType: 'complete_verified_stage',
                    payloadJson: completionPayload,
                    createdAt: now,
                  ),
                );
          }
        }
      }
    });
  }
}
