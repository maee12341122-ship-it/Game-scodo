import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:go_router/go_router.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../core/maydan_theme.dart';
import 'quiz_local_store.dart';
import 'question_bank.dart';
import 'quiz_models.dart';

class ProfilePage extends StatefulWidget {
  const ProfilePage({required this.cloudReady, super.key});
  final bool cloudReady;

  @override
  State<ProfilePage> createState() => _ProfilePageState();
}

class _ProfilePageState extends State<ProfilePage> {
  late Future<PlayerStats> _statsFuture;
  late Future<List<Map<String, dynamic>>> _historyFuture;
  late Future<List<Map<String, dynamic>>> _badgesFuture;
  late Future<List<Map<String, dynamic>>> _notificationsFuture;
  StreamSubscription<AuthState>? _authSubscription;

  bool get _signedIn =>
      widget.cloudReady && Supabase.instance.client.auth.currentUser != null;

  @override
  void initState() {
    super.initState();
    _statsFuture = _loadStats();
    _historyFuture = _loadHistory();
    _badgesFuture = _loadOfficialBadges();
    _notificationsFuture = _loadNotifications();
    if (widget.cloudReady) {
      _authSubscription = Supabase.instance.client.auth.onAuthStateChange.listen(
        (_) {
          if (mounted) {
            unawaited(_refreshStats());
            unawaited(_refreshHistory());
            unawaited(_refreshBadges());
            unawaited(_refreshNotifications());
          }
        },
      );
    }
  }

  @override
  void dispose() {
    _authSubscription?.cancel();
    super.dispose();
  }

  Future<PlayerStats> _loadStats() async {
    final user = _signedIn ? Supabase.instance.client.auth.currentUser : null;
    if (user == null) return appLocalStore.loadStats();

    final client = Supabase.instance.client;
    final profile = await client
        .from('quiz_player_profiles')
        .select('display_name')
        .eq('user_id', user.id)
        .maybeSingle();
    final totals = await client
        .from('quiz_player_stats')
        .select('total_xp,total_quizzes,total_answers,correct_answers')
        .eq('user_id', user.id)
        .maybeSingle();
    final best = await client
        .from('quiz_sessions')
        .select('score')
        .eq('user_id', user.id)
        .eq('status', 'completed')
        .order('score', ascending: false)
        .limit(1)
        .maybeSingle();

    return PlayerStats(
      displayName: profile?['display_name'] as String? ??
          user.userMetadata?['display_name'] as String? ??
          'لاعب ميدان',
      totalQuizzes: (totals?['total_quizzes'] as num?)?.toInt() ?? 0,
      totalCorrect: (totals?['correct_answers'] as num?)?.toInt() ?? 0,
      totalQuestions: (totals?['total_answers'] as num?)?.toInt() ?? 0,
      totalXp: (totals?['total_xp'] as num?)?.toInt() ?? 0,
      bestScore: (best?['score'] as num?)?.toInt() ?? 0,
    );
  }

  Future<List<Map<String, dynamic>>> _loadHistory() async {
    final user = _signedIn ? Supabase.instance.client.auth.currentUser : null;
    if (user == null) {
      final local = await appLocalStore.loadRecentResults();
      return local
          .map((entry) => Map<String, dynamic>.from(entry))
          .toList(growable: false);
    }

    final rows = await Supabase.instance.client
        .from('quiz_sessions')
        .select('session_id,category_id,mode,score,correct_count,question_count,completed_at')
        .eq('user_id', user.id)
        .eq('status', 'completed')
        .order('completed_at', ascending: false)
        .limit(10);
    return rows
        .map((row) => Map<String, dynamic>.from(row))
        .toList(growable: false);
  }

  Future<void> _refreshStats() async {
    setState(() => _statsFuture = _loadStats());
  }

  Future<void> _refreshHistory() async {
    setState(() => _historyFuture = _loadHistory());
  }


