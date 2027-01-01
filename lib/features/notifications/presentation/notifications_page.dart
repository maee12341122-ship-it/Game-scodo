import 'dart:async';
import 'dart:convert';

import 'package:drift/drift.dart' show Value;
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/bootstrap/app_bootstrap.dart';
import '../../../core/database/app_database.dart';
import '../../games/presentation/game_text.dart';
import '../data/local_notification_read_repository.dart';

class NotificationsPage extends StatefulWidget {
  const NotificationsPage({super.key});

  @override
  State<NotificationsPage> createState() => _NotificationsPageState();
}

class _NotificationsPageState extends State<NotificationsPage> {
  bool loading = true;
  bool savingPreferences = false;
  String? message;
  List<Map<String, dynamic>> notifications = [];
  Map<String, String> pendingReadAt = <String, String>{};
  Map<String, dynamic> preferences = {
    'in_app_enabled': true,
    'friend_requests_enabled': true,
    'challenge_updates_enabled': true,
    'achievement_updates_enabled': true,
  };

  bool get signedIn => AppBootstrap.isSupabaseInitialized &&
      Supabase.instance.client.auth.currentUser != null;
  String get userId => Supabase.instance.client.auth.currentUser?.id ?? '';
  bool get isArabic => Localizations.localeOf(context).languageCode == 'ar';

  @override
  void initState() {
    super.initState();
    unawaited(load());
  }

  Future<void> load() async {
    if (mounted) setState(() { loading = true; message = null; });
    try {
      if (!signedIn) {
        final rows = await AppBootstrap.database
            .select(AppBootstrap.database.localNotifications)
            .get();
        if (!mounted) return;
        setState(() {
          notifications = rows.map((row) => <String, dynamic>{
            'notification_id': row.notificationId,
            'notification_type': row.notificationType,
            'title_ar': row.title,
            'title_en': row.title,
            'body_ar': row.body,
            'body_en': row.body,
            'read_at': row.isRead ? row.createdAt.toIso8601String() : null,
            'created_at': row.createdAt.toIso8601String(),
          }).toList()
            ..sort((a, b) => b['created_at'].toString().compareTo(a['created_at'].toString()));
          pendingReadAt = <String, String>{};
          loading = false;
        });
        return;
      }

      final client = Supabase.instance.client;
      final result = await Future.wait<dynamic>([
        client.from('in_app_notifications')
            .select('notification_id,notification_type,title_ar,title_en,body_ar,body_en,payload,read_at,created_at')
            .eq('user_id', userId)
            .order('created_at', ascending: false)
            .limit(100),
        client.from('notification_preferences')
            .select()
            .eq('user_id', userId)
            .maybeSingle(),
      ]);
      final remoteNotifications = (result[0] as List)
          .map((row) => Map<String, dynamic>.from(row as Map))
          .toList();
      final saved = result[1] as Map?;
      final savedPreferences = saved == null
          ? Map<String, dynamic>.from(preferences)
          : Map<String, dynamic>.from(saved);
      final pendingReads = await LocalNotificationReadRepository(
        AppBootstrap.database,
      ).pendingReadAtForUser(userId);
      for (final row in remoteNotifications) {
        final id = row['notification_id']?.toString() ?? '';
        final pendingReadAt = pendingReads[id];
        if (pendingReadAt != null &&
            (row['read_at'] == null ||
                pendingReadAt.compareTo(row['read_at'].toString()) > 0)) {
          row['read_at'] = pendingReadAt;
        }
      }
      try {
        await AppBootstrap.database.into(
          AppBootstrap.database.localUserSettings,
        ).insertOnConflictUpdate(
          LocalUserSettingsCompanion.insert(
            settingKey: 'notifications_cache:$userId',
            settingValue: jsonEncode(<String, Object?>{
              'notifications': remoteNotifications,
              'preferences': savedPreferences,
            }),
            updatedAt: DateTime.now().toUtc(),
          ),
        );
      } catch (error, stackTrace) {
        debugPrint('MIND ORBIT notification cache write deferred: $error\\n$stackTrace');
      }
      if (!mounted) return;
      setState(() {
        notifications = remoteNotifications;
        pendingReadAt = pendingReads;
        preferences = savedPreferences;
        loading = false;
      });
    } catch (_) {
      if (signedIn) {
        try {
          final cached = await (AppBootstrap.database.select(
            AppBootstrap.database.localUserSettings,
          )..where(
              (row) => row.settingKey.equals('notifications_cache:$userId'),
            ))
              .getSingleOrNull();
          if (cached != null) {
            final data = jsonDecode(cached.settingValue) as Map<String, dynamic>;
            final rows = (data['notifications'] as List? ?? <Object?>[])
                .map((row) => Map<String, dynamic>.from(row as Map))
                .toList();
            final savedPreferences = Map<String, dynamic>.from(
              data['preferences'] as Map? ?? preferences,
            );
            final pendingReads = await LocalNotificationReadRepository(
              AppBootstrap.database,
            ).pendingReadAtForUser(userId);
            for (final row in rows) {
              final id = row['notification_id']?.toString() ?? '';
              final pendingReadAt = pendingReads[id];
              if (pendingReadAt != null) row['read_at'] = pendingReadAt;
            }
            if (!mounted) return;
            setState(() {
              notifications = rows;
              pendingReadAt = pendingReads;
              preferences = savedPreferences;
              loading = false;
              message = gameText(context, 'تعذر الاتصال. نعرض آخر إشعارات محفوظة؛ تحديث القراءة سيُزامن عند عودة الاتصال.', 'Connection failed. Showing saved notifications; read updates will sync when you reconnect.');
            });
            return;
          }
        } catch (_) {
          // Fall through to the ordinary offline/error state.
        }
      }
      if (mounted) setState(() {
        loading = false;
        message = gameText(context, 'تعذر تحميل الإشعارات. تحقق من الاتصال وحاول مجدداً.', 'Could not load notifications. Check your connection and try again.');
      });
    }
  }

