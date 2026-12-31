import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:drift/drift.dart';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../core/config/app_config.dart';
import '../../core/database/app_database.dart';
import '../shop/data/local_purchase_queue.dart';

class InternetProbe {
  InternetProbe({http.Client? client}) : _client = client ?? http.Client();

  final http.Client _client;

  Future<bool> isInternetReachable() async {
    if (!AppConfig.hasSupabaseConfiguration) return false;
    final uri = Uri.parse('${AppConfig.supabaseUrl}/auth/v1/health');
    try {
      final response = await _client
          .get(uri, headers: <String, String>{'apikey': AppConfig.supabasePublishableKey})
          .timeout(const Duration(seconds: 5));
      return response.statusCode >= 200 && response.statusCode < 500;
    } on Exception {
      return false;
    }
  }

  void close() => _client.close();
}

class SyncManager {
  SyncManager({
    required AppDatabase database,
    required SupabaseClient supabase,
    Connectivity? connectivity,
    InternetProbe? internetProbe,
  })  : _database = database,
        _supabase = supabase,
        _connectivity = connectivity ?? Connectivity(),
        _internetProbe = internetProbe ?? InternetProbe();

  final AppDatabase _database;
  final SupabaseClient _supabase;
  final Connectivity _connectivity;
  final InternetProbe _internetProbe;

  StreamSubscription<List<ConnectivityResult>>? _connectivitySubscription;
  StreamSubscription<AuthState>? _authSubscription;
  Timer? _retryTimer;
  bool _running = false;
  bool _disposed = false;

  Future<void> start() async {
    if (_disposed) throw StateError('SyncManager has been disposed.');
    _connectivitySubscription ??= _connectivity.onConnectivityChanged.listen((_) {
      unawaited(syncPending());
    });
    _authSubscription ??= _supabase.auth.onAuthStateChange.listen((_) {
      unawaited(syncPending());
    });
    _retryTimer ??= Timer.periodic(const Duration(seconds: 30), (_) {
      unawaited(syncPending());
    });
    await _recoverInterruptedOperations();
    await syncPending();
  }

  Future<void> _recoverInterruptedOperations() async {
    await (_database.update(_database.syncOutbox)
          ..where((row) => row.syncStatus.equals('syncing')))
        .write(
      const SyncOutboxCompanion(
        syncStatus: Value('pending'),
        nextAttemptAt: Value(null),
      ),
    );
  }

  Future<bool> _hasConnection() async {
    try {
      final results = await _connectivity.checkConnectivity();
      if (results.isEmpty || results.every((r) => r == ConnectivityResult.none)) {
        return false;
      }
      return await _internetProbe.isInternetReachable();
    } on Exception {
      return false;
    }
  }

  Future<void> syncPending() async {
    if (_disposed || _running || _supabase.auth.currentUser == null) return;
    if (!await _hasConnection()) return;
    _running = true;
    try {
      final now = DateTime.now().toUtc();
      final query = _database.select(_database.syncOutbox)
        ..where((row) =>
            row.syncStatus.equals('pending') &
            (row.nextAttemptAt.isNull() |
                row.nextAttemptAt.isSmallerOrEqualValue(now)))
        ..orderBy([(row) => OrderingTerm.asc(row.createdAt)])
        ..limit(50);
      final events = await query.get();
      for (final event in events) {
        await _process(event);
      }
    } finally {
      _running = false;
    }
  }

  Future<bool> _claim(SyncOutboxData event) async {
    final count = await (_database.update(_database.syncOutbox)
          ..where((row) =>
              row.operationId.equals(event.operationId) &
              row.syncStatus.equals('pending')))
        .write(
      const SyncOutboxCompanion(
        syncStatus: Value('syncing'),
        nextAttemptAt: Value(null),
      ),
    );
    return count > 0;
  }

  Future<void> _process(SyncOutboxData event) async {
    switch (event.operationType) {
      case 'sync_game_session':
        await _processGameSession(event);
        return;
      case 'complete_verified_stage':
        await _processStageCompletion(event);
        return;
      case 'purchase_cosmetic':
        await _processPurchase(event);
        return;
      case 'claim_task_reward':
        await _processTaskRewardClaim(event);
        return;
      case 'claim_achievement':
        await _processAchievementClaim(event);
        return;
      case 'mark_notification_read':
        await _processNotificationRead(event);
        return;
      default:
        await _markOutboxStatus(event, 'rejected', 'unsupported_operation_type');
        return;
    }
  }

