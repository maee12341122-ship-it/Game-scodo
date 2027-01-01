import 'package:flutter_test/flutter_test.dart';
import 'package:maydan_quiz/core/app_config.dart';

void main() {
  group('AppConfig project safety', () {
    const developmentUrl = 'https://maydan-dev.supabase.co';
    const productionUrl = 'https://maydan-prod.supabase.co';
    const publishableKey = 'sb_publishable_test_value';

    test('blocks the legacy Game-scodo Supabase project', () {
      expect(
        AppConfig.isLegacyProductionProject(
          'https://culfutvnfyouaibyphtu.supabase.co',
        ),
        isTrue,
      );
      expect(
        AppConfig.isSafeCloudConfiguration(
          environment: 'production',
          explicitlyEnabled: true,
          url: 'https://culfutvnfyouaibyphtu.supabase.co',
          publishableKey: publishableKey,
        ),
        isFalse,
      );
    });

    test('allows a separate development project only when explicitly enabled', () {
      expect(
        AppConfig.isSafeCloudConfiguration(
          environment: 'development',
          explicitlyEnabled: true,
          url: developmentUrl,
          publishableKey: publishableKey,
        ),
        isTrue,
      );
      expect(
        AppConfig.isSafeCloudConfiguration(
          environment: 'development',
          explicitlyEnabled: false,
          url: developmentUrl,
          publishableKey: publishableKey,
        ),
        isFalse,
      );
    });

    test('allows a separate production project only when explicitly enabled', () {
      expect(
        AppConfig.isSafeCloudConfiguration(
          environment: 'production',
          explicitlyEnabled: true,
          url: productionUrl,
          publishableKey: publishableKey,
        ),
        isTrue,
      );
      expect(
        AppConfig.isSafeCloudConfiguration(
          environment: 'production',
          explicitlyEnabled: false,
          url: productionUrl,
          publishableKey: publishableKey,
        ),
        isFalse,
      );
    });

    test('rejects preview and unknown environments even when cloud is enabled', () {
      for (final environment in ['preview', 'test', 'staging', 'unknown']) {
        expect(
          AppConfig.isSafeCloudConfiguration(
            environment: environment,
            explicitlyEnabled: true,
            url: productionUrl,
            publishableKey: publishableKey,
          ),
          isFalse,
          reason: environment,
        );
      }
    });

    test('rejects non-HTTPS URLs and non-publishable keys', () {
      expect(
        AppConfig.isSafeCloudConfiguration(
          environment: 'development',
          explicitlyEnabled: true,
          url: 'http://maydan-dev.supabase.co',
          publishableKey: publishableKey,
        ),
        isFalse,
      );
      expect(
        AppConfig.isSafeCloudConfiguration(
          environment: 'development',
          explicitlyEnabled: true,
          url: developmentUrl,
          publishableKey: 'service_role_not_allowed',
        ),
        isFalse,
      );
    });
  });
}
