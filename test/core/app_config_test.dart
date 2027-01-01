import 'package:flutter_test/flutter_test.dart';
import 'package:maydan_quiz/core/app_config.dart';

void main() {
  group('AppConfig project safety', () {
    const selectedProjectUrl =
        'https://culfutvnfyouaibyphtu.supabase.co';
    const anotherProjectUrl = 'https://unapproved-project.supabase.co';
    const publishableKey = 'sb_publishable_test_value';

    test('allows only the explicitly selected Game scode project', () {
      expect(AppConfig.isMaydanSupabaseProject(selectedProjectUrl), isTrue);
      expect(AppConfig.isMaydanSupabaseProject(anotherProjectUrl), isFalse);

      expect(
        AppConfig.isSafeCloudConfiguration(
          environment: 'production',
          explicitlyEnabled: true,
          url: selectedProjectUrl,
          publishableKey: publishableKey,
        ),
        isTrue,
      );
      expect(
        AppConfig.isSafeCloudConfiguration(
          environment: 'production',
          explicitlyEnabled: true,
          url: anotherProjectUrl,
          publishableKey: publishableKey,
        ),
        isFalse,
      );
    });

    test('allows the selected project only when cloud is explicitly enabled', () {
      for (final environment in ['development', 'production']) {
        expect(
          AppConfig.isSafeCloudConfiguration(
            environment: environment,
            explicitlyEnabled: true,
            url: selectedProjectUrl,
            publishableKey: publishableKey,
          ),
          isTrue,
        );
        expect(
          AppConfig.isSafeCloudConfiguration(
            environment: environment,
            explicitlyEnabled: false,
            url: selectedProjectUrl,
            publishableKey: publishableKey,
          ),
          isFalse,
        );
      }
    });

    test('rejects preview and unknown environments even when cloud is enabled', () {
      for (final environment in ['preview', 'test', 'staging', 'unknown']) {
        expect(
          AppConfig.isSafeCloudConfiguration(
            environment: environment,
            explicitlyEnabled: true,
            url: selectedProjectUrl,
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
          url: 'http://culfutvnfyouaibyphtu.supabase.co',
          publishableKey: publishableKey,
        ),
        isFalse,
      );
      expect(
        AppConfig.isSafeCloudConfiguration(
          environment: 'development',
          explicitlyEnabled: true,
          url: selectedProjectUrl,
          publishableKey: 'service_role_not_allowed',
        ),
        isFalse,
      );
    });
  });
}
