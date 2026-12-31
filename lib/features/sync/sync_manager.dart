import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:drift/drift.dart';
import 'package:http/http.dart' as http;
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../core/config/app_config.dart';
import '../../core/database/app_database.dart';

class InternetProbe {
  InternetProbe({http.Client? client}) : _client = client ?? http.Client();

  final http.Client _client;

  Future<bool> isInternetReachable() async {
    if (!AppConfig.hasSupabaseConfiguration) return false;

    final uri = Uri.parse('${AppConfig.supabaseUrl}/auth/v1/health');
    try {
      final response = await _client
          .get(
            uri,
            headers: <String, String>{
              'apikey': AppConfig.supabasePublishableKey,
            },
          )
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

    _connectivitySubscription ??=
        _connectivity.onConnectivityChanged.listen((_) {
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
      if (results.isEmpty ||
          results.every((result) => result == ConnectivityResult.none)) {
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

  Future<void> _process(SyncOutboxData event) async {
    if (event.operationType != 'sync_game_session') {
      await _recordFailure(event, 'unsupported_operation_type');
      return;
    }

    try {
      final sessionQuery = _database.select(_database.localGameSessions)
        ..where((row) => row.sessionId.equals(event.entityId));
      final localSession = await sessionQuery.getSingleOrNull();
      if (localSession == null) {
        await _recordFailure(event, 'local_session_not_found');
        return;
      }

      final currentUserId = _supabase.auth.currentUser?.id;
      // Guest sessions remain local until explicit, conflict-aware account
      // linking has been implemented and accepted.
      if (currentUserId == null || localSession.userId != currentUserId) {
        return;
      }

      final claimed = await (_database.update(_database.syncOutbox)
            ..where((row) =>
                row.operationId.equals(event.operationId) &
                row.syncStatus.equals('pending')))
          .write(
        const SyncOutboxCompanion(
          syncStatus: Value('syncing'),
          nextAttemptAt: Value(null),
        ),
      );
      if (claimed == 0) return;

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

      await (_database.update(_database.syncOutbox)
            ..where((row) => row.operationId.equals(event.operationId)))
          .write(
        const SyncOutboxCompanion(
          syncStatus: Value('synced'),
          lastError: Value(null),
          nextAttemptAt: Value(null),
        ),
      );
    } catch (error, stackTrace) {
      await _recordFailure(event, error.toString());
      debugPrint('MIND ORBIT sync failed: $error\n$stackTrace');
    }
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
        lastError: Value(
          message.length > 500 ? message.substring(0, 500) : message,
        ),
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