  int get unreadCount =>
      notifications.where((row) => row['read_at'] == null).length;

  String titleOf(Map<String, dynamic> row) =>
      (isArabic ? row['title_ar'] : row['title_en'])?.toString() ??
      row['title_ar']?.toString() ?? gameText(context, 'إشعار', 'Notification');

  String bodyOf(Map<String, dynamic> row) =>
      (isArabic ? row['body_ar'] : row['body_en'])?.toString() ??
      row['body_ar']?.toString() ?? '';

  Future<void> _persistNotificationCache() async {
    if (!signedIn) return;
    try {
      await AppBootstrap.database.into(
        AppBootstrap.database.localUserSettings,
      ).insertOnConflictUpdate(
        LocalUserSettingsCompanion.insert(
          settingKey: 'notifications_cache:$userId',
          settingValue: jsonEncode(<String, Object?>{
            'notifications': notifications,
            'preferences': preferences,
          }),
          updatedAt: DateTime.now().toUtc(),
        ),
      );
    } catch (error, stackTrace) {
      debugPrint('MIND ORBIT notification cache update deferred: $error\\n$stackTrace');
    }
  }

  Future<void> markRead(String id) async {
    if (id.isEmpty) return;
    final readAt = DateTime.now().toUtc().toIso8601String();
    try {
      if (signedIn) {
        await LocalNotificationReadRepository(AppBootstrap.database).queueRead(
          userId: userId,
          notificationId: id,
          readAt: readAt,
        );
      } else {
        await (AppBootstrap.database.update(AppBootstrap.database.localNotifications)
              ..where((row) => row.notificationId.equals(id)))
            .write(const LocalNotificationsCompanion(isRead: Value(true)));
      }
      if (!mounted) return;
      setState(() {
        if (signedIn) pendingReadAt[id] = readAt;
        final index = notifications.indexWhere(
            (row) => row['notification_id']?.toString() == id);
        if (index >= 0) {
          notifications[index] = <String, dynamic>{
            ...notifications[index],
            'read_at': readAt,
          };
        }
      });
      await _persistNotificationCache();
      if (signedIn) {
        await AppBootstrap.syncPending();
        final status = await LocalNotificationReadRepository(
          AppBootstrap.database,
        ).statusForUser(userId: userId, notificationId: id);
        if (status == 'synced') {
          if (mounted) setState(() => pendingReadAt.remove(id));
          await _persistNotificationCache();
        } else if (status == 'rejected' || status == 'local_only') {
          if (mounted) setState(() {
            pendingReadAt.remove(id);
            final index = notifications.indexWhere(
              (row) => row['notification_id']?.toString() == id,
            );
            if (index >= 0) {
              notifications[index] = <String, dynamic>{
                ...notifications[index],
                'read_at': null,
              };
            }
            message = gameText(context, 'لم يعتمد الخادم تحديث قراءة هذا الإشعار.', 'The server did not accept the read update for this notification.');
          });
          await _persistNotificationCache();
        } else if (status != 'synced' && mounted) {
          setState(() => message = gameText(context, 'تم حفظ القراءة محلياً وستُزامن عند عودة الاتصال.', 'Read status saved locally and will sync when you reconnect.'));
        }
      }
    } catch (_) {
      if (mounted) setState(() => message = gameText(context, 'تعذر حفظ حالة قراءة الإشعار.', 'Could not save the notification read status.'));
    }
  }

