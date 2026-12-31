import 'dart:async';
import 'dart:convert';
import 'package:material_ui/material_ui.dart';
import 'package:go_router/go_router.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/bootstrap/app_bootstrap.dart';
import '../../../core/database/app_database.dart';
import '../../auth/data/local_guest_repository.dart';
import '../../tasks/data/local_task_claim_repository.dart';
import '../../achievements/data/local_achievement_claim_repository.dart';

class PlayerDashboardPage extends StatefulWidget {
  const PlayerDashboardPage({super.key});
  @override
  State<PlayerDashboardPage> createState() => _PlayerDashboardPageState();
}

class _PlayerDashboardPageState extends State<PlayerDashboardPage> {
  bool loading = true;
  bool busy = false;
  String? message;
  bool get signedIn => AppBootstrap.isSupabaseInitialized &&
      Supabase.instance.client.auth.currentUser != null;

  Map<String, dynamic> profile = {};
  Map<String, dynamic> wallet = {};
  Map<String, dynamic> stats = {};
  List<Map<String, dynamic>> tasks = [];
  List<Map<String, dynamic>> templates = [];
  List<Map<String, dynamic>> achievements = [];
  List<Map<String, dynamic>> achievementCatalog = [];
  List<Map<String, dynamic>> badges = [];
  List<Map<String, dynamic>> badgeCatalog = [];
  List<Map<String, dynamic>> localProgress = [];
  Set<String> pendingTaskClaims = <String>{};
  Set<String> pendingAchievementClaims = <String>{};
  Set<String> claimedAchievementIds = <String>{};

  int number(dynamic value) =>
      value is num ? value.toInt() : int.tryParse('$value') ?? 0;
  String valueOf(dynamic value, [String fallback = '—']) =>
      value == null || value.toString().isEmpty ? fallback : value.toString();

  @override
  void initState() {
    super.initState();
    unawaited(load());
  }