  Future<List<Map<String, dynamic>>> _loadOfficialBadges() async {
    final user = _signedIn ? Supabase.instance.client.auth.currentUser : null;
    if (user == null) return const <Map<String, dynamic>>[];
    final client = Supabase.instance.client;
    final catalog = await client
        .from('quiz_badge_catalog')
        .select('badge_code,title_ar,description_ar,tier,icon_key,sort_order')
        .eq('is_active', true)
        .order('sort_order');
    final unlockedRows = await client
        .from('quiz_player_badges')
        .select('badge_code,unlocked_at')
        .eq('user_id', user.id);
    final unlocked = <String, Map<String, dynamic>>{
      for (final row in unlockedRows)
        row['badge_code'].toString(): Map<String, dynamic>.from(row),
    };
    return catalog.map((row) {
      final item = Map<String, dynamic>.from(row);
      final award = unlocked[item['badge_code']?.toString() ?? ''];
      item['unlocked'] = award != null;
      item['unlocked_at'] = award?['unlocked_at'];
      return item;
    }).toList(growable: false);
  }

  Future<List<Map<String, dynamic>>> _loadNotifications() async {
    final user = _signedIn ? Supabase.instance.client.auth.currentUser : null;
    if (user == null) return const <Map<String, dynamic>>[];
    final rows = await Supabase.instance.client
        .from('quiz_in_app_notifications')
        .select('notification_id,notification_type,title_ar,body_ar,created_at,read_at')
        .eq('user_id', user.id)
        .order('created_at', ascending: false)
        .limit(5);
    return rows.map((row) => Map<String, dynamic>.from(row)).toList(growable: false);
  }

  Future<void> _refreshBadges() async {
    if (!mounted) return;
    setState(() => _badgesFuture = _loadOfficialBadges());
  }

  Future<void> _refreshNotifications() async {
    if (!mounted) return;
    setState(() => _notificationsFuture = _loadNotifications());
  }

