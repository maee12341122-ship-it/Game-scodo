class AppConfig {
  const AppConfig._();

  static const String supabaseUrl = String.fromEnvironment('SUPABASE_URL');
  static const String supabasePublishableKey =
      String.fromEnvironment('SUPABASE_PUBLISHABLE_KEY');
  static const String environment =
      String.fromEnvironment('APP_ENV', defaultValue: 'preview');
  static const bool cloudExplicitlyEnabled =
      bool.fromEnvironment('MAYDAN_ENABLE_CLOUD', defaultValue: false);

  static bool isLegacyProductionProject(String url) {
    final uri = Uri.tryParse(url);
    return uri != null &&
        uri.host.toLowerCase().startsWith('culfutvnfyouaibyphtu.');
  }

  static bool isSafeCloudConfiguration({
    required String environment,
    required bool explicitlyEnabled,
    required String url,
    required String publishableKey,
  }) {
    final uri = Uri.tryParse(url);
    final allowedEnvironment =
        environment == 'development' || environment == 'production';
    return allowedEnvironment &&
        explicitlyEnabled &&
        uri != null &&
        uri.scheme == 'https' &&
        uri.host.isNotEmpty &&
        publishableKey.startsWith('sb_publishable_') &&
        !isLegacyProductionProject(url);
  }

  static bool get hasSupabaseConfiguration => isSafeCloudConfiguration(
        environment: environment,
        explicitlyEnabled: cloudExplicitlyEnabled,
        url: supabaseUrl,
        publishableKey: supabasePublishableKey,
      );
}