  Future<void> load() async {
    if (mounted) setState(() { loading = true; message = null; });
    try {
      if (!signedIn) {
        final guest =
            await LocalGuestRepository(AppBootstrap.database).getOrCreate();
        final progress =
            await AppBootstrap.database.select(AppBootstrap.database.localGameProgress).get();
        if (!mounted) return;
        setState(() {
          profile = {
            'display_name': guest.displayName,
            'player_level': guest.playerLevel,
            'experience': guest.experience,
            'local_coins': guest.localCoins,
          };
          pendingTaskClaims = <String>{};
          pendingAchievementClaims = <String>{};
          claimedAchievementIds = <String>{};
          localProgress = progress.map((row) => {
            'game_id': row.gameId,
            'current_stage_number': row.currentStageNumber,
            'completed_stages': row.completedStages,
            'total_stars': row.totalStars,
          }).toList();
          loading = false;
        });
        return;
      }

      final client = Supabase.instance.client;
      final uid = client.auth.currentUser!.id;
      await client.rpc<dynamic>('ensure_player_challenges');
      final result = await Future.wait<dynamic>([
        client.from('profiles').select().eq('id', uid).maybeSingle(),
        client.from('player_wallets').select().eq('user_id', uid).maybeSingle(),
        client.from('player_statistics').select().eq('user_id', uid).maybeSingle(),
        client.from('user_tasks').select().eq('user_id', uid)
            .order('start_at', ascending: false).limit(25),
        client.from('task_templates').select().eq('is_active', true),
        client.from('user_achievements').select().eq('user_id', uid),
        client.from('achievement_catalog').select().eq('is_active', true),
        client.from('user_badges').select().eq('user_id', uid),
        client.from('badge_catalog').select().eq('is_active', true),
        client.from('achievement_reward_claims').select('achievement_id')
            .eq('user_id', uid),
      ]);
      final pendingClaims = await LocalTaskClaimRepository(
        AppBootstrap.database,
      ).pendingClaimsForUser(uid);
      final pendingAchievements = await LocalAchievementClaimRepository(
        AppBootstrap.database,
      ).pendingClaimsForUser(uid);
      try {
        final cachePayload = jsonEncode(<String, Object?>{
          'profile': result[0] ?? <String, Object?>{},
          'wallet': result[1] ?? <String, Object?>{},
          'stats': result[2] ?? <String, Object?>{},
          'tasks': result[3] ?? <Object?>[],
          'templates': result[4] ?? <Object?>[],
          'achievements': result[5] ?? <Object?>[],
          'achievementCatalog': result[6] ?? <Object?>[],
          'badges': result[7] ?? <Object?>[],
          'badgeCatalog': result[8] ?? <Object?>[],
          'achievementClaims': result[9] ?? <Object?>[],
        });
        await AppBootstrap.database.into(
          AppBootstrap.database.localUserSettings,
        ).insertOnConflictUpdate(
          LocalUserSettingsCompanion.insert(
            settingKey: 'player_dashboard_cache:$uid',
            settingValue: cachePayload,
            updatedAt: DateTime.now().toUtc(),
          ),
        );
      } catch (error, stackTrace) {
        debugPrint('MIND ORBIT dashboard cache write deferred: $error\\n$stackTrace');
      }
      if (!mounted) return;
      setState(() {
        pendingTaskClaims = pendingClaims;
        pendingAchievementClaims = pendingAchievements;
        claimedAchievementIds = (result[9] as List)
            .map((row) => valueOf((row as Map)['achievement_id'], ''))
            .where((id) => id.isNotEmpty)
            .toSet();
        profile = Map<String, dynamic>.from(result[0] as Map? ?? {});
        wallet = Map<String, dynamic>.from(result[1] as Map? ?? {});
        stats = Map<String, dynamic>.from(result[2] as Map? ?? {});
        tasks = (result[3] as List)
            .map((row) => Map<String, dynamic>.from(row as Map)).toList();
        templates = (result[4] as List)
            .map((row) => Map<String, dynamic>.from(row as Map)).toList();
        achievements = (result[5] as List)
            .map((row) => Map<String, dynamic>.from(row as Map)).toList();
        achievementCatalog = (result[6] as List)
            .map((row) => Map<String, dynamic>.from(row as Map)).toList();
        badges = (result[7] as List)
            .map((row) => Map<String, dynamic>.from(row as Map)).toList();
        badgeCatalog = (result[8] as List)
            .map((row) => Map<String, dynamic>.from(row as Map)).toList();
        loading = false;
      });
    } catch (_) {
      if (signedIn) {
        try {
          final uid = Supabase.instance.client.auth.currentUser!.id;
          final cached = await (AppBootstrap.database.select(
            AppBootstrap.database.localUserSettings,
          )..where(
              (row) => row.settingKey.equals('player_dashboard_cache:$uid'),
            ))
              .getSingleOrNull();
          if (cached != null) {
            final data = jsonDecode(cached.settingValue) as Map<String, dynamic>;
            final pending = await LocalTaskClaimRepository(
              AppBootstrap.database,
            ).pendingClaimsForUser(uid);
            final pendingAchievements = await LocalAchievementClaimRepository(
              AppBootstrap.database,
            ).pendingClaimsForUser(uid);
            List<Map<String, dynamic>> rows(String key) =>
                (data[key] as List? ?? <Object?>[])
                    .map((row) => Map<String, dynamic>.from(row as Map))
                    .toList();
            if (!mounted) return;
            setState(() {
              profile = Map<String, dynamic>.from(
                data['profile'] as Map? ?? <String, dynamic>{},
              );
              wallet = Map<String, dynamic>.from(
                data['wallet'] as Map? ?? <String, dynamic>{},
              );
              stats = Map<String, dynamic>.from(
                data['stats'] as Map? ?? <String, dynamic>{},
              );
              tasks = rows('tasks');
              templates = rows('templates');
              achievements = rows('achievements');
              achievementCatalog = rows('achievementCatalog');
              badges = rows('badges');
              badgeCatalog = rows('badgeCatalog');
              pendingTaskClaims = pending;
              pendingAchievementClaims = pendingAchievements;
              claimedAchievementIds = rows('achievementClaims')
                  .map((row) => valueOf(row['achievement_id'], ''))
                  .where((id) => id.isNotEmpty)
                  .toSet();
              loading = false;
              message = 'تعذر الاتصال. نعرض آخر نسخة محفوظة؛ المكافآت لا تُعتمد قبل المزامنة.';
            });
            return;
          }
        } catch (_) {
          // Fall through to the normal offline/error state.
        }
      }
      if (mounted) setState(() {
        loading = false;
        message = 'تعذر تحميل الملف. تحقق من الاتصال ثم حدّث الصفحة.';
      });
    }
  }