  Future<void> _markNotificationRead(String id) async {
    try {
      await Supabase.instance.client.rpc<dynamic>(
        'mark_quiz_notification_read',
        params: <String, dynamic>{'p_notification_id': id},
      );
      await _refreshNotifications();
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('تعذر تحديث حالة الإشعار. حاول مرة أخرى.')),
      );
    }
  }

  IconData _badgeIcon(String? key) => switch (key) {
        'flag' => Icons.flag_rounded,
        'stars' => Icons.stars_rounded,
        'trophy' => Icons.emoji_events_rounded,
        'target' => Icons.track_changes_rounded,
        'compass' => Icons.explore_rounded,
        'calendar' => Icons.calendar_month_rounded,
        'check-circle' => Icons.check_circle_rounded,
        'medal' => Icons.workspace_premium_rounded,
        'users' => Icons.groups_rounded,
        'crown' => Icons.workspace_premium_rounded,
        'bolt' => Icons.bolt_rounded,
        _ => Icons.emoji_events_rounded,
      };

  String _badgeTierLabel(String? tier) => switch (tier) {
        'bronze' => 'برونزي',
        'silver' => 'فضي',
        'gold' => 'ذهبي',
        'diamond' => 'ماسي',
        _ => 'شارة',
      };

  Widget _officialBadgesSection() {
    return FutureBuilder<List<Map<String, dynamic>>>(
      future: _badgesFuture,
      builder: (context, snapshot) {
        final badges = snapshot.data ?? const <Map<String, dynamic>>[];
        final unlocked = badges.where((item) => item['unlocked'] == true).length;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text('أوسمة الحساب المعتمدة', style: Theme.of(context).textTheme.titleLarge),
                ),
                IconButton(
                  tooltip: 'تحديث الأوسمة',
                  onPressed: _refreshBadges,
                  icon: const Icon(Icons.refresh_rounded),
                ),
              ],
            ),
            if (snapshot.connectionState == ConnectionState.waiting && !snapshot.hasData)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 18),
                child: Center(child: CircularProgressIndicator()),
              )
            else if (snapshot.hasError)
              const _HistoryMessage(
                icon: Icons.cloud_off_rounded,
                message: 'تعذر تحميل الأوسمة المعتمدة. لم نستبدلها بإنجازات محلية.',
              )
            else if (badges.isEmpty)
              const _HistoryMessage(
                icon: Icons.emoji_events_outlined,
                message: 'لا توجد أوسمة منشورة حالياً.',
              )
            else ...[
              Text(
                '$unlocked من ${badges.length} أوسمة مكتسبة',
                style: Theme.of(context).textTheme.bodySmall,
              ),
              const SizedBox(height: 11),
              GridView.builder(
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                itemCount: badges.length,
                gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: 2,
                  crossAxisSpacing: 9,
                  mainAxisSpacing: 9,
                  childAspectRatio: 1.65,
                ),
                itemBuilder: (context, index) {
                  final badge = badges[index];
                  final isUnlocked = badge['unlocked'] == true;
                  final foreground = isUnlocked ? MaydanColors.ink : MaydanColors.muted;
                  final tier = badge['tier']?.toString();
                  return Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: isUnlocked ? Colors.white : const Color(0xFFF1F2F5),
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(
                        color: isUnlocked ? MaydanColors.yellow : MaydanColors.line,
                      ),
                    ),
                    child: Row(
                      children: [
                        Icon(
                          isUnlocked ? _badgeIcon(badge['icon_key']?.toString()) : Icons.lock_outline_rounded,
                          color: foreground,
                          size: 24,
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                badge['title_ar']?.toString() ?? 'وسام',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(color: foreground, fontSize: 11, fontWeight: FontWeight.w900),
                              ),
                              const SizedBox(height: 3),
                              Text(
                                badge['description_ar']?.toString() ?? '',
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(color: foreground, fontSize: 9, height: 1.25),
                              ),
                              const SizedBox(height: 4),
                              Text(
                                isUnlocked ? 'مكتسب' : _badgeTierLabel(tier),
                                style: TextStyle(
                                  color: isUnlocked ? MaydanColors.success : MaydanColors.muted,
                                  fontSize: 9,
                                  fontWeight: FontWeight.w900,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  );
                },
              ),
            ],
          ],
        );
      },
    );
  }

  Widget _notificationSection() {
    return FutureBuilder<List<Map<String, dynamic>>>(
      future: _notificationsFuture,
      builder: (context, snapshot) {
        final notifications = snapshot.data ?? const <Map<String, dynamic>>[];
        if (snapshot.hasError) {
          return const _HistoryMessage(
            icon: Icons.notifications_off_outlined,
            message: 'تعذر تحميل الإشعارات داخل التطبيق.',
          );
        }
        if (notifications.isEmpty) {
          if (snapshot.connectionState == ConnectionState.waiting) {
            return const Padding(
              padding: EdgeInsets.symmetric(vertical: 12),
              child: Center(child: CircularProgressIndicator()),
            );
          }
          return const SizedBox.shrink();
        }
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('آخر الإشعارات', style: Theme.of(context).textTheme.titleLarge),
            const SizedBox(height: 9),
            ...notifications.map((item) {
              final id = item['notification_id']?.toString() ?? '';
              final read = item['read_at'] != null;
              return Container(
                margin: const EdgeInsets.only(bottom: 8),
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(15),
                  border: Border.all(color: MaydanColors.line),
                ),
                child: Row(
                  children: [
                    Icon(
                      read ? Icons.notifications_none_rounded : Icons.notifications_active_rounded,
                      color: read ? MaydanColors.muted : MaydanColors.blue,
                    ),
                    const SizedBox(width: 9),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            item['title_ar']?.toString() ?? '',
                            style: const TextStyle(color: MaydanColors.ink, fontWeight: FontWeight.w900, fontSize: 12),
                          ),
                          const SizedBox(height: 3),
                          Text(
                            item['body_ar']?.toString() ?? '',
                            style: const TextStyle(color: MaydanColors.muted, fontSize: 10, height: 1.35),
                          ),
                        ],
                      ),
                    ),
                    if (!read)
                      IconButton(
                        tooltip: 'تحديد كمقروء',
                        onPressed: id.isEmpty ? null : () => _markNotificationRead(id),
                        icon: const Icon(Icons.done_rounded),
                      ),
                  ],
                ),
              );
            }),
          ],
        );
      },
    );
  }

  String _historyDate(Map<String, dynamic> entry) {
    final raw = entry['completed_at'] ?? entry['completedAt'];
    final parsed = DateTime.tryParse(raw?.toString() ?? '');
    if (parsed == null) return 'التاريخ غير متاح';
    final date = parsed.toLocal();
    String twoDigits(int value) => value.toString().padLeft(2, '0');
    return '${twoDigits(date.day)}/${twoDigits(date.month)}/${date.year}';
  }

  Widget _recentHistorySection() {
    return FutureBuilder<List<Map<String, dynamic>>>(
      future: _historyFuture,
      builder: (context, snapshot) {
        final entries = snapshot.data ?? const <Map<String, dynamic>>[];
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    'آخر الجولات',
                    style: Theme.of(context).textTheme.titleLarge,
                  ),
                ),
                IconButton(
                  tooltip: 'تحديث السجل',
                  onPressed: _refreshHistory,
                  icon: const Icon(Icons.refresh_rounded),
                ),
              ],
            ),
            const SizedBox(height: 8),
            if (snapshot.connectionState == ConnectionState.waiting &&
                !snapshot.hasData)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 18),
                child: Center(child: CircularProgressIndicator()),
              )
            else if (snapshot.hasError)
              const _HistoryMessage(
                icon: Icons.cloud_off_rounded,
                message: 'تعذر تحميل سجل الجولات الآن.',
              )
            else if (entries.isEmpty)
              const _HistoryMessage(
                icon: Icons.history_rounded,
                message: 'لم تكمل أي جولة بعد. أول نتيجة ستظهر هنا.',
              )
            else
              ...entries.take(10).map((entry) {
                final categoryId = (entry['category_id'] ??
                        entry['categoryId'] ??
                        'culture')
                    .toString();
                final mode = entry['mode']?.toString();
                final title = mode == 'daily'
                    ? 'تحدي اليوم'
                    : mode == 'tournament'
                        ? 'بطولة مِيدان'
                        : QuizQuestionBank.categoryById(categoryId).title;
                final score = (entry['score'] as num?)?.toInt() ?? 0;
                final correct = ((entry['correct_count'] ?? entry['correct'] ?? 0) as num).toInt();
                final total = ((entry['question_count'] ?? entry['total'] ?? 0) as num).toInt();
                return Container(
                  margin: const EdgeInsets.only(bottom: 8),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 12,
                  ),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(color: MaydanColors.line),
                  ),
                  child: Row(
                    children: [
                      Container(
                        width: 39,
                        height: 39,
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          color: MaydanColors.blue.withValues(alpha: 0.10),
                          borderRadius: BorderRadius.circular(13),
                        ),
                        child: const Icon(
                          Icons.quiz_rounded,
                          color: MaydanColors.blue,
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              title,
                              style: const TextStyle(
                                color: MaydanColors.ink,
                                fontWeight: FontWeight.w900,
                              ),
                            ),
                            const SizedBox(height: 3),
                            Text(
                              _historyDate(entry) +
                                  ' · ${correct}/${total} صحيحة',
                              style: const TextStyle(
                                color: MaydanColors.muted,
                                fontSize: 10,
                              ),
                            ),
                          ],
                        ),
                      ),
                      Text(
                        score.toString(),
                        style: const TextStyle(
                          color: MaydanColors.ink,
                          fontWeight: FontWeight.w900,
                          fontSize: 17,
                        ),
                      ),
                    ],
                  ),
                );
              }),
          ],
        );
      },
    );
  }

  Future<void> _signOut() async {
    try {
      await Supabase.instance.client.auth.signOut();
      if (!mounted) return;
      setState(() {
        _statsFuture = appLocalStore.loadStats();
        _historyFuture = _loadHistory();
        _badgesFuture = _loadOfficialBadges();
        _notificationsFuture = _loadNotifications();
      });
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('تعذر تسجيل الخروج. حاول مرة أخرى.')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: FutureBuilder<PlayerStats>(
          future: _statsFuture,
          builder: (context, snapshot) {
            final stats = snapshot.data ?? const PlayerStats();
            return ListView(
              padding: const EdgeInsets.fromLTRB(20, 22, 20, 28),
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        'ملف اللاعب',
                        style: Theme.of(context).textTheme.displayMedium?.copyWith(fontSize: 31),
                      ),
                    ),
                    IconButton(
                      tooltip: 'تحديث الإحصاءات',
                      onPressed: _refreshStats,
                      icon: const Icon(Icons.refresh_rounded),
                    ),
                  ],
                ),
                const SizedBox(height: 19),
                Container(
                  padding: const EdgeInsets.all(20),
                  decoration: BoxDecoration(
                    color: MaydanColors.ink,
                    borderRadius: BorderRadius.circular(25),
                  ),
                  child: Row(
                    children: [
                      Container(
                        width: 61,
                        height: 61,
                        decoration: BoxDecoration(
                          color: MaydanColors.yellow,
                          borderRadius: BorderRadius.circular(20),
                        ),
                        child: const Icon(Icons.person_rounded, color: MaydanColors.ink, size: 34),
                      ),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              stats.displayName,
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 19,
                                fontWeight: FontWeight.w900,
                              ),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              _signedIn
                                  ? 'حساب ميدان · إحصاءات متزامنة'
                                  : 'ضيف ميدان · حفظ محلي على هذا الجهاز',
                              style: const TextStyle(color: Color(0xFFCAD2E0), fontSize: 11),
                            ),
                          ],
                        ),
                      ),
                      IconButton(
                        onPressed: () => _editName(stats.displayName),
                        color: Colors.white,
                        icon: const Icon(Icons.edit_outlined),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 12),
                _PlayerLevelCard(stats: stats),
                const SizedBox(height: 18),
                Row(
                  children: [
                    Expanded(
                      child: _StatCard(
                        value: stats.totalQuizzes.toString(),
                        label: 'مسابقة',
                        color: MaydanColors.blue,
                        icon: Icons.quiz_rounded,
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: _StatCard(
                        value: stats.totalXp.toString(),
                        label: 'نقطة خبرة',
                        color: MaydanColors.coral,
                        icon: Icons.bolt_rounded,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(
                      child: _StatCard(
                        value: stats.accuracy.toString() + '%',
                        label: 'دقة الإجابة',
                        color: MaydanColors.mint,
                        icon: Icons.track_changes_rounded,
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: _StatCard(
                        value: stats.bestScore.toString(),
                        label: 'أفضل نتيجة',
                        color: MaydanColors.lilac,
                        icon: Icons.emoji_events_rounded,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 22),
                _recentHistorySection(),
                const SizedBox(height: 20),
                if (_signedIn) ...[
                  _officialBadgesSection(),
                  const SizedBox(height: 20),
                  _notificationSection(),
                ] else
                  _AchievementsSection(stats: stats),
                const SizedBox(height: 22),
                Text('حسابك ومزامنتك', style: Theme.of(context).textTheme.titleLarge),
                const SizedBox(height: 9),
                Container(
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: const Color(0xFFE5F2F1),
                    borderRadius: BorderRadius.circular(18),
                  ),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Icon(Icons.cloud_sync_outlined, color: MaydanColors.success),
                      SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          _signedIn
                              ? 'نتائج المسابقات المتصلة محفوظة في حسابك. يمكنك فتح حسابك من أي جهاز بعد تسجيل الدخول.'
                              : 'أنت تلعب الآن كضيف. نتائج هذا الوضع محفوظة محليًا على هذا الجهاز فقط.',
                          style: TextStyle(
                            color: MaydanColors.ink,
                            height: 1.5,
                            fontWeight: FontWeight.w600,
                            fontSize: 12,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 23),
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: Icon(_signedIn ? Icons.logout_rounded : Icons.login_rounded),
                  title: Text(_signedIn ? 'تسجيل الخروج' : 'تسجيل الدخول'),
                  subtitle: Text(
                    _signedIn ? 'الخروج من حساب ميدان على هذا الجهاز' : 'احفظ نتائجك وشارك من أكثر من جهاز',
                  ),
                  trailing: const Icon(Icons.chevron_left_rounded),
                  onTap: _signedIn ? _signOut : () => context.push('/account'),
                ),
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: const Icon(Icons.fact_check_outlined),
                  title: const Text('إدارة المحتوى'),
                  subtitle: const Text('لوحة مراجعة وإدارة بنك الأسئلة'),
                  trailing: const Icon(Icons.chevron_left_rounded),
                  onTap: () => context.push('/admin'),
                ),
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: const Icon(Icons.settings_outlined),
                  title: const Text('الإعدادات'),
                  subtitle: const Text('خيارات التطبيق والخصوصية'),
                  trailing: const Icon(Icons.chevron_left_rounded),
                  onTap: () => context.push('/settings'),
                ),
                const SizedBox(height: 23),
                Text('حول ميدان', style: Theme.of(context).textTheme.titleLarge),
                const SizedBox(height: 10),
                const ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: Icon(Icons.auto_awesome_outlined),
                  title: Text('منصة مسابقات عربية'),
                  subtitle: Text('الإصدار التأسيسي 1.0.0'),
                ),
                const ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: Icon(Icons.privacy_tip_outlined),
                  title: Text('الخصوصية والبيانات'),
                  subtitle: Text('نتائج الضيف محفوظة محليًا على الجهاز.'),
                ),
              ],
            );
          },
        ),
      ),
    );
  }

  Future<void> _editName(String current) async {
    final controller = TextEditingController(text: current);
    final name = await showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('اسم اللاعب'),
        content: TextField(
          controller: controller,
          maxLength: 24,
          decoration: const InputDecoration(hintText: 'اكتب اسمك'),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('إلغاء'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, controller.text.trim()),
            child: const Text('حفظ'),
          ),
        ],
      ),
    );
    controller.dispose();
    if (name == null || name.isEmpty) return;
    if (_signedIn) {
      final user = Supabase.instance.client.auth.currentUser;
      if (user == null) return;
      try {
        await Supabase.instance.client
            .from('quiz_player_profiles')
            .update({'display_name': name})
            .eq('user_id', user.id);
      } catch (_) {
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('تعذر حفظ الاسم في الحساب. تحقق من الاتصال.')),
        );
        return;
      }
    } else {
      await appLocalStore.saveDisplayName(name);
    }
    if (!mounted) return;
    setState(() {
      _statsFuture = _loadStats();
      _historyFuture = _loadHistory();
    });
  }
}


