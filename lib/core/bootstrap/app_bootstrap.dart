import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../features/sync/sync_manager.dart';
import '../config/app_config.dart';
import '../database/app_database.dart';

class AppBootstrap {
  AppBootstrap._();

  static late final AppDatabase database = AppDatabase();
  static SyncManager? _syncManager;
  static bool _supabaseReady = false;

  static Future<void> initialize() async {
    // Local storage is opened first; no internet access is needed to launch.
    await database.customSelect('SELECT 1').getSingle();

    if (!AppConfig.hasSupabaseConfiguration) {
      debugPrint(
        'MIND ORBIT: Supabase configuration is absent; continuing in local mode.',
      );
      return;
    }

    await Supabase.initialize(
      url: AppConfig.supabaseUrl,
      publishableKey: AppConfig.supabasePublishableKey,
    );
    _supabaseReady = true;

    _syncManager = SyncManager(
      database: database,
      supabase: Supabase.instance.client,
    );
    unawaited(_syncManager!.start());
    unawaited(_ensurePlayerChallenges());
  }

  static Future<void> _ensurePlayerChallenges() async {
    if (Supabase.instance.client.auth.currentUser == null) return;
    try {
      await Supabase.instance.client.rpc<dynamic>('ensure_player_challenges');
    } catch (error, stackTrace) {
      debugPrint('MIND ORBIT challenge assignment deferred: $error\\n$stackTrace');
    }
  }

  static Future<void> syncPending() async {
    await _syncManager?.syncPending();
  }

  static bool get isSupabaseInitialized => _supabaseReady;
}
