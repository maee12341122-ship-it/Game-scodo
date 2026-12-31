import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:go_router/go_router.dart';

import '../../../core/settings/app_settings_controller.dart';

class SettingsPage extends StatelessWidget {
  const SettingsPage({required this.settings, super.key});

  final AppSettingsController settings;

  String _themeLabel(ThemeMode mode) => switch (mode) {
        ThemeMode.system => 'حسب إعدادات الجهاز',
        ThemeMode.light => 'فاتح',
        ThemeMode.dark => 'داكن',
      };

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: settings,
      builder: (context, _) => Scaffold(
        appBar: AppBar(
          title: const Text('الإعدادات'),
        ),
        body: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            Text(
              'المظهر',
              style: Theme.of(context).textTheme.titleLarge,
            ),
            const SizedBox(height: 8),
            Card(
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text('نمط العرض'),
                    const SizedBox(height: 10),
                    SegmentedButton<ThemeMode>(
                      segments: const [
                        ButtonSegment(
                          value: ThemeMode.system,
                          icon: Icon(Icons.brightness_auto),
                          label: Text('تلقائي'),
                        ),
                        ButtonSegment(
                          value: ThemeMode.light,
                          icon: Icon(Icons.light_mode_outlined),
                          label: Text('فاتح'),
                        ),
                        ButtonSegment(
                          value: ThemeMode.dark,
                          icon: Icon(Icons.dark_mode_outlined),
                          label: Text('داكن'),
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
                      'الاختيار الحالي: ${_themeLabel(settings.themeMode)}',
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 20),
            Text(
              'إمكانية الوصول',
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
                        const Expanded(child: Text('حجم النص')),
                        Text(
                          '${(settings.textScale * 100).round()}%',
                          style: Theme.of(context).textTheme.labelLarge,
                        ),
                      ],
                    ),
                    Slider(
                      value: settings.textScale,
                      min: 0.9,
                      max: 1.3,
                      divisions: 8,
                      label: '${(settings.textScale * 100).round()}%',
                      onChanged: (value) {
                        unawaited(settings.setTextScale(value));
                      },
                    ),
                    Text(
                      'يتم تطبيق الحجم على واجهات التطبيق وحفظه على هذا الجهاز.',
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 20),
            Text(
              'الحساب والمزامنة',
              style: Theme.of(context).textTheme.titleLarge,
            ),
            Card(
              child: Column(
                children: [
                  ListTile(
                    leading: const Icon(Icons.cloud_sync_outlined),
                    title: const Text('مزامنة إعدادات المظهر'),
                    subtitle: Text(settings.cloudSyncStatus),
                  ),
                  const Divider(height: 1),
                  ListTile(
                    leading: const Icon(Icons.pending_actions_outlined),
                    title: const Text('عمليات المزامنة المعلقة'),
                    trailing: Text(
                      settings.pendingSyncOperations.toString(),
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                    onTap: () => context.go('/player'),
                  ),
                  const Divider(height: 1),
                  ListTile(
                    leading: const Icon(Icons.account_circle_outlined),
                    title: const Text('الحساب والملف الشخصي'),
                    trailing: const Icon(Icons.chevron_left),
                    onTap: () => context.go('/account'),
                  ),
                  ListTile(
                    leading: const Icon(Icons.notifications_outlined),
                    title: const Text('الإشعارات'),
                    trailing: const Icon(Icons.chevron_left),
                    onTap: () => context.go('/notifications'),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),
            Text(
              'الإعدادات المحلية تعمل دون اتصال. تتم مزامنة نمط العرض مع حسابك عند توفر الاتصال. حجم النص يبقى محفوظاً على هذا الجهاز.',
              style: Theme.of(context).textTheme.bodySmall,
              textAlign: TextAlign.center,
            ),
          ],
        ),
      ),
    );
  }
}