  Future<void> _processGameSession(SyncOutboxData event) async {
    try {
      final query = _database.select(_database.localGameSessions)
        ..where((row) => row.sessionId.equals(event.entityId));
      final localSession = await query.getSingleOrNull();
      if (localSession == null) {
        await _recordFailure(event, 'local_session_not_found');
        return;
      }

      final currentUserId = _supabase.auth.currentUser?.id;
      if (currentUserId == null) return;
      // A guest session remains device-local. A session owned by another
      // account stays pending until that account signs in again.
      if (localSession.userId == null) {
        await _markOutboxStatus(event, 'local_only', 'guest_session_is_device_local');
        return;
      }
      if (localSession.userId != currentUserId) return;
      if (!await _claim(event)) return;

      final payload = jsonDecode(event.payloadJson) as Map<String, dynamic>;
      await _supabase.rpc<dynamic>(
        'sync_game_session',
        params: <String, Object?>{
          'p_operation_id': event.operationId,
          'p_session_id': payload['sessionId'],
          'p_game_id': payload['gameId'],
          'p_stage_id': payload['stageId'],
          'p_session_state': payload['state'],
          'p_snapshot': payload['snapshot'],
          'p_elapsed_seconds': payload['elapsedSeconds'] ?? 0,
          'p_move_count': payload['moveCount'] ?? 0,
          'p_error_count': payload['errorCount'] ?? 0,
          'p_hint_count': payload['hintCount'] ?? 0,
          'p_content_version': payload['contentVersion'] ?? 1,
        },
      );
      await _markOutboxStatus(event, 'synced', null);
    } catch (error, stackTrace) {
      await _recordFailure(event, error.toString());
      debugPrint('MIND ORBIT session sync failed: $error\n$stackTrace');
    }
  }

  Future<void> _processPurchase(SyncOutboxData event) async {
    final queue = LocalPurchaseQueue(_database);
    try {
      final purchaseQuery = _database.select(_database.localPendingPurchases)
        ..where((row) => row.purchaseRequestId.equals(event.entityId));
      final localPurchase = await purchaseQuery.getSingleOrNull();
      if (localPurchase == null) {
        await _markOutboxStatus(
          event,
          'rejected',
          'local_purchase_request_not_found',
        );
        return;
      }

      final payload = jsonDecode(event.payloadJson) as Map<String, dynamic>;
      final currentUserId = _supabase.auth.currentUser?.id;
      if (currentUserId == null) {
        await _markOutboxStatus(
          event,
          'pending',
          'account_signed_out_before_purchase_sync',
        );
        return;
      }

      // A queued request belongs to its creating account. Never transfer a
      // purchase intent to whichever account happens to sign in later.
      // A request may wait while another account is signed in. Do not
      // transfer it; retry it when its original owner returns.
      if (localPurchase.userId != currentUserId) return;

      // A mismatched payload means the local request itself is inconsistent.
      if (payload['userId']?.toString() != localPurchase.userId ||
          payload['itemId']?.toString() != localPurchase.itemId) {
        await queue.setStatus(
          requestId: localPurchase.purchaseRequestId,
          status: 'local_only',
          resultJson: jsonEncode(<String, Object?>{
            'error': 'purchase_payload_mismatch',
          }),
        );
        await _markOutboxStatus(
          event,
          'local_only',
          'purchase_payload_mismatch',
        );
        return;
      }

      if (localPurchase.requestState != 'pending') {
        await _markOutboxStatus(
          event,
          localPurchase.requestState == 'confirmed' ? 'synced' : 'rejected',
          null,
        );
        return;
      }
      if (!await _claim(event)) return;

      Map<String, dynamic> receipt;
      try {
        final response = await _supabase.rpc<dynamic>(
          'purchase_cosmetic',
          params: <String, Object?>{
            'p_item_id': localPurchase.itemId,
            'p_idempotency_key': event.operationId,
          },
        );
        if (response is! Map || response['success'] != true) {
          final rejection = response is Map
              ? (response['error']?.toString() ?? 'purchase_rejected')
              : 'invalid_purchase_response';
          await queue.setStatus(
            requestId: localPurchase.purchaseRequestId,
            status: 'rejected',
            resultJson: jsonEncode(<String, Object?>{'error': rejection}),
          );
          await _markOutboxStatus(event, 'rejected', rejection);
          return;
        }
        receipt = Map<String, dynamic>.from(response);
      } on PostgrestException catch (error, stackTrace) {
        const permanentCodes = <String>{
          'P0001',
          'P0002',
          '22023',
          '42501',
          '23505',
          '22003',
        };
        if (error.code != null && permanentCodes.contains(error.code)) {
          await queue.setStatus(
            requestId: localPurchase.purchaseRequestId,
            status: 'rejected',
            resultJson: jsonEncode(<String, Object?>{
              'error': error.message,
              'code': error.code,
            }),
          );
          await _markOutboxStatus(event, 'rejected', error.message);
        } else {
          await _recordFailure(event, error.message);
          debugPrint('MIND ORBIT purchase RPC failed: $error\\n$stackTrace');
        }
        return;
      }

      // Once purchase_cosmetic confirms the wallet/inventory transaction,
      // purchase is final. A later equip failure is never a rejected purchase.
      await queue.setStatus(
        requestId: localPurchase.purchaseRequestId,
        status: 'confirmed',
        resultJson: jsonEncode(receipt),
      );
      await _markOutboxStatus(event, 'synced', null);

      try {
        if (localPurchase.category == 'companion') {
          final companionId =
              localPurchase.itemId.replaceAll('_companion', '');
          await _supabase.rpc<dynamic>(
            'equip_companion',
            params: <String, Object?>{'p_companion_id': companionId},
          );
        } else {
          await _supabase.rpc<dynamic>(
            'equip_cosmetic',
            params: <String, Object?>{'p_item_id': localPurchase.itemId},
          );
        }
      } catch (equipError, stackTrace) {
        await queue.setStatus(
          requestId: localPurchase.purchaseRequestId,
          status: 'confirmed',
          resultJson: jsonEncode(<String, Object?>{
            'purchase': receipt,
            'equip_pending': true,
            'equip_error': equipError.toString(),
          }),
        );
        debugPrint(
          'MIND ORBIT purchase confirmed; equipment remains pending: '
          '$equipError\\n$stackTrace',
        );
      }
    } catch (error, stackTrace) {
      await _recordFailure(event, error.toString());
      debugPrint('MIND ORBIT purchase processing failed: $error\\n$stackTrace');
    }
  }