class _PlayerLevelCard extends StatelessWidget {
  const _PlayerLevelCard({required this.stats});

  final PlayerStats stats;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: const Color(0xFFFFF2D1),
        borderRadius: BorderRadius.circular(19),
        border: Border.all(color: const Color(0xFFECD89D)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 42,
                height: 42,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: MaydanColors.yellow,
                  borderRadius: BorderRadius.circular(14),
                ),
                child: const Icon(
                  Icons.military_tech_rounded,
                  color: MaydanColors.ink,
                  size: 25,
                ),
              ),
              const SizedBox(width: 11),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'المستوى ${stats.playerLevel}',
                      style: const TextStyle(
                        color: MaydanColors.ink,
                        fontSize: 17,
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      '${stats.levelXp} / 500 XP للمستوى التالي',
                      style: const TextStyle(
                        color: MaydanColors.inkSoft,
                        fontSize: 10,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ],
                ),
              ),
              Text(
                '+${stats.xpToNextLevel}',
                style: const TextStyle(
                  color: MaydanColors.ink,
                  fontSize: 13,
                  fontWeight: FontWeight.w900,
                ),
              ),
            ],
          ),
          const SizedBox(height: 13),
          ClipRRect(
            borderRadius: BorderRadius.circular(20),
            child: LinearProgressIndicator(
              value: stats.levelProgress,
              minHeight: 8,
              backgroundColor: Colors.white,
              color: MaydanColors.blue,
            ),
          ),
        ],
      ),
    );
  }
}