  Future<void> markAllRead() async {
    if (unreadCount == 0) return;
    final readAt = DateTime.now().toUtc().toIso8601String();
    final unreadIds = notifications
        .where((row) => row['read_at'] == null)
        .map((row) => row['notification_id']?.toString() ?? '')
        .where((id) => id.isNotEmpty)
        .toList();
    try {
      if (signedIn) {
        final repository = LocalNotificationReadRepository(
          AppBootstrap.database,
        );
        for (final id in unreadIds) {
          await repository.queueRead(
            userId: userId,
            notificationId: id,
            readAt: readAt,
          );
        }
      } else {
        await (AppBootstrap.database.update(AppBootstrap.database.localNotifications)
              ..where((row) => row.isRead.equals(false)))
            .write(const LocalNotificationsCompanion(isRead: Value(true)));
      }

      if (!mounted) return;
      setState(() {
        for (final row in notifications) {
          final id = row['notification_id']?.toString() ?? '';
          if (unreadIds.contains(id)) {
            row['read_at'] = readAt;
            if (signedIn) pendingReadAt[id] = readAt;
          }
        }
      });
      await _persistNotificationCache();

      final rejected = <String>{};
      if (signedIn) {
        await AppBootstrap.syncPending();
        final repository = LocalNotificationReadRepository(
          AppBootstrap.database,
        );
        for (final id in unreadIds) {
          final status = await repository.statusForUser(
            userId: userId,
            notificationId: id,
          );
          if (status == 'rejected' || status == 'local_only') {
            rejected.add(id);
          }
        }
      }

      final remainingPendingReads = signedIn
          ? await LocalNotificationReadRepository(
              AppBootstrap.database,
            ).pendingReadAtForUser(userId)
          : <String, String>{};
      if (!mounted) return;
      setState(() {
        pendingReadAt = remainingPendingReads;
        for (final row in notifications) {
          final id = row['notification_id']?.toString() ?? '';
          if (rejected.contains(id)) {
            row['read_at'] = null;
          }
        }
        if (signedIn && rejected.isNotEmpty) {
          message = gameText(context, 'تعذر اعتماد قراءة بعض الإشعارات من الخادم.', 'The server could not confirm that some notifications were read.');
        } else if (signedIn && pendingReadAt.isNotEmpty) {
          message = gameText(context, 'حُفظت حالة قراءة الإشعارات وسيتم تأكيدها عند المزامنة.', 'Notification read status saved and will be confirmed during sync.');
        } else if (signedIn) {
          message = gameText(context, 'تمت مزامنة حالة قراءة الإشعارات.', 'Notification read status synced.');
        }
      });
      await _persistNotificationCache();
    } catch (_) {
      if (mounted) setState(() => message = gameText(context, 'تعذر حفظ حالة قراءة الإشعارات.', 'Could not save notification read statuses.'));
    }
  }