  Future<void> _processTaskRewardClaim(SyncOutboxData event) async {
    try {
      final payload = jsonDecode(event.payloadJson) as Map<String, dynamic>;
      final currentUserId = _supabase.auth.currentUser?.id;
      if (currentUserId == null) return;

      final userId = payload['userId']?.toString();
      final userTaskId = payload['userTaskId']?.toString();
      // Do not attach the request to another account. Leave it pending
      // until the original owner signs in again.
      if (userId != currentUserId) return;
      if (userTaskId == null || userTaskId != event.entityId) {
        await (_database.update(_database.localTaskEvents)
              ..where((row) => row.eventId.equals(event.operationId)))
            .write(
          const LocalTaskEventsCompanion(
            verificationStatus: Value('rejected'),
          ),
        );
        await _markOutboxStatus(event, 'rejected', 'invalid_task_claim_payload');
        return;
      }
      if (!await _claim(event)) return;

      try {
        final response = await _supabase.rpc<dynamic>(
          'claim_task_reward',
          params: <String, Object?>{
            'p_user_task_id': userTaskId,
            'p_idempotency_key': event.operationId,
          },
        );
        if (response is! Map || response['success'] != true) {
          final rejection = response is Map
              ? (response['error']?.toString() ?? 'task_reward_claim_rejected')
              : 'invalid_task_claim_response';
          await (_database.update(_database.localTaskEvents)
                ..where((row) => row.eventId.equals(event.operationId)))
              .write(
            const LocalTaskEventsCompanion(
              verificationStatus: Value('rejected'),
            ),
          );
          await _markOutboxStatus(event, 'rejected', rejection);
          return;
        }

        await (_database.update(_database.localTaskEvents)
              ..where((row) => row.eventId.equals(event.operationId)))
            .write(
          const LocalTaskEventsCompanion(
            verificationStatus: Value('verified'),
          ),
        );
        await _markOutboxStatus(event, 'synced', null);
      } on PostgrestException catch (error, stackTrace) {
        const permanentCodes = <String>{
          '28000',
          '22023',
          '42501',
          'P0001',
          'P0002',
          '23505',
        };
        if (error.code != null && permanentCodes.contains(error.code)) {
          await (_database.update(_database.localTaskEvents)
                ..where((row) => row.eventId.equals(event.operationId)))
              .write(
            const LocalTaskEventsCompanion(
              verificationStatus: Value('rejected'),
            ),
          );
          await _markOutboxStatus(event, 'rejected', error.message);
        } else {
          await _recordFailure(event, error.message);
          debugPrint('MIND ORBIT task reward sync failed: $error\\n$stackTrace');
        }
      }
    } catch (error, stackTrace) {
      await _recordFailure(event, error.toString());
      debugPrint('MIND ORBIT task reward processing failed: $error\\n$stackTrace');
    }
  }