class _AchievementsSection extends StatelessWidget {
  const _AchievementsSection({required this.stats});

  final PlayerStats stats;

  @override
  Widget build(BuildContext context) {
    final achievements = <_AchievementData>[
      _AchievementData(
        title: 'أول جولة',
        subtitle: 'أكمل أول مسابقة',
        icon: Icons.flag_rounded,
        unlocked: stats.totalQuizzes >= 1,
      ),
      _AchievementData(
        title: 'عشر جولات',
        subtitle: 'أكمل 10 مسابقات',
        icon: Icons.stars_rounded,
        unlocked: stats.totalQuizzes >= 10,
      ),
      _AchievementData(
        title: 'دقة عالية',
        subtitle: 'حافظ على دقة 80% في 10 أسئلة',
        icon: Icons.track_changes_rounded,
        unlocked: stats.totalQuestions >= 10 && stats.accuracy >= 80,
      ),
      _AchievementData(
        title: 'إتقان كامل',
        subtitle: 'حافظ على دقة 100% في خمس إجابات أو أكثر',
        icon: Icons.workspace_premium_rounded,
        unlocked: stats.totalQuestions >= 5 &&
            stats.totalCorrect >= 5 &&
            stats.accuracy == 100,
      ),
      _AchievementData(
        title: 'رصيد الخبرة',
        subtitle: 'اجمع 1,000 نقطة خبرة',
        icon: Icons.bolt_rounded,
        unlocked: stats.totalXp >= 1000,
      ),
      _AchievementData(
        title: 'لاعب مثابر',
        subtitle: 'أكمل 25 مسابقة',
        icon: Icons.emoji_events_rounded,
        unlocked: stats.totalQuizzes >= 25,
      ),
    ];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('إنجازات التدريب المحلي', style: Theme.of(context).textTheme.titleLarge),
        const SizedBox(height: 5),
        Text(
          '${achievements.where((item) => item.unlocked).length} من ${achievements.length} إنجازات مفتوحة',
          style: Theme.of(context).textTheme.bodySmall,
        ),
        const SizedBox(height: 11),
        GridView.builder(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          itemCount: achievements.length,
          gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: 2,
            crossAxisSpacing: 9,
            mainAxisSpacing: 9,
            childAspectRatio: 1.75,
          ),
          itemBuilder: (context, index) =>
              _AchievementCard(item: achievements[index]),
        ),
      ],
    );
  }
}

