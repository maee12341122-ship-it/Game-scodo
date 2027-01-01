class AppConfig {
  const AppConfig._();

  static const String supabaseUrl = String.fromEnvironment('SUPABASE_URL');
  static const String supabasePublishableKey =
      String.fromEnvironment('SUPABASE_PUBLISHABLE_KEY');
  static const String environment =
      String.fromEnvironment('APP_ENV', defaultValue: 'preview');
  static const bool cloudExplicitlyEnabled =
      bool.fromEnvironment('MAYDAN_ENABLE_CLOUD', defaultValue: false);

  // The owner explicitly selected the existing Game scode project for Maydan.
  // Keep this allowlist strict so other Supabase projects cannot be used by
  // accident during development or release builds.
  static const String authorizedMaydanSupabaseHost =
      'culfutvnfyouaibyphtu.supabase.co';

  static bool isMaydanSupabaseProject(String url) {
    final uri = Uri.tryParse(url);
    return uri != null &&
        uri.scheme == 'https' &&
        uri.host.toLowerCase() == authorizedMaydanSupabaseHost;
  }

  static bool isSafeCloudConfiguration({
    required String environment,
    required bool explicitlyEnabled,
    required String url,
    required String publishableKey,
  }) {
    final allowedEnvironment =
        environment == 'development' || environment == 'production';
    return allowedEnvironment &&
        explicitlyEnabled &&
        isMaydanSupabaseProject(url) &&
        publishableKey.startsWith('sb_publishable_');
  }

  static bool get hasSupabaseConfiguration => isSafeCloudConfiguration(
        environment: environment,
        explicitlyEnabled: cloudExplicitlyEnabled,
        url: supabaseUrl,
        publishableKey: supabasePublishableKey,
      );
}