  Future<void> _processAchievementClaim(SyncOutboxData event) async {
    try {
      final payload = jsonDecode(event.payloadJson) as Map<String, dynamic>;
      final currentUserId = _supabase.auth.currentUser?.id;
      if (currentUserId == null) return;

      final userId = payload['userId']?.toString();
      final achievementId = payload['achievementId']?.toString();
      // Keep another account's pending claim untouched until its owner
      // signs in; never transfer it to the active account.
      if (userId != currentUserId) return;
      if (achievementId == null || achievementId != event.entityId) {
        await _markOutboxStatus(
          event,
          'rejected',
          'invalid_achievement_claim_payload',
        );
        return;
      }
      if (!await _claim(event)) return;

      try {
        final response = await _supabase.rpc<dynamic>(
          'claim_achievement',
          params: <String, Object?>{
            'p_achievement_id': achievementId,
          },
        );
        if (response is! Map || response['success'] != true) {
          final rejection = response is Map
              ? (response['error']?.toString() ??
                  'achievement_reward_claim_rejected')
              : 'invalid_achievement_claim_response';
          await _markOutboxStatus(event, 'rejected', rejection);
          return;
        }
        await _markOutboxStatus(event, 'synced', null);
      } on PostgrestException catch (error, stackTrace) {
        const permanentCodes = <String>{
          '28000',
          '22023',
          '42501',
          'P0001',
          'P0002',
          '23505',
        };
        if (error.code != null && permanentCodes.contains(error.code)) {
          await _markOutboxStatus(event, 'rejected', error.message);
        } else {
          await _recordFailure(event, error.message);
          debugPrint(
            'MIND ORBIT achievement reward sync failed: $error\\n$stackTrace',
          );
        }
      }
    } catch (error, stackTrace) {
      await _recordFailure(event, error.toString());
      debugPrint(
        'MIND ORBIT achievement reward processing failed: $error\\n$stackTrace',
      );
    }
  }

  Future<void> _processNotificationRead(SyncOutboxData event) async {
    try {
      final payload = jsonDecode(event.payloadJson) as Map<String, dynamic>;
      final currentUserId = _supabase.auth.currentUser?.id;
      if (currentUserId == null) return;

      final userId = payload['userId']?.toString();
      final notificationId = payload['notificationId']?.toString();
      final readAt = payload['readAt']?.toString();
      // Keep this read receipt pending until its owning account returns.
      if (userId != currentUserId) return;
      if (notificationId == null ||
          notificationId != event.entityId ||
          DateTime.tryParse(readAt ?? '') == null) {
        await _markOutboxStatus(
          event,
          'rejected',
          'invalid_notification_read_payload',
        );
        return;
      }
      if (!await _claim(event)) return;

      try {
        final response = await _supabase
            .from('in_app_notifications')
            .update(<String, Object?>{'read_at': readAt})
            .eq('notification_id', notificationId)
            .eq('user_id', currentUserId)
            .select('notification_id');
        if (response.isEmpty) {
          await _markOutboxStatus(
            event,
            'rejected',
            'notification_not_found_or_not_owned',
          );
          return;
        }
        await _markOutboxStatus(event, 'synced', null);
      } on PostgrestException catch (error, stackTrace) {
        const permanentCodes = <String>{
          '28000',
          '22023',
          '42501',
          'P0001',
          'P0002',
          '23505',
        };
        if (error.code != null && permanentCodes.contains(error.code)) {
          await _markOutboxStatus(event, 'rejected', error.message);
        } else {
          await _recordFailure(event, error.message);
          debugPrint(
            'MIND ORBIT notification read sync failed: $error\\n$stackTrace',
          );
        }
      }
    } catch (error, stackTrace) {
      await _recordFailure(event, error.toString());
      debugPrint(
        'MIND ORBIT notification read processing failed: $error\\n$stackTrace',
      );
    }
  }