  Future<void> retryPendingRead(String id) async {
    final readAt = pendingReadAt[id];
    if (!signedIn || readAt == null) return;
    try {
      final repository = LocalNotificationReadRepository(
        AppBootstrap.database,
      );
      await repository.queueRead(
        userId: userId,
        notificationId: id,
        readAt: readAt,
      );
      await AppBootstrap.syncPending();
      final status = await repository.statusForUser(
        userId: userId,
        notificationId: id,
      );
      if (!mounted) return;
      if (status == 'synced') {
        setState(() {
          pendingReadAt.remove(id);
          message = gameText(context, 'تمت مزامنة حالة قراءة الإشعار.', 'Notification read status synced.');
        });
        await _persistNotificationCache();
      } else if (status == 'rejected' || status == 'local_only') {
        setState(() {
          pendingReadAt.remove(id);
          final index = notifications.indexWhere(
            (row) => row['notification_id']?.toString() == id,
          );
          if (index >= 0) {
            notifications[index] = <String, dynamic>{
              ...notifications[index],
              'read_at': null,
            };
          }
          message = gameText(context, 'لم يتم اعتماد قراءة الإشعار من الخادم.', 'The server did not confirm that the notification was read.');
        });
        await _persistNotificationCache();
      } else {
        setState(() => message = gameText(context, 'لا يزال تحديث القراءة ينتظر الاتصال.', 'The read update is still waiting for a connection.'));
      }
    } catch (_) {
      if (mounted) {
        setState(() => message = gameText(context, 'تعذرت إعادة مزامنة حالة القراءة.', 'Could not retry syncing the read status.'));
      }
    }
  }

  Future<void> updatePreference(String key, bool value) async {
    if (!signedIn || savingPreferences) return;
    final before = Map<String, dynamic>.from(preferences);
    setState(() {
      savingPreferences = true;
      preferences[key] = value;
    });
    try {
      await Supabase.instance.client.from('notification_preferences').upsert(
        <String, Object?>{
          'user_id': userId,
          'in_app_enabled': preferences['in_app_enabled'] ?? true,
          'friend_requests_enabled': preferences['friend_requests_enabled'] ?? true,
          'challenge_updates_enabled': preferences['challenge_updates_enabled'] ?? true,
          'achievement_updates_enabled': preferences['achievement_updates_enabled'] ?? true,
        },
        onConflict: 'user_id',
      );
    } catch (_) {
      if (mounted) setState(() {
        preferences = before;
        message = gameText(context, 'تعذر حفظ إعدادات الإشعارات.', 'Could not save notification preferences.');
      });
    } finally {
      if (mounted) setState(() => savingPreferences = false);
    }
  }

  IconData iconFor(String type) {
    if (type.contains('friend')) return Icons.people_outline;
    if (type.contains('challenge')) return Icons.emoji_events_outlined;
    if (type.contains('achievement')) return Icons.workspace_premium_outlined;
    if (type.contains('reward')) return Icons.card_giftcard_outlined;
    return Icons.notifications_none;
  }

  String formatTime(dynamic value) {
    final date = DateTime.tryParse(value?.toString() ?? '')?.toLocal();
    if (date == null) return '';
    final year = date.year.toString().padLeft(4, '0');
    final month = date.month.toString().padLeft(2, '0');
    final day = date.day.toString().padLeft(2, '0');
    final hour = date.hour.toString().padLeft(2, '0');
    final minute = date.minute.toString().padLeft(2, '0');
    return year + '-' + month + '-' + day + '  ' + hour + ':' + minute;
  }