  Map<String, dynamic>? findBy(List<Map<String, dynamic>> source,
      String key, String id) {
    for (final row in source) {
      if (row[key] == id) return row;
    }
    return null;
  }

  Future<void> claimTask(String taskId) async {
    if (!signedIn || busy) return;
    final task = findBy(tasks, 'user_task_id', taskId);
    if (task == null || task['status'] != 'completed') {
      setState(() => message = 'لا يمكن استلام هذه المهمة قبل اكتمالها.');
      return;
    }
    final taskTemplateId = valueOf(task['task_template_id'], '');
    if (taskTemplateId.isEmpty) {
      setState(() => message = 'تعذر تحديد تعريف المهمة.');
      return;
    }

    final userId = Supabase.instance.client.auth.currentUser!.id;
    setState(() { busy = true; message = null; });
    try {
      final queued = await LocalTaskClaimRepository(
        AppBootstrap.database,
      ).queueClaim(
        userId: userId,
        userTaskId: taskId,
        taskTemplateId: taskTemplateId,
      );
      await AppBootstrap.syncPending();
      final repository = LocalTaskClaimRepository(AppBootstrap.database);
      final pending = await repository.pendingClaimsForUser(userId);
      final claimStatus = await repository.claimStatusForUser(
        userId: userId,
        userTaskId: taskId,
      );

      if (claimStatus == 'verified') {
        await load();
        if (mounted) {
          setState(() {
            pendingTaskClaims = pending;
            message = 'أكد الخادم استلام المكافأة وتم تحديث الحساب.';
          });
        }
      } else if (claimStatus == 'rejected') {
        await load();
        if (mounted) {
          setState(() {
            pendingTaskClaims = pending;
            message = 'لم يعتمد الخادم استلام المكافأة. تحقق من حالة المهمة وحاول مجدداً.';
          });
        }
      } else if (claimStatus == 'local_only') {
        if (mounted) {
          setState(() {
            pendingTaskClaims = pending;
            message = 'الطلب مرتبط بحساب آخر؛ لم يتم صرف أي مكافأة لهذا الحساب.';
          });
        }
      } else if (mounted) {
        setState(() {
          pendingTaskClaims = pending;
          message = queued
              ? 'حُفظ طلب استلام المكافأة على الجهاز. سيُعتمَد عند عودة الاتصال.'
              : 'طلب استلام هذه المهمة موجود بالفعل وينتظر المزامنة.';
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          message = 'تعذر حفظ طلب المكافأة محلياً. لم يتغير رصيدك.';
        });
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }


  Future<void> signOut() async {
    if (!signedIn || busy) return;
    setState(() { busy = true; message = null; });
    try {
      await Supabase.instance.client.auth.signOut();
      if (!mounted) return;
      context.go('/account');
    } catch (_) {
      if (mounted) setState(() => message = 'تعذر تسجيل الخروج الآن.');
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> claimAchievement(String id) async {
    if (!signedIn || busy) return;
    final unlocked = findBy(achievements, 'achievement_id', id);
    if (unlocked == null || unlocked['unlocked_at'] == null) {
      if (mounted) setState(() => message = 'أكمل متطلبات الإنجاز قبل استلام مكافأته.');
      return;
    }

    final userId = Supabase.instance.client.auth.currentUser!.id;
    setState(() { busy = true; message = null; });
    try {
      final repository = LocalAchievementClaimRepository(AppBootstrap.database);
      final queued = await repository.queueClaim(
        userId: userId,
        achievementId: id,
      );
      await AppBootstrap.syncPending();
      final status = await repository.claimStatusForUser(
        userId: userId,
        achievementId: id,
      );
      final pending = await repository.pendingClaimsForUser(userId);

      if (status == 'synced') {
        await load();
        if (mounted) {
          setState(() {
            pendingAchievementClaims = pending;
            message = 'أكد الخادم استلام مكافأة الإنجاز.';
          });
        }
      } else if (status == 'rejected') {
        await load();
        if (mounted) {
          setState(() {
            pendingAchievementClaims = pending;
            message = 'لم يعتمد الخادم استلام مكافأة الإنجاز. تحقق من حالة الإنجاز.';
          });
        }
      } else if (status == 'local_only') {
        if (mounted) {
          setState(() {
            pendingAchievementClaims = pending;
            message = 'طلب المكافأة مرتبط بحساب آخر؛ لم يتم صرف أي شيء.';
          });
        }
      } else if (mounted) {
        setState(() {
          pendingAchievementClaims = pending;
          message = queued
              ? 'حُفظ طلب مكافأة الإنجاز وسيتم التحقق منه عند عودة الاتصال.'
              : 'طلب مكافأة هذا الإنجاز موجود بالفعل وينتظر المزامنة.';
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() => message = 'تعذر حفظ طلب المكافأة محلياً. لم يتغير رصيدك.');
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Widget stat(String title, String amount, IconData icon) => Card(
    child: Padding(
      padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 8),
      child: Column(children: [
        Icon(icon, color: Theme.of(context).colorScheme.primary),
        const SizedBox(height: 5),
        Text(amount, style: Theme.of(context).textTheme.titleLarge),
        Text(title, style: Theme.of(context).textTheme.labelSmall),
      ]),
    ),
  );

  Widget heading(String title) => Padding(
    padding: const EdgeInsets.only(top: 20, bottom: 8),
    child: Text(title, style: Theme.of(context).textTheme.titleLarge),
  );

  Widget taskCard(Map<String, dynamic> row) {
    final template = findBy(templates, 'task_template_id',
        valueOf(row['task_template_id'], ''));
    final target = number(row['target_value']);
    final current = number(row['current_value']);
    final completed = row['status'] == 'completed';
    final taskId = valueOf(row['user_task_id'], '');
    final pendingClaim = pendingTaskClaims.contains(taskId);
    final ratio = target <= 0 ? 0.0 : (current / target).clamp(0.0, 1.0).toDouble();
    final title = template == null
        ? 'مهمة اللاعب'
        : valueOf(template['title_ar'], valueOf(template['title_en']));
    final reward = template == null ? '' :
        '+' + number(template['reward_xp']).toString() + ' XP · +' +
        number(template['reward_coins']).toString() + ' عملة';

    return Card(child: Padding(
      padding: const EdgeInsets.all(12),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Expanded(child: Text(title,
              style: Theme.of(context).textTheme.titleMedium)),
          Text(current.toString() + ' / ' + target.toString()),
        ]),
        const SizedBox(height: 7),
        LinearProgressIndicator(value: ratio),
        const SizedBox(height: 7),
        Row(children: [
          Expanded(child: Text(reward,
              style: Theme.of(context).textTheme.labelSmall)),
          if (pendingClaim)
            Wrap(
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: 4,
              children: [
                const Chip(label: Text('بانتظار المزامنة')),
                TextButton.icon(
                  onPressed: busy ? null : () => claimTask(taskId),
                  icon: const Icon(Icons.sync, size: 18),
                  label: const Text('إعادة المحاولة'),
                ),
              ],
            )
          else if (completed)
            FilledButton.tonal(
              onPressed: busy ? null : () => claimTask(taskId),
              child: const Text('استلام'),
            )
          else if (row['status'] == 'claimed')
            const Chip(label: Text('تم الاستلام')),
        ]),
      ]),
    ));
  }

  Widget achievementCard(Map<String, dynamic> row) {
    final id = valueOf(row['achievement_id'], '');
    final definition = findBy(achievementCatalog, 'achievement_id', id);
    if (definition == null || definition['is_hidden'] == true) {
      return const SizedBox.shrink();
    }
    final target = number(definition['target_value']);
    final current = number(row['progress_value']);
    final unlocked = row['unlocked_at'] != null;
    final claimed = claimedAchievementIds.contains(id);
    final pendingClaim = pendingAchievementClaims.contains(id);
    final ratio = target <= 0 ? 0.0 : (current / target).clamp(0.0, 1.0).toDouble();
    final reward = '+' + number(definition['reward_xp']).toString() +
        ' XP · +' + number(definition['reward_coins']).toString() + ' عملة';

    return Card(child: ListTile(
      leading: Icon(unlocked ? Icons.workspace_premium : Icons.lock_outline),
      title: Text(valueOf(definition['title_ar'],
          valueOf(definition['title_en']))),
      subtitle: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(valueOf(definition['description_ar'], '')),
        const SizedBox(height: 5),
        LinearProgressIndicator(value: ratio),
        Text(current.toString() + ' / ' + target.toString() + ' · ' + reward),
      ]),
      trailing: !unlocked
          ? null
          : claimed
              ? const Chip(label: Text('تم الاستلام'))
              : pendingClaim
                  ? TextButton.icon(
                      onPressed: busy ? null : () => claimAchievement(id),
                      icon: const Icon(Icons.sync, size: 18),
                      label: const Text('إعادة المزامنة'),
                    )
                  : IconButton(
                      tooltip: 'استلام المكافأة',
                      onPressed: busy ? null : () => claimAchievement(id),
                      icon: const Icon(Icons.redeem),
                    ),
    ));
  }

  @override
  Widget build(BuildContext context) {
    final name = valueOf(profile['display_name'], 'لاعب');
    final level = number(profile['player_level']).clamp(1, 100);
    final experience = number(profile['experience']);
    final coins = number(wallet['available_balance']);
    final completedStages = signedIn
        ? number(stats['stages_completed'])
        : localProgress.fold<int>(
            0, (sum, row) => sum + number(row['completed_stages']));
    final unlocked = achievements.where((row) =>
        row['unlocked_at'] != null).length;

    return Scaffold(
      appBar: AppBar(
        title: const Text('ملفي'),
        actions: [
          IconButton(
            onPressed: () => context.go('/notifications'),
            icon: const Icon(Icons.notifications_outlined),
            tooltip: 'الإشعارات',
          ),
          IconButton(
            onPressed: loading ? null : () => unawaited(load()),
            icon: const Icon(Icons.refresh),
            tooltip: 'تحديث',
          ),
          if (signedIn)
            IconButton(
              onPressed: busy ? null : () => unawaited(signOut()),
              icon: const Icon(Icons.logout),
              tooltip: 'تسجيل الخروج',
            )
          else
            IconButton(
              onPressed: () => context.go('/account'),
              icon: const Icon(Icons.manage_accounts_outlined),
              tooltip: 'الحساب',
            ),
        ],
      ),
      body: loading
          ? const Center(child: CircularProgressIndicator())
          : RefreshIndicator(
              onRefresh: load,
              child: ListView(padding: const EdgeInsets.all(16), children: [
                Card(child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Row(children: [
                    const CircleAvatar(radius: 27,
                        child: Icon(Icons.person)),
                    const SizedBox(width: 12),
                    Expanded(child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(name,
                            style: Theme.of(context).textTheme.titleLarge),
                        Text(signedIn
                            ? '@' + valueOf(profile['username'])
                            : 'ضيف · حفظ محلي على هذا الجهاز'),
                        if (signedIn)
                          Text('رمز الصداقة: ' +
                              valueOf(profile['friend_code']),
                              style: Theme.of(context).textTheme.labelSmall),
                      ],
                    )),
                    Column(children: [
                      const Text('المستوى'),
                      Text(level.toString(),
                          style: Theme.of(context).textTheme.headlineMedium),
                    ]),
                  ]),
                )),
                if (message != null)
                  Card(
                    color: Theme.of(context).colorScheme.errorContainer,
                    child: Padding(
                      padding: const EdgeInsets.all(12),
                      child: Text(message!),
                    ),
                  ),
                GridView.count(
                  crossAxisCount: 3,
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  childAspectRatio: 1.25,
                  children: [
                    stat('الخبرة', experience.toString(), Icons.bolt),
                    stat('العملات', signedIn ? coins.toString() : number(profile['local_coins']).toString(),
                        Icons.toll),
                    stat('مراحل مكتملة', completedStages.toString(),
                        Icons.flag_outlined),
                  ],
                ),
                if (!signedIn)
                  Card(child: Padding(
                    padding: const EdgeInsets.all(14),
                    child: Column(children: [
                      const Text(
                        'تقدم الضيف محفوظ على هذا الجهاز. أنشئ حساباً لمزامنة نتائج المراحل والتحقق من المكافآت.',
                      ),
                      const SizedBox(height: 8),
                      FilledButton(
                        onPressed: () => context.go('/account'),
                        child: const Text('إنشاء حساب أو تسجيل الدخول'),
                      ),
                    ]),
                  )),
                if (signedIn) ...[
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      FilledButton.tonalIcon(
                        onPressed: () => context.go('/shop'),
                        icon: const Icon(Icons.storefront_outlined),
                        label: const Text('فتح المتجر'),
                      ),
                      FilledButton.tonalIcon(
                        onPressed: () => context.go('/social'),
                        icon: const Icon(Icons.people_outline),
                        label: const Text('الأصدقاء والتحديات'),
                      ),
                    ],
                  ),
                  heading('إحصاءات اللعب'),
                  GridView.count(
                    crossAxisCount: 2,
                    shrinkWrap: true,
                    physics: const NeverScrollableScrollPhysics(),
                    childAspectRatio: 2.2,
                    children: [
                      stat('الألعاب المجربة',
                          number(stats['games_played']).toString(),
                          Icons.extension),
                      stat('الانتصارات الموثقة',
                          number(stats['verified_wins']).toString(),
                          Icons.verified),
                      stat('الإنجازات المفتوحة', unlocked.toString(),
                          Icons.workspace_premium),
                      stat('وقت اللعب بالدقائق',
                          (number(stats['total_play_seconds']) ~/ 60)
                              .toString(),
                          Icons.timer_outlined),
                    ],
                  ),
                  heading('المهام اليومية والأسبوعية'),
                  if (tasks.isEmpty)
                    const Card(child: Padding(
                      padding: EdgeInsets.all(14),
                      child: Text('ستظهر المهام النشطة هنا.'),
                    )),
                  ...tasks.map(taskCard),
                  heading('الإنجازات'),
                  if (achievements.isEmpty)
                    const Card(child: Padding(
                      padding: EdgeInsets.all(14),
                      child: Text('لم تُسجل إنجازات لهذا الحساب بعد.'),
                    )),
                  ...achievements.map(achievementCard),
                  heading('الشارات المكتسبة'),
                  if (badges.isEmpty)
                    const Card(child: Padding(
                      padding: EdgeInsets.all(14),
                      child: Text('أكمل المراحل الموثقة لفتح أول شارة.'),
                    )),
                  ...badges.map((row) {
                    final definition = findBy(badgeCatalog, 'badge_id',
                        valueOf(row['badge_id'], ''));
                    if (definition == null) return const SizedBox.shrink();
                    return Card(child: ListTile(
                      leading: const Icon(Icons.military_tech),
                      title: Text(valueOf(definition['title_ar'],
                          valueOf(definition['title_en']))),
                      subtitle: Text(valueOf(
                          definition['description_ar'], '')),
                      trailing: Text(valueOf(definition['tier'])),
                    ));
                  }),
                ] else ...[
                  heading('التقدم المحلي'),
                  ...localProgress.map((row) => Card(child: ListTile(
                    leading: const Icon(Icons.extension_outlined),
                    title: Text(valueOf(row['game_id'])),
                    subtitle: Text('المرحلة التالية: ' +
                        number(row['current_stage_number']).toString()),
                    trailing: Text(number(row['completed_stages']).toString() +
                        ' مكتملة'),
                  ))),
                ],
                const SizedBox(height: 12),
                OutlinedButton.icon(
                  onPressed: () => context.go('/'),
                  icon: const Icon(Icons.grid_view),
                  label: const Text('العودة إلى مكتبة الألعاب'),
                ),
              ]),
            ),
    );
  }
}