  Future<void> _processStageCompletion(SyncOutboxData event) async {
    try {
      final resultQuery = _database.select(_database.localStageResults)
        ..where((row) => row.localResultId.equals(event.entityId));
      final localResult = await resultQuery.getSingleOrNull();
      if (localResult == null) {
        await _markOutboxStatus(
          event,
          'rejected',
          'local_stage_result_not_found',
        );
        return;
      }

      final payload = jsonDecode(event.payloadJson) as Map<String, dynamic>;
      // Older v2 outbox rows used the session UUID as their result entity ID.
      final sessionId = payload['sessionId']?.toString() ?? event.entityId;
      if (sessionId.isEmpty) {
        await _markOutboxStatus(
          event,
          'rejected',
          'local_session_id_missing',
        );
        return;
      }

      final currentUserId = _supabase.auth.currentUser?.id;
      if (currentUserId == null) return;

      final sessionQuery = _database.select(_database.localGameSessions)
        ..where((row) => row.sessionId.equals(sessionId));
      final localSession = await sessionQuery.getSingleOrNull();
      if (localSession == null) {
        await _markOutboxStatus(
          event,
          'rejected',
          'local_session_not_found',
        );
        return;
      }
      // Guest results are never attached to an account. Results belonging to
      // another authenticated user wait until their owner signs back in.
      if (localSession.userId == null) {
        await _markOutboxStatus(
          event,
          'local_only',
          'guest_progress_is_device_local',
        );
        return;
      }
      if (localSession.userId != currentUserId) return;
      if (localSession.stageId != localResult.stageId ||
          localSession.gameId != localResult.gameId) {
        await _markOutboxStatus(
          event,
          'rejected',
          'local_session_stage_or_game_mismatch',
        );
        return;
      }
      if (!await _claim(event)) return;

      final response = await _supabase.rpc<dynamic>(
        'complete_verified_stage',
        params: <String, Object?>{
          'p_stage_id': payload['stageId'],
          'p_submitted_answer': payload['answer'],
          'p_idempotency_key': event.operationId,
          // The session snapshot may still be queued. The server verifies
          // stage ownership independently and accepts a nullable session ID.
          'p_session_id': null,
          'p_elapsed_seconds': payload['elapsedSeconds'] ?? 0,
          'p_move_count': payload['moveCount'] ?? 0,
          'p_error_count': payload['errorCount'] ?? 0,
          'p_hint_count': payload['hintCount'] ?? 0,
        },
      );

      if (response is! Map || response['success'] != true) {
        final message = response is Map
            ? (response['error']?.toString() ?? 'stage_completion_rejected')
            : 'invalid_stage_completion_response';
        await (_database.update(_database.localStageResults)
              ..where((row) => row.localResultId.equals(event.entityId)))
            .write(
          const LocalStageResultsCompanion(
            verificationStatus: Value('rejected'),
          ),
        );
        await _markOutboxStatus(event, 'rejected', message);
        return;
      }

      await (_database.update(_database.localStageResults)
            ..where((row) => row.localResultId.equals(event.entityId)))
          .write(
        const LocalStageResultsCompanion(
          verificationStatus: Value('verified'),
        ),
      );
      await _markOutboxStatus(event, 'synced', null);
    } catch (error, stackTrace) {
      await _recordFailure(event, error.toString());
      debugPrint(
        'MIND ORBIT verified completion sync failed: $error\\n$stackTrace',
      );
    }
  }

  Future<void> _markOutboxStatus(
    SyncOutboxData event,
    String status,
    String? message,
  ) async {
    await (_database.update(_database.syncOutbox)
          ..where((row) => row.operationId.equals(event.operationId)))
        .write(
      SyncOutboxCompanion(
        syncStatus: Value(status),
        lastError: Value(message),
        nextAttemptAt: const Value(null),
      ),
    );
  }

  Future<void> _recordFailure(SyncOutboxData event, String message) async {
    final attempts = event.attempts + 1;
    final seconds =
        math.min(300, math.pow(2, math.min(attempts, 8)).toInt()).toInt();
    final nextAttempt = DateTime.now().toUtc().add(Duration(seconds: seconds));
    await (_database.update(_database.syncOutbox)
          ..where((row) => row.operationId.equals(event.operationId)))
        .write(
      SyncOutboxCompanion(
        attempts: Value(attempts),
        lastError: Value(message.length > 500 ? message.substring(0, 500) : message),
        nextAttemptAt: Value(nextAttempt),
        syncStatus: Value(attempts >= 8 ? 'failed' : 'pending'),
      ),
    );
  }

  Future<void> dispose() async {
    _disposed = true;
    _retryTimer?.cancel();
    await _connectivitySubscription?.cancel();
    await _authSubscription?.cancel();
    _internetProbe.close();
  }
}