class _AchievementData {
  const _AchievementData({
    required this.title,
    required this.subtitle,
    required this.icon,
    required this.unlocked,
  });

  final String title;
  final String subtitle;
  final IconData icon;
  final bool unlocked;
}

class _AchievementCard extends StatelessWidget {
  const _AchievementCard({required this.item});

  final _AchievementData item;

  @override
  Widget build(BuildContext context) {
    final foreground = item.unlocked
        ? MaydanColors.ink
        : MaydanColors.muted;
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: item.unlocked ? Colors.white : const Color(0xFFF1F2F5),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: item.unlocked ? MaydanColors.yellow : MaydanColors.line,
        ),
      ),
      child: Row(
        children: [
          Icon(
            item.unlocked ? item.icon : Icons.lock_outline_rounded,
            color: foreground,
            size: 22,
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  item.title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: foreground,
                    fontSize: 11,
                    fontWeight: FontWeight.w900,
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  item.subtitle,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: foreground,
                    fontSize: 9,
                    height: 1.25,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _HistoryMessage extends StatelessWidget {
  const _HistoryMessage({required this.icon, required this.message});
  final IconData icon;
  final String message;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(17),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: MaydanColors.line),
      ),
      child: Row(
        children: [
          Icon(icon, color: MaydanColors.muted),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              message,
              style: const TextStyle(color: MaydanColors.muted, fontSize: 12),
            ),
          ),
        ],
      ),
    );
  }
}

class _StatCard extends StatelessWidget {
  const _StatCard({
    required this.value,
    required this.label,
    required this.color,
    required this.icon,
  });

  final String value;
  final String label;
  final Color color;
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(15),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(19),
        border: Border.all(color: MaydanColors.line),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, color: color, size: 21),
          const SizedBox(height: 12),
          Text(value, style: Theme.of(context).textTheme.headlineMedium),
          const SizedBox(height: 2),
          Text(label, style: Theme.of(context).textTheme.bodySmall),
        ],
      ),
    );
  }
}
