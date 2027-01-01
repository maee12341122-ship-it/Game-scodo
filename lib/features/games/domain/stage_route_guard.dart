import 'dart:convert';

import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/bootstrap/app_bootstrap.dart';

/// Prevents direct/deep links from bypassing the visible stage-map lock.
///
/// This uses the locally cached account progress to stay fast and offline-safe.
/// If an account has no cache yet, advanced deep links are sent to the stage
/// map, which loads the authoritative row from Supabase before the player
/// chooses a stage. The server independently enforces every verified result.
class StageRouteGuard {
  const StageRouteGuard._();

  static const int maxStageNumber = 500;

  static String? redirectPath({
    required String gameId,
    required int requestedStage,
    required int unlockedStage,
  }) {
    final boundedStage = requestedStage.clamp(1, maxStageNumber).toInt();
    final boundedUnlock = unlockedStage.clamp(1, maxStageNumber + 1).toInt();
    return boundedStage > boundedUnlock ? '/stages/$gameId' : null;
  }

  static Future<String?> redirectToStageMap(String gameId, Uri uri) async {
    final requestedStage =
        (int.tryParse(uri.queryParameters['stage'] ?? '1') ?? 1)
            .clamp(1, maxStageNumber)
            .toInt();

    var unlockedStage = 1;
    try {
      final database = AppBootstrap.database;
      final user = AppBootstrap.isSupabaseInitialized
          ? Supabase.instance.client.auth.currentUser
          : null;

      if (user == null) {
        final local = await (database.select(database.localGameProgress)
              ..where((row) => row.gameId.equals(gameId)))
            .getSingleOrNull();
        unlockedStage = local?.currentStageNumber ?? 1;
      } else {
        final cacheKey = 'stage_progress_cache:${user.id}:$gameId';
        final cached = await (database.select(database.localUserSettings)
              ..where((row) => row.settingKey.equals(cacheKey)))
            .getSingleOrNull();
        if (cached != null) {
          final payload = jsonDecode(cached.settingValue);
          if (payload is Map) {
            final value = payload['current_stage_number'];
            unlockedStage = value is num
                ? value.toInt()
                : int.tryParse(value?.toString() ?? '') ?? 1;
          }
        }
      }
    } on Object {
      // A missing/invalid cache must fail closed for advanced deep links.
      unlockedStage = 1;
    }

    return redirectPath(
      gameId: gameId,
      requestedStage: requestedStage,
      unlockedStage: unlockedStage,
    );
  }
}