  Widget notificationCard(Map<String, dynamic> row) {
    final id = row['notification_id']?.toString() ?? '';
    final read = row['read_at'] != null;
    final type = row['notification_type']?.toString() ?? '';
    final time = formatTime(row['created_at']);

    return Card(
      child: InkWell(
        onTap: read ? null : () => unawaited(markRead(id)),
        borderRadius: BorderRadius.circular(12),
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              CircleAvatar(
                backgroundColor: read
                    ? Theme.of(context).colorScheme.surfaceContainerHighest
                    : Theme.of(context).colorScheme.primaryContainer,
                child: Icon(iconFor(type)),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(titleOf(row),
                        style: Theme.of(context).textTheme.titleMedium?.copyWith(
                          fontWeight: read ? FontWeight.normal : FontWeight.bold,
                        )),
                    if (bodyOf(row).isNotEmpty) ...[
                      const SizedBox(height: 4),
                      Text(bodyOf(row)),
                    ],
                    if (time.isNotEmpty) ...[
                      const SizedBox(height: 6),
                      Text(time, style: Theme.of(context).textTheme.labelSmall),
                    ],
                  ],
                ),
              ),
              if (pendingReadAt.containsKey(id))
                IconButton(
                  tooltip: gameText(context, 'إعادة مزامنة القراءة', 'Retry read sync'),
                  onPressed: () => unawaited(retryPendingRead(id)),
                  icon: const Icon(Icons.sync),
                )
              else if (!read)
                IconButton(
                  tooltip: gameText(context, 'تحديد كمقروء', 'Mark as read'),
                  onPressed: () => unawaited(markRead(id)),
                  icon: const Icon(Icons.mark_email_read_outlined),
                ),
            ],
          ),
        ),
      ),
    );
  }

  Widget preferenceSwitch(String key, String label) => SwitchListTile(
    contentPadding: EdgeInsets.zero,
    value: preferences[key] == true,
    onChanged: savingPreferences ? null : (value) => updatePreference(key, value),
    title: Text(label),
  );

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: Text(gameText(context, 'الإشعارات', 'Notifications')),
      actions: [
        if (unreadCount > 0)
          TextButton(
            onPressed: () => unawaited(markAllRead()),
            child: Text(gameText(context, 'قراءة الكل', 'Mark all as read')),
          ),
        IconButton(
          onPressed: loading ? null : () => unawaited(load()),
          icon: const Icon(Icons.refresh),
          tooltip: gameText(context, 'تحديث', 'Refresh'),
        ),
      ],
    ),
    body: loading
        ? const Center(child: CircularProgressIndicator())
        : RefreshIndicator(
            onRefresh: load,
            child: ListView(
              padding: const EdgeInsets.all(16),
              children: [
                if (message != null)
                  Card(
                    color: Theme.of(context).colorScheme.errorContainer,
                    child: Padding(
                      padding: const EdgeInsets.all(12),
                      child: Text(message!),
                    ),
                  ),
                if (signedIn) ...[
                  Text(gameText(context, 'تفضيلات الإشعارات', 'Notification preferences'),
                      style: Theme.of(context).textTheme.titleLarge),
                  preferenceSwitch('in_app_enabled', gameText(context, 'إشعارات داخل التطبيق', 'In-app notifications')),
                  preferenceSwitch('friend_requests_enabled', gameText(context, 'طلبات الصداقة', 'Friend requests')),
                  preferenceSwitch('challenge_updates_enabled', gameText(context, 'تحديثات التحديات', 'Challenge updates')),
                  preferenceSwitch('achievement_updates_enabled', gameText(context, 'الإنجازات والمكافآت', 'Achievements and rewards')),
                  const Divider(height: 24),
                ],
                Row(
                  children: [
                    Expanded(
                      child: Text(gameText(context, 'الوارد', 'Inbox'),
                          style: Theme.of(context).textTheme.titleLarge),
                    ),
                    Text(gameText(context, '$unreadCount غير مقروء', '$unreadCount unread')),
                  ],
                ),
                const SizedBox(height: 8),
                if (notifications.isEmpty)
                  Card(
                    child: Padding(
                      padding: const EdgeInsets.all(18),
                      child: Text(gameText(context, 'لا توجد إشعارات حالياً.', 'There are no notifications right now.')),
                    ),
                  )
                else
                  ...notifications.map(notificationCard),
                const SizedBox(height: 12),
                OutlinedButton(
                  onPressed: () => context.go('/player'),
                  child: Text(gameText(context, 'العودة إلى ملف اللاعب', 'Back to player profile')),
                ),
              ],
            ),
          ),
  );
}
