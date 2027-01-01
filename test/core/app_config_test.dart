import 'package:flutter_test/flutter_test.dart';
import 'package:maydan_quiz/core/app_config.dart';

void main() {
  group('AppConfig project safety', () {
    test('blocks the legacy Game-scodo Supabase project', () {
      expect(
        AppConfig.isLegacyProductionProject(
          'https://culfutvnfyouaibyphtu.supabase.co',
        ),
        isTrue,
      );
    });

    test('allows a separate development project only when explicitly enabled', () {
      expect(
        AppConfig.isSafeCloudConfiguration(
          environment: 'development',
          explicitlyEnabled: true,
          url: 'https://maydan-dev.supabase.co',
          publishableKey: 'sb_publishable_test_value',
        ),
        isTrue,
      );
      expect(
        AppConfig.isSafeCloudConfiguration(
          environment: 'development',
          explicitlyEnabled: false,
          url: 'https://maydan-dev.supabase.co',
          publishableKey: 'sb_publishable_test_value',
        ),
        isFalse,
      );
    });

    test('allows production only with an explicit non-legacy project', () {
      expect(
        AppConfig.isSafeCloudConfiguration(
          environment: 'production',
          explicitlyEnabled: true,
          url: 'https://maydan-prod.supabase.co',
          publishableKey: 'sb_publishable_production_value',
        ),
        isTrue,
      );
      expect(
        AppConfig.isSafeCloudConfiguration(
          environment: 'production',
          explicitlyEnabled: false,
          url: 'https://maydan-prod.supabase.co',
          publishableKey: 'sb_publishable_production_value',
        ),
        isFalse,
      );
    });

    test('rejects preview mode even with valid public credentials', () {
      expect(
        AppConfig.isSafeCloudConfiguration(
          environment: 'preview',
          explicitlyEnabled: true,
          url: 'https://maydan-preview.supabase.co',
          publishableKey: 'sb_publishable_test_value',
        ),
        isFalse,
      );
    });

    test('rejects the legacy project even if cloud is explicitly enabled', () {
      expect(
        AppConfig.isSafeCloudConfiguration(
          environment: 'production',
          explicitlyEnabled: true,
          url: 'https://culfutvnfyouaibyphtu.supabase.co',
          publishableKey: 'sb_publishable_test_value',
        ),
        isFalse,
      );
    });

    test('rejects non-HTTPS URLs and non-publishable keys', () {
      expect(
        AppConfig.isSafeCloudConfiguration(
          environment: 'development',
          explicitlyEnabled: true,
          url: 'http://maydan-dev.supabase.co',
          publishableKey: 'sb_publishable_test_value',
        ),
        isFalse,
      );
      expect(
        AppConfig.isSafeCloudConfiguration(
          environment: 'development',
          explicitlyEnabled: true,
          url: 'https://maydan-dev.supabase.co',
          publishableKey: 'service_role_not_allowed',
        ),
        isFalse,
      );
    });
  });
}
