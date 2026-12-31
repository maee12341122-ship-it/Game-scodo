import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:go_router/go_router.dart';

import '../../../core/settings/app_settings_controller.dart';

class SettingsPage extends StatelessWidget {
  const SettingsPage({required this.settings, super.key});

  final AppSettingsController settings;

  bool get _isArabic => settings.locale.languageCode == 'ar';

  String _themeLabel(ThemeMode mode) => switch (mode) {
        ThemeMode.system => _isArabic ? 'حسب إعدادات الجهاز' : 'System default',
        ThemeMode.light => _isArabic ? 'فاتح' : 'Light',
        ThemeMode.dark => _isArabic ? 'داكن' : 'Dark',
      };

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: settings,
      builder: (context, _) {
        final isArabic = _isArabic;
        return Directionality(
          textDirection: isArabic ? TextDirection.rtl : TextDirection.ltr,
          child: Scaffold(
            appBar: AppBar(
              title: Text(isArabic ? 'الإعدادات' : 'Settings'),
            ),
            body: ListView(
              padding: const EdgeInsets.all(16),
              children: [
                Text(
                  isArabic ? 'اللغة' : 'Language',
                  style: Theme.of(context).textTheme.titleLarge,
                ),
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(12),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(isArabic ? 'لغة التطبيق' : 'App language'),
                        const SizedBox(height: 10),
                        SegmentedButton<String>(
                          segments: const [
                            ButtonSegment(
                              value: 'ar',
                              label: Text('العربية'),
                            ),
                            ButtonSegment(
                              value: 'en',
                              label: Text('English'),
                            ),
                          ],
                          selected: <String>{settings.locale.languageCode},
                          onSelectionChanged: (selection) {
                            if (selection.isNotEmpty) {
                              unawaited(
                                settings.setLocale(Locale(selection.first)),
                              );
                            }
                          },
                        ),
                        const SizedBox(height: 6),
                        Text(
                          isArabic
                              ? 'يُحفظ اختيار اللغة على هذا الجهاز.'
                              : 'Your language choice is saved on this device.',
                          style: Theme.of(context).textTheme.bodySmall,
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 20),
                Text(
                  isArabic ? 'المظهر' : 'Appearance',
                  style: Theme.of(context).textTheme.titleLarge,
                ),
                const SizedBox(height: 8),
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(12),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(isArabic ? 'نمط العرض' : 'Theme'),
                        const SizedBox(height: 10),
                        SegmentedButton<ThemeMode>(
                          segments: [
                            ButtonSegment(
                              value: ThemeMode.system,
                              icon: const Icon(Icons.brightness_auto),
                              label: Text(isArabic ? 'تلقائي' : 'System'),
                            ),
                            ButtonSegment(
                              value: ThemeMode.light,
                              icon: const Icon(Icons.light_mode_outlined),
                              label: Text(isArabic ? 'فاتح' : 'Light'),
                            ),
                            ButtonSegment(
                              value: ThemeMode.dark,
                              icon: const Icon(Icons.dark_mode_outlined),
                              label: Text(isArabic ? 'داكن' : 'Dark'),
                            ),
                          ],
                          selected: <ThemeMode>{settings.themeMode},
                          onSelectionChanged: (selection) {
                            if (selection.isNotEmpty) {
                              unawaited(settings.setThemeMode(selection.first));
                            }
                          },
                        ),
                        const SizedBox(height: 8),
                        Text(
                          (isArabic ? 'الاختيار الحالي: ' : 'Current choice: ') +
                              _themeLabel(settings.themeMode),
                          style: Theme.of(context).textTheme.bodySmall,
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 20),
                Text(
                  isArabic ? 'إمكانية الوصول' : 'Accessibility',
                  style: Theme.of(context).textTheme.titleLarge,
                ),
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(12),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: Text(isArabic ? 'حجم النص' : 'Text size'),
                            ),
                            Text(
                              settings.textScale.toStringAsFixed(2) + '×',
                              style: Theme.of(context).textTheme.labelLarge,
                            ),
                          ],
                        ),
                        Slider(
                          value: settings.textScale,
                          min: 0.9,
                          max: 1.3,
                          divisions: 8,
                          label: (settings.textScale * 100).round().toString() + '%',
                          onChanged: (value) {
                            unawaited(settings.setTextScale(value));
                          },
                        ),
                        Text(
                          isArabic
                              ? 'يتم تطبيق الحجم على واجهات التطبيق وحفظه على هذا الجهاز.'
                              : 'Text size is applied across the app and saved on this device.',
                          style: Theme.of(context).textTheme.bodySmall,
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 20),
                Text(
                  isArabic ? 'الحساب والمزامنة' : 'Account & sync',
                  style: Theme.of(context).textTheme.titleLarge,
                ),
                Card(
                  child: Column(
                    children: [
                      ListTile(
                        leading: const Icon(Icons.cloud_sync_outlined),
                        title: Text(
                          isArabic ? 'مزامنة إعدادات المظهر' : 'Theme settings sync',
                        ),
                        subtitle: Text(settings.cloudSyncStatus),
                      ),
                      const Divider(height: 1),
                      ListTile(
                        leading: const Icon(Icons.pending_actions_outlined),
                        title: Text(
                          isArabic ? 'عمليات المزامنة المعلقة' : 'Pending sync operations',
                        ),
                        trailing: Text(
                          settings.pendingSyncOperations.toString(),
                          style: Theme.of(context).textTheme.titleMedium,
                        ),
                        onTap: () => context.go('/player'),
                      ),
                      const Divider(height: 1),
                      ListTile(
                        leading: const Icon(Icons.account_circle_outlined),
                        title: Text(
                          isArabic ? 'الحساب والملف الشخصي' : 'Account & profile',
                        ),
                        trailing: const Icon(Icons.chevron_left),
                        onTap: () => context.go('/account'),
                      ),
                      ListTile(
                        leading: const Icon(Icons.notifications_outlined),
                        title: Text(isArabic ? 'الإشعارات' : 'Notifications'),
                        trailing: const Icon(Icons.chevron_left),
                        onTap: () => context.go('/notifications'),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 12),
                Text(
                  isArabic
                      ? 'تعمل الإعدادات المحلية دون اتصال. تتم مزامنة نمط العرض مع حسابك عند توفر الاتصال.'
                      : 'Local preferences work offline. Theme mode syncs with your account when a connection is available.',
                  style: Theme.of(context).textTheme.bodySmall,
                  textAlign: TextAlign.center,
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}
