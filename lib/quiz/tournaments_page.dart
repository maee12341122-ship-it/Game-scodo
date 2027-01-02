import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../core/maydan_theme.dart';
import 'question_bank.dart';
import 'quiz_models.dart';

class TournamentsPage extends StatefulWidget {
  const TournamentsPage({required this.cloudReady, super.key});

  final bool cloudReady;

  @override
  State<TournamentsPage> createState() => _TournamentsPageState();
}

class _TournamentsPageState extends State<TournamentsPage> {
  late Future<List<Map<String, dynamic>>> _future;
  bool _loadingRole = true;
  bool _working = false;
  bool _canManage = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _future = _loadTournaments();
    unawaited(_loadRole());
  }

  Future<void> _loadRole() async {
    if (!widget.cloudReady) {
      if (mounted) setState(() => _loadingRole = false);
      return;
    }
    final user = Supabase.instance.client.auth.currentUser;
    if (user == null) {
      if (mounted) setState(() => _loadingRole = false);
      return;
    }
    try {
      final row = await Supabase.instance.client
          .from('quiz_admin_roles')
          .select('role')
          .eq('user_id', user.id)
          .maybeSingle();
      final role = row?['role']?.toString();
      if (!mounted) return;
      setState(() {
        _canManage = role == 'super_admin' || role == 'tournament_manager';
        _loadingRole = false;
      });
    } catch (_) {
      if (mounted) setState(() => _loadingRole = false);
    }
  }

  Future<List<Map<String, dynamic>>> _loadTournaments() async {
    if (!widget.cloudReady) return <Map<String, dynamic>>[];
    final result = await Supabase.instance.client.rpc<List<dynamic>>(
      'list_quiz_tournaments',
      params: {'p_limit': 60},
    );
    return result
        .whereType<Map<String, dynamic>>()
        .map((row) => Map<String, dynamic>.from(row))
        .toList(growable: false);
  }

  Future<void> _refresh() async {
    setState(() {
      _error = null;
      _future = _loadTournaments();
    });
    try {
      await _future;
    } catch (_) {
      if (mounted) setState(() => _error = 'تعذر تحديث قائمة البطولات.');
    }
  }

  Future<void> _join(Map<String, dynamic> tournament) async {
    if (_working) return;
    final user = Supabase.instance.client.auth.currentUser;
    if (user == null) {
      context.push('/account');
      return;
    }

    setState(() => _working = true);
    try {
      await Supabase.instance.client.rpc<dynamic>(
        'join_quiz_tournament',
        params: {'p_tournament_id': tournament['tournament_id']},
      );
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('تم تسجيلك في البطولة.')),
      );
      await _refresh();
    } on PostgrestException catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(_friendlyError(error.message))),
      );
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('تعذر التسجيل. تحقق من الاتصال وحاول مجددًا.')),
      );
    } finally {
      if (mounted) setState(() => _working = false);
    }
  }

  Future<void> _joinByCode() async {
    if (!widget.cloudReady || _working) return;
    final controller = TextEditingController();
    final code = await showDialog<String>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('الانضمام برمز دعوة'),
        content: TextField(
          controller: controller,
          textCapitalization: TextCapitalization.characters,
          maxLength: 10,
          decoration: const InputDecoration(
            labelText: 'رمز البطولة',
            hintText: 'أدخل الرمز الذي شاركه معك المنظم أو صديقك',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text('إلغاء'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(
              dialogContext,
              controller.text.trim().toUpperCase(),
            ),
            child: const Text('انضمام'),
          ),
        ],
      ),
    );
    controller.dispose();
    if (code == null || code.isEmpty) return;
    if (code.length != 10) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('رمز الدعوة يجب أن يتكون من 10 أحرف أو أرقام.')),
      );
      return;
    }

    setState(() => _working = true);
    try {
      final result = await Supabase.instance.client.rpc<dynamic>(
        'join_quiz_tournament_by_code',
        params: {'p_invite_code': code},
      );
      if (!mounted) return;
      final alreadyJoined = result is Map && result['already_joined'] == true;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(
          alreadyJoined ? 'أنت مسجل في هذه البطولة بالفعل.' : 'تم الانضمام إلى البطولة بنجاح.',
        )),
      );
      await _refresh();
    } on PostgrestException catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(_friendlyError(error.message))),
      );
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('تعذر الانضمام بهذا الرمز. تحقق منه وحاول مجددًا.')),
      );
    } finally {
      if (mounted) setState(() => _working = false);
    }
  }

  Future<void> _copyInvite(Map<String, dynamic> tournament) async {
    if (_working) return;
    final id = tournament['tournament_id']?.toString();
    if (id == null || id.isEmpty) return;
    try {
      final raw = await Supabase.instance.client.rpc<dynamic>(
        'get_quiz_tournament_invite_code',
        params: {'p_tournament_id': id},
      );
      final code = raw?.toString().trim() ?? '';
      if (code.isEmpty) throw StateError('empty_invite');
      final title = tournament['title_ar']?.toString() ?? 'بطولة مِيدان';
      final invite = 'دعوة للمشاركة في $title على تطبيق مِيدان\n'
          'رمز الانضمام: $code\n'
          'افتح صفحة البطولات واختر «الانضمام برمز دعوة».';
      await Clipboard.setData(ClipboardData(text: invite));
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('تم نسخ دعوة البطولة. أرسلها لأصدقائك.')),
      );
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('تظهر الدعوة بعد تسجيلك في بطولة مفتوحة أو نشطة.')),
      );
    }
  }

  Future<void> _start(Map<String, dynamic> tournament) async {
    if (_working) return;
    final categoryId = tournament['category_id']?.toString() ?? 'mixed';
    final tournamentId = tournament['tournament_id']?.toString() ?? '';
    if (tournamentId.isEmpty) return;

    context.push(
      '/quiz/play',
      extra: QuizRunConfig(
        categoryId: categoryId,
        questionCount: (tournament['question_count'] as num?)?.toInt() ?? 10,
        tournamentId: tournamentId,
      ),
    );
  }

  Future<void> _showLeaderboard(Map<String, dynamic> tournament) async {
    final id = tournament['tournament_id']?.toString();
    if (id == null) return;
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (context) => _TournamentLeaderboard(tournamentId: id),
    );
  }

  String _friendlyError(String message) {
    final value = message.toLowerCase();
    if (value.contains('registration_closed')) return 'انتهى التسجيل في هذه البطولة.';
    if (value.contains('tournament_full')) return 'اكتمل عدد المشاركين في هذه البطولة.';
    if (value.contains('authentication_required')) return 'سجّل الدخول أولًا للانضمام.';
    if (value.contains('tournament_not_started')) return 'لم يحن وقت بداية البطولة بعد.';
    if (value.contains('tournament_ended')) return 'انتهت هذه البطولة.';
    return 'تعذر تنفيذ العملية. تحقق من حالة البطولة وحسابك.';
  }

  Future<void> _createTournament() async {
    if (!_canManage || _working) return;
    final title = TextEditingController();
    final description = TextEditingController();
    var categoryId = 'mixed';
    var questionCount = 10;
    var capacity = 256;
    var startsAt = DateTime.now().add(const Duration(minutes: 30));
    var endsAt = startsAt.add(const Duration(hours: 2));

    final created = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          title: const Text('إنشاء بطولة جديدة'),
          content: SizedBox(
            width: 560,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  TextField(
                    controller: title,
                    maxLength: 100,
                    decoration: const InputDecoration(labelText: 'اسم البطولة'),
                  ),
                  const SizedBox(height: 9),
                  TextField(
                    controller: description,
                    minLines: 2,
                    maxLines: 3,
                    maxLength: 1000,
                    decoration: const InputDecoration(labelText: 'وصف مختصر'),
                  ),
                  const SizedBox(height: 9),
                  DropdownButtonFormField<String>(
                    initialValue: categoryId,
                    isExpanded: true,
                    decoration: const InputDecoration(labelText: 'مجال الأسئلة'),
                    items: [
                      const DropdownMenuItem(value: 'mixed', child: Text('كل الميادين')),
                      ...QuizQuestionBank.categories.map(
                        (category) => DropdownMenuItem(
                          value: category.id,
                          child: Text(category.title),
                        ),
                      ),
                    ],
                    onChanged: (value) {
                      if (value != null) setDialogState(() => categoryId = value);
                    },
                  ),
                  const SizedBox(height: 9),
                  DropdownButtonFormField<int>(
                    initialValue: questionCount,
                    decoration: const InputDecoration(labelText: 'عدد الأسئلة'),
                    items: [5, 10, 15, 20]
                        .map((value) => DropdownMenuItem(
                              value: value,
                              child: Text('$value أسئلة'),
                            ))
                        .toList(),
                    onChanged: (value) {
                      if (value != null) setDialogState(() => questionCount = value);
                    },
                  ),
                  const SizedBox(height: 9),
                  DropdownButtonFormField<int>(
                    initialValue: capacity,
                    decoration: const InputDecoration(labelText: 'الحد الأقصى للمشاركين'),
                    items: [32, 64, 128, 256, 500, 1000]
                        .map((value) => DropdownMenuItem(
                              value: value,
                              child: Text('$value لاعب'),
                            ))
                        .toList(),
                    onChanged: (value) {
                      if (value != null) setDialogState(() => capacity = value);
                    },
                  ),
                  const SizedBox(height: 14),
                  _ScheduleField(
                    label: 'بداية التسجيل واللعب',
                    value: startsAt,
                    onChanged: (value) => setDialogState(() {
                      startsAt = value;
                      if (!endsAt.isAfter(startsAt)) {
                        endsAt = startsAt.add(const Duration(hours: 2));
                      }
                    }),
                  ),
                  const SizedBox(height: 8),
                  _ScheduleField(
                    label: 'نهاية البطولة',
                    value: endsAt,
                    onChanged: (value) => setDialogState(() => endsAt = value),
                  ),
                  const SizedBox(height: 8),
                  const Text(
                    'تُفتح المشاركة قبل البداية، ويعتمد ترتيب البطولة على نتيجة المسابقة التي يتحقق منها الخادم.',
                    style: TextStyle(color: MaydanColors.muted, fontSize: 11, height: 1.45),
                  ),
                ],
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext, false),
              child: const Text('إلغاء'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(dialogContext, true),
              child: const Text('إنشاء البطولة'),
            ),
          ],
        ),
      ),
    );

    if (created != true || !mounted) {
      title.dispose();
      description.dispose();
      return;
    }
    if (title.text.trim().length < 4 || !endsAt.isAfter(startsAt)) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('تحقق من اسم البطولة وموعد النهاية.')),
      );
      title.dispose();
      description.dispose();
      return;
    }

    setState(() => _working = true);
    try {
      await Supabase.instance.client.rpc<dynamic>(
        'admin_create_quiz_tournament',
        params: {
          'p_title_ar': title.text.trim(),
          'p_description_ar': description.text.trim(),
          'p_category_id': categoryId,
          'p_question_count': questionCount,
          'p_starts_at': startsAt.toUtc().toIso8601String(),
          'p_ends_at': endsAt.toUtc().toIso8601String(),
          'p_max_players': capacity,
          'p_country_code': null,
        },
      );
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('تم إنشاء البطولة وفتح التسجيل.')),
      );
      await _refresh();
    } on PostgrestException catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(_friendlyError(error.message))),
      );
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('تعذر إنشاء البطولة. تحقق من صلاحيات إدارة البطولات.')),
      );
    } finally {
      title.dispose();
      description.dispose();
      if (mounted) setState(() => _working = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('البطولات'),
        actions: [
          IconButton(
            tooltip: 'الانضمام برمز دعوة',
            onPressed: widget.cloudReady && !_working ? _joinByCode : null,
            icon: const Icon(Icons.vpn_key_rounded),
          ),
          IconButton(
            tooltip: 'تحديث البطولات',
            onPressed: _refresh,
            icon: const Icon(Icons.refresh_rounded),
          ),
          const SizedBox(width: 6),
        ],
      ),
      floatingActionButton: _canManage
          ? FloatingActionButton.extended(
              onPressed: _working ? null : _createTournament,
              backgroundColor: MaydanColors.ink,
              foregroundColor: Colors.white,
              icon: const Icon(Icons.add_rounded),
              label: const Text('بطولة جديدة'),
            )
          : null,
      body: SafeArea(
        child: RefreshIndicator(
          onRefresh: _refresh,
          child: ListView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.fromLTRB(20, 10, 20, 100),
            children: [
              _TournamentHero(canManage: _canManage),
              const SizedBox(height: 21),
              Row(
                children: [
                  Expanded(
                    child: Text(
                      'منافسات مِيدان',
                      style: Theme.of(context).textTheme.headlineMedium,
                    ),
                  ),
                  if (_working)
                    const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    ),
                ],
              ),
              const SizedBox(height: 5),
              Text(
                'سجّل قبل البداية، أجب عن نفس الحزمة، ونافس على ترتيب البطولة.',
                style: Theme.of(context).textTheme.bodySmall,
              ),
              const SizedBox(height: 15),
              if (!widget.cloudReady)
                const _TournamentStateCard(
                  icon: Icons.cloud_off_rounded,
                  title: 'البطولات المتصلة غير مهيأة',
                  message: 'يتطلب الانضمام حسابًا واتصالًا ببيئة مِيدان السحابية. التدريب المحلي لا يدخل في ترتيب البطولات.',
                )
              else
                FutureBuilder<List<Map<String, dynamic>>>(
                  future: _future,
                  builder: (context, snapshot) {
                    if (snapshot.connectionState == ConnectionState.waiting &&
                        !snapshot.hasData) {
                      return const Padding(
                        padding: EdgeInsets.symmetric(vertical: 50),
                        child: Center(child: CircularProgressIndicator()),
                      );
                    }
                    if (snapshot.hasError) {
                      return _TournamentStateCard(
                        icon: Icons.error_outline_rounded,
                        title: 'تعذر تحميل البطولات',
                        message: _error ?? 'تحقق من اتصالك بالخادم ثم أعد المحاولة.',
                        action: TextButton(
                          onPressed: _refresh,
                          child: const Text('إعادة المحاولة'),
                        ),
                      );
                    }
                    final items = snapshot.data ?? <Map<String, dynamic>>[];
                    if (items.isEmpty) {
                      return const _TournamentStateCard(
                        icon: Icons.emoji_events_outlined,
                        title: 'لا توجد بطولة مفتوحة الآن',
                        message: 'ستظهر هنا البطولات القادمة. عُد لاحقًا أو استمر في التدريب الفردي والجماعي.',
                      );
                    }
                    return Column(
                      children: items
                          .map(
                            (item) => Padding(
                              padding: const EdgeInsets.only(bottom: 12),
                              child: _TournamentCard(
                                tournament: item,
                                busy: _working,
                                onJoin: () => _join(item),
                                onStart: () => _start(item),
                                onLeaderboard: () => _showLeaderboard(item),
                                onShare: () => _copyInvite(item),
                              ),
                            ),
                          )
                          .toList(),
                    );
                  },
                ),
              const SizedBox(height: 19),
              if (!_canManage && widget.cloudReady && !_loadingRole)
                const _TournamentNote(
                  text: 'هل تدير بطولات مِيدان؟ يحتاج إنشاء البطولات إلى صلاحية tournament_manager أو super_admin.',
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _TournamentHero extends StatelessWidget {
  const _TournamentHero({required this.canManage});
  final bool canManage;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(21),
      decoration: BoxDecoration(
        color: MaydanColors.ink,
        borderRadius: BorderRadius.circular(27),
      ),
      child: Stack(
        children: [
          Positioned(
            left: -5,
            top: -24,
            child: Icon(
              Icons.emoji_events_rounded,
              size: 118,
              color: Colors.white.withValues(alpha: 0.07),
            ),
          ),
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 6),
                decoration: BoxDecoration(
                  color: MaydanColors.yellow,
                  borderRadius: BorderRadius.circular(30),
                ),
                child: const Text(
                  'موسم المنافسة',
                  style: TextStyle(color: MaydanColors.ink, fontSize: 11, fontWeight: FontWeight.w900),
                ),
              ),
              const SizedBox(height: 15),
              const Text(
                'كل إجابة تقرّبك\nمن منصة التتويج.',
                style: TextStyle(color: Colors.white, fontSize: 25, height: 1.25, fontWeight: FontWeight.w900),
              ),
              const SizedBox(height: 8),
              Text(
                canManage
                    ? 'أنشئ بطولة وحدد موعدها ومجالها وعدد المشاركين.'
                    : 'بطولات محددة بوقت، وأسئلة موحدة داخل كل منافسة، ونتائج موثقة.',
                style: const TextStyle(color: Color(0xFFD1D8E5), fontSize: 12, height: 1.5),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _TournamentCard extends StatelessWidget {
  const _TournamentCard({
    required this.tournament,
    required this.busy,
    required this.onJoin,
    required this.onStart,
    required this.onLeaderboard,
    required this.onShare,
  });

  final Map<String, dynamic> tournament;
  final bool busy;
  final VoidCallback onJoin;
  final VoidCallback onStart;
  final VoidCallback onLeaderboard;
  final VoidCallback onShare;

  DateTime? _date(String field) {
    final raw = tournament[field]?.toString();
    return raw == null ? null : DateTime.tryParse(raw)?.toLocal();
  }

  String _format(DateTime? value) =>
      value == null ? 'غير محدد' : DateFormat('dd/MM · HH:mm').format(value);

  @override
  Widget build(BuildContext context) {
    final status = tournament['status']?.toString() ?? 'registration';
    final joined = tournament['joined_by_me'] == true;
    final players = (tournament['player_count'] as num?)?.toInt() ?? 0;
    final capacity = (tournament['max_players'] as num?)?.toInt() ?? 0;
    final questionCount = (tournament['question_count'] as num?)?.toInt() ?? 10;
    final title = tournament['title_ar']?.toString() ?? 'بطولة مِيدان';
    final description = tournament['description_ar']?.toString() ?? '';
    final isRegistration = status == 'registration';
    final isActive = status == 'active';
    final isCompleted = status == 'completed';
    final categoryId = tournament['category_id']?.toString();
    final categoryTitle = categoryId == null || categoryId == 'mixed'
        ? 'كل الميادين'
        : QuizQuestionBank.categoryById(categoryId).title;
    final accent = isActive
        ? MaydanColors.mint
        : isCompleted
            ? MaydanColors.muted
            : MaydanColors.coral;

    return Container(
      padding: const EdgeInsets.all(17),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: MaydanColors.line),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  title,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.titleLarge,
                ),
              ),
              const SizedBox(width: 8),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
                decoration: BoxDecoration(
                  color: accent.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(30),
                ),
                child: Text(
                  isRegistration
                      ? 'التسجيل مفتوح'
                      : isActive
                          ? 'بدأت الآن'
                          : isCompleted
                              ? 'انتهت'
                              : 'ملغاة',
                  style: TextStyle(color: accent, fontSize: 10, fontWeight: FontWeight.w900),
                ),
              ),
            ],
          ),
          if (description.isNotEmpty) ...[
            const SizedBox(height: 6),
            Text(
              description,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ],
          const SizedBox(height: 14),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              _MetaPill(icon: Icons.category_outlined, text: categoryTitle),
              _MetaPill(icon: Icons.quiz_outlined, text: '$questionCount أسئلة'),
              _MetaPill(icon: Icons.groups_outlined, text: '$players / $capacity'),
            ],
          ),
          const SizedBox(height: 13),
          Row(
            children: [
              const Icon(Icons.schedule_rounded, color: MaydanColors.muted, size: 16),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  'البداية: ${_format(_date('starts_at'))}',
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              ),
            ],
          ),
          const SizedBox(height: 5),
          Row(
            children: [
              const Icon(Icons.flag_outlined, color: MaydanColors.muted, size: 16),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  'النهاية: ${_format(_date('ends_at'))}',
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              ),
            ],
          ),
          const SizedBox(height: 15),
          if (isRegistration)
            SizedBox(
              width: double.infinity,
              child: joined
                  ? OutlinedButton.icon(
                      onPressed: null,
                      icon: const Icon(Icons.verified_rounded),
                      label: const Text('أنت مسجل — تبدأ البطولة في موعدها'),
                    )
                  : FilledButton.icon(
                      onPressed: busy ? null : onJoin,
                      icon: const Icon(Icons.how_to_reg_rounded),
                      label: const Text('انضم إلى البطولة'),
                    ),
            )
          else if (isActive && joined)
            SizedBox(
              width: double.infinity,
              child: FilledButton.icon(
                onPressed: busy ? null : onStart,
                icon: const Icon(Icons.play_arrow_rounded),
                label: const Text('ابدأ / استأنف محاولتك'),
              ),
            )
          else if (isActive && !joined)
            const _TournamentNote(text: 'انتهى التسجيل. يمكنك متابعة ترتيب المشاركين.')
          else
            const _TournamentNote(text: 'اكتملت البطولة وحُفظ ترتيب أصحاب النتائج المعتمدة.'),
          if (joined && (isRegistration || isActive)) ...[
            const SizedBox(height: 5),
            SizedBox(
              width: double.infinity,
              child: OutlinedButton.icon(
                onPressed: busy ? null : onShare,
                icon: const Icon(Icons.share_rounded),
                label: const Text('مشاركة دعوة البطولة'),
              ),
            ),
          ],
          if (isActive || isCompleted) ...[
            const SizedBox(height: 7),
            SizedBox(
              width: double.infinity,
              child: TextButton.icon(
                onPressed: onLeaderboard,
                icon: const Icon(Icons.leaderboard_outlined),
                label: const Text('عرض ترتيب البطولة'),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _TournamentLeaderboard extends StatefulWidget {
  const _TournamentLeaderboard({required this.tournamentId});
  final String tournamentId;

  @override
  State<_TournamentLeaderboard> createState() => _TournamentLeaderboardState();
}

class _TournamentLeaderboardState extends State<_TournamentLeaderboard> {
  late Future<List<Map<String, dynamic>>> _future;

  @override
  void initState() {
    super.initState();
    _future = _load();
  }

  Future<List<Map<String, dynamic>>> _load() async {
    final result = await Supabase.instance.client.rpc<List<dynamic>>(
      'get_quiz_tournament_leaderboard',
      params: {'p_tournament_id': widget.tournamentId, 'p_limit': 50},
    );
    return result
        .whereType<Map<String, dynamic>>()
        .map((row) => Map<String, dynamic>.from(row))
        .toList(growable: false);
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      height: MediaQuery.sizeOf(context).height * 0.72,
      padding: const EdgeInsets.fromLTRB(20, 14, 20, 20),
      decoration: const BoxDecoration(
        color: MaydanColors.paper,
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Center(
            child: Container(
              width: 42,
              height: 4,
              decoration: BoxDecoration(
                color: MaydanColors.line,
                borderRadius: BorderRadius.circular(5),
              ),
            ),
          ),
          const SizedBox(height: 18),
          Text('ترتيب البطولة', style: Theme.of(context).textTheme.headlineMedium),
          const SizedBox(height: 12),
          Expanded(
            child: FutureBuilder<List<Map<String, dynamic>>>(
              future: _future,
              builder: (context, snapshot) {
                if (snapshot.connectionState == ConnectionState.waiting) {
                  return const Center(child: CircularProgressIndicator());
                }
                if (snapshot.hasError) {
                  return const Center(child: Text('تعذر تحميل النتائج حاليًا.'));
                }
                final rows = snapshot.data ?? <Map<String, dynamic>>[];
                if (rows.isEmpty) {
                  return const Center(child: Text('لم تُعتمد نتائج بعد.'));
                }
                return ListView.separated(
                  itemCount: rows.length,
                  separatorBuilder: (_, __) => const Divider(height: 1),
                  itemBuilder: (context, index) {
                    final row = rows[index];
                    final position = (row['rank_position'] as num?)?.toInt() ?? index + 1;
                    return ListTile(
                      leading: CircleAvatar(
                        backgroundColor: position == 1
                            ? MaydanColors.yellow
                            : MaydanColors.line,
                        foregroundColor: MaydanColors.ink,
                        child: Text(position.toString()),
                      ),
                      title: Text(
                        row['display_name']?.toString() ?? 'لاعب ميدان',
                        style: const TextStyle(fontWeight: FontWeight.w800),
                      ),
                      subtitle: Text(row['username']?.toString() ?? ''),
                      trailing: Text(
                        (row['score'] as num?)?.toString() ?? '0',
                        style: const TextStyle(
                          fontWeight: FontWeight.w900,
                          fontSize: 17,
                          color: MaydanColors.ink,
                        ),
                      ),
                    );
                  },
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

class _ScheduleField extends StatelessWidget {
  const _ScheduleField({
    required this.label,
    required this.value,
    required this.onChanged,
  });

  final String label;
  final DateTime value;
  final ValueChanged<DateTime> onChanged;

  Future<void> _pick(BuildContext context) async {
    final date = await showDatePicker(
      context: context,
      initialDate: value,
      firstDate: DateTime.now().subtract(const Duration(days: 1)),
      lastDate: DateTime.now().add(const Duration(days: 365)),
    );
    if (date == null || !context.mounted) return;
    final time = await showTimePicker(
      context: context,
      initialTime: TimeOfDay.fromDateTime(value),
    );
    if (time == null) return;
    onChanged(DateTime(date.year, date.month, date.day, time.hour, time.minute));
  }

  @override
  Widget build(BuildContext context) {
    return ListTile(
      contentPadding: EdgeInsets.zero,
      title: Text(label, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w800)),
      subtitle: Text(DateFormat('yyyy/MM/dd · HH:mm').format(value)),
      leading: const Icon(Icons.event_available_rounded, color: MaydanColors.blue),
      trailing: const Icon(Icons.edit_calendar_outlined),
      onTap: () => _pick(context),
    );
  }
}

class _MetaPill extends StatelessWidget {
  const _MetaPill({required this.icon, required this.text});
  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
      decoration: BoxDecoration(
        color: MaydanColors.paper,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, color: MaydanColors.muted, size: 14),
          const SizedBox(width: 5),
          Text(text, style: const TextStyle(fontSize: 10, fontWeight: FontWeight.w700)),
        ],
      ),
    );
  }
}

class _TournamentNote extends StatelessWidget {
  const _TournamentNote({required this.text});
  final String text;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(11),
      decoration: BoxDecoration(
        color: MaydanColors.paper,
        borderRadius: BorderRadius.circular(13),
      ),
      child: Text(
        text,
        style: const TextStyle(
          color: MaydanColors.muted,
          fontSize: 11,
          height: 1.45,
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }
}

class _TournamentStateCard extends StatelessWidget {
  const _TournamentStateCard({
    required this.icon,
    required this.title,
    required this.message,
    this.action,
  });

  final IconData icon;
  final String title;
  final String message;
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(21),
        border: Border.all(color: MaydanColors.line),
      ),
      child: Column(
        children: [
          Icon(icon, size: 35, color: MaydanColors.blue),
          const SizedBox(height: 10),
          Text(title, style: Theme.of(context).textTheme.titleLarge),
          const SizedBox(height: 5),
          Text(
            message,
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.bodySmall?.copyWith(height: 1.5),
          ),
          if (action != null) ...[
            const SizedBox(height: 10),
            action!,
          ],
        ],
      ),
    );
  }
}
