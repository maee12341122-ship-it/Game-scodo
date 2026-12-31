import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../config/app_config.dart';

class AppBootstrap {
  AppBootstrap._();

  static Future<void> initialize() async {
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
  }

  static bool get isSupabaseInitialized =>
      AppConfig.hasSupabaseConfiguration;
}
