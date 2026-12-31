import 'dart:async';
import 'package:material_ui/material_ui.dart';
import 'package:go_router/go_router.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/bootstrap/app_bootstrap.dart';

class SocialPage extends StatefulWidget {
  const SocialPage({super.key});
  @override
  State<SocialPage> createState() => _SocialPageState();
}

class _SocialPageState extends State<SocialPage> {
  final TextEditingController searchController = TextEditingController();
  bool loading = true;
  bool busy = false;
  String? message;
  List<Map<String, dynamic>> friends = [];
  List<Map<String, dynamic>> incoming = [];
  List<Map<String, dynamic>> outgoing = [];
  List<Map<String, dynamic>> challenges = [];
  List<Map<String, dynamic>> searchResults = [];
  List<Map<String, dynamic>> leaderboard = [];
  Map<String, dynamic>? daily;
  int dailyStageNumber = 1;
  Map<String, dynamic>? weekly;
  List<Map<String, dynamic>> publishedStages = [];

  bool get signedIn => AppBootstrap.isSupabaseInitialized &&
      Supabase.instance.client.auth.currentUser != null;
  String get userId => Supabase.instance.client.auth.currentUser?.id ?? '';

  String textValue(dynamic value, [String fallback = '—']) =>
      value == null || value.toString().isEmpty ? fallback : value.toString();
  int number(dynamic value) =>
      value is num ? value.toInt() : int.tryParse('$value') ?? 0;

  @override
  void initState() {
    super.initState();
    unawaited(load());
  }

  @override
  void dispose() {
    searchController.dispose();
    super.dispose();
  }

  Future<void> load() async {
    if (!signedIn) {
      if (mounted) setState(() {
        loading = false;
        message = 'يلزم تسجيل الدخول لإدارة الأصدقاء والتحديات.';
      });
      return;
    }
    if (mounted) setState(() { loading = true; message = null; });
    try {
      final client = Supabase.instance.client;
      // Make the daily/weekly assignment available even when the player opens
      // Social before ever visiting the profile dashboard.
      await client.rpc<dynamic>('ensure_player_challenges');
      final results = await Future.wait<dynamic>([
        client.rpc<dynamic>('get_social_overview'),
        client.rpc<List<dynamic>>('get_leaderboard', params: {
          'p_limit': 50,
          'p_game_id': null,
        }),
        client.from('game_stage_catalog')
            .select('game_id,stage_id,stage_number,content_version')
            .eq('validation_status', 'published')
            .eq('stage_number', 1)
            .order('game_id')
            .limit(30),
      ]);
      final overview = Map<String, dynamic>.from(
        results[0] as Map? ?? <String, dynamic>{},
      );
      final dailyPayload = overview['daily_challenge'] is Map
          ? Map<String, dynamic>.from(overview['daily_challenge'] as Map)
          : null;
      var nextDailyStageNumber = 1;
      if (dailyPayload != null) {
        final dailyStage = await client
            .from('game_stage_catalog')
            .select('stage_number')
            .eq('stage_id', textValue(dailyPayload['stage_id'], ''))
            .maybeSingle();
        nextDailyStageNumber =
            number(dailyStage?['stage_number']).clamp(1, 500);
      }
      if (!mounted) return;
      setState(() {
        friends = _asRows(overview['friends']);
        incoming = _asRows(overview['incoming_requests']);
        outgoing = _asRows(overview['outgoing_requests']);
        challenges = _asRows(overview['challenges']);
        daily = dailyPayload;
        dailyStageNumber = nextDailyStageNumber;
        weekly = overview['weekly_challenge'] is Map
            ? Map<String, dynamic>.from(overview['weekly_challenge'] as Map)
            : null;
        leaderboard = (results[1] as List)
            .map((row) => Map<String, dynamic>.from(row as Map))
            .toList();
        publishedStages = (results[2] as List)
            .map((row) => Map<String, dynamic>.from(row as Map))
            .toList();
        loading = false;
      });
    } catch (_) {
      if (mounted) setState(() {
        loading = false;
        message = 'تعذر تحميل الأصدقاء أو الترتيب. تحقق من الاتصال.';
      });
    }
  }

  List<Map<String, dynamic>> _asRows(dynamic value) {
    if (value is! List) return <Map<String, dynamic>>[];
    return value
        .whereType<Map<String, dynamic>>()
        .map((row) => Map<String, dynamic>.from(row))
        .toList();
  }

  Future<void> searchPlayers() async {
    if (!signedIn || busy) return;
    final query = searchController.text.trim();
    if (query.length < 3) {
      setState(() => message = 'أدخل ثلاثة أحرف على الأقل أو رمز الصداقة.');
      return;
    }
    setState(() { busy = true; message = null; searchResults = []; });
    try {
      final rows = await Supabase.instance.client.rpc<List<dynamic>>(
        'search_players',
        params: {'p_query': query, 'p_limit': 15},
      );
      if (!mounted) return;
      setState(() => searchResults = rows
          .map((row) => Map<String, dynamic>.from(row as Map))
          .toList());
    } catch (_) {
      if (mounted) setState(() => message = 'تعذر البحث عن اللاعب.');
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> sendRequest(String friendCode) async {
    if (busy) return;
    setState(() { busy = true; message = null; });
    try {
      await Supabase.instance.client.rpc<dynamic>(
        'create_friend_request',
        params: {'p_friend_code': friendCode},
      );
      await load();
      if (mounted) setState(() => message = 'تم إرسال طلب الصداقة.');
    } catch (_) {
      if (mounted) setState(() => message = 'تعذر إرسال الطلب؛ ربما أنتم أصدقاء بالفعل أو يوجد طلب قائم.');
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> respondRequest(String requestId, bool accept) async {
    if (busy) return;
    setState(() { busy = true; message = null; });
    try {
      await Supabase.instance.client.rpc<dynamic>(
        'respond_friend_request',
        params: {'p_request_id': requestId, 'p_accept': accept},
      );
      await load();
    } catch (_) {
      if (mounted) setState(() => message = 'تعذر تحديث طلب الصداقة.');
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> removeFriend(String friendId) async {
    if (busy) return;
    setState(() { busy = true; message = null; });
    try {
      await Supabase.instance.client.rpc<dynamic>(
        'remove_friend',
        params: {'p_friend_user_id': friendId},
      );
      await load();
    } catch (_) {
      if (mounted) setState(() => message = 'تعذر إزالة الصديق.');
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> blockPlayer(String friendId) async {
    if (busy) return;
    setState(() { busy = true; message = null; });
    try {
      await Supabase.instance.client.rpc<dynamic>(
        'block_user',
        params: {'p_blocked_user_id': friendId},
      );
      await load();
      if (mounted) setState(() => message = 'تم حظر اللاعب وإزالة الصداقة.');
    } catch (_) {
      if (mounted) setState(() => message = 'تعذر حظر اللاعب.');
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  String gameLabel(String id) => switch (id) {
        'sudoku' => 'سودوكو',
        'nonogram' => 'نونوجرام',
        'memory_match' => 'تطابق الذاكرة',
        'sokoban' => 'سوكوبان',
        'futoshiki' => 'فوتوشيكي',
        'kakuro' => 'كاكورو',
        'shikaku' => 'شيكاكو',
        'battleships' => 'السفن الحربية',
        'skyscrapers' => 'ناطحات السحاب',
        'rush_hour' => 'ساعة الذروة',
        'laser_lab' => 'مختبر الليزر',
        'tangram' => 'تانغرام',
        _ => id,
      };

  String difficultyLabel(String difficulty) => switch (difficulty) {
        'beginner' => 'مبتدئ',
        'easy' => 'سهل',
        'medium' => 'متوسط',
        'advanced' => 'متقدم',
        'expert' => 'خبير',
        _ => difficulty,
      };

  Future<Map<String, dynamic>?> _chooseChallengeGame() async {
    final availableGames = <String, Map<String, dynamic>>{};
    for (final row in publishedStages) {
      if (textValue(row['stage_id']).contains('.generated.')) {
        availableGames.putIfAbsent(textValue(row['game_id']), () => row);
      }
    }
    if (availableGames.isEmpty) return null;

    return showDialog<Map<String, dynamic>>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('اختر لعبة التحدي'),
        content: SizedBox(
          width: 360,
          child: ListView(
            shrinkWrap: true,
            children: availableGames.entries.map((entry) {
              return ListTile(
                leading: const Icon(Icons.extension_outlined),
                title: Text(gameLabel(entry.key)),
                subtitle: const Text('بعدها تختار مرحلة من الحزمة الحالية.'),
                trailing: const Icon(Icons.chevron_left),
                onTap: () => Navigator.of(dialogContext).pop(entry.value),
              );
            }).toList(),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: const Text('إلغاء'),
          ),
        ],
      ),
    );
  }

  Future<Map<String, dynamic>?> _chooseChallengeStage(
    String gameId,
    int contentVersion,
  ) async {
    if (contentVersion <= 0) return null;
    final result = await Supabase.instance.client
        .from('game_stage_catalog')
        .select('game_id,stage_id,stage_number,difficulty,content_version')
        .eq('game_id', gameId)
        .eq('content_version', contentVersion)
        .eq('validation_status', 'published')
        .like('stage_id', '%.generated.%')
        .order('stage_number')
        .limit(500);
    final stages = result
        .map((row) => Map<String, dynamic>.from(row))
        .toList();
    if (!mounted || stages.isEmpty) return null;

    return showDialog<Map<String, dynamic>>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text('اختر مرحلة ${gameLabel(gameId)}'),
        content: SizedBox(
          width: 460,
          height: 480,
          child: GridView.builder(
            itemCount: stages.length,
            gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: 5,
              mainAxisSpacing: 8,
              crossAxisSpacing: 8,
            ),
            itemBuilder: (context, index) {
              final stage = stages[index];
              final stageNumber = number(stage['stage_number']);
              return Material(
                color: Theme.of(context).colorScheme.surfaceContainerHighest,
                borderRadius: BorderRadius.circular(10),
                child: InkWell(
                  borderRadius: BorderRadius.circular(10),
                  onTap: () => Navigator.of(dialogContext).pop(stage),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Text(
                        stageNumber.toString(),
                        style: Theme.of(context).textTheme.titleMedium,
                      ),
                      Text(
                        difficultyLabel(textValue(stage['difficulty'])),
                        style: Theme.of(context).textTheme.labelSmall,
                      ),
                    ],
                  ),
                ),
              );
            },
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: const Text('إلغاء'),
          ),
        ],
      ),
    );
  }

  Future<void> createChallenge(String friendId) async {
    if (busy) return;
    try {
      final selectedGame = await _chooseChallengeGame();
      if (!mounted || selectedGame == null) return;
      final gameId = textValue(selectedGame['game_id'], '');
      final version = number(selectedGame['content_version']);
      final selectedStage = await _chooseChallengeStage(gameId, version);
      if (!mounted || selectedStage == null) return;

      setState(() {
        busy = true;
        message = null;
      });
      await Supabase.instance.client.rpc<dynamic>(
        'create_friend_challenge',
        params: {
          'p_friend_user_id': friendId,
          'p_game_id': gameId,
          'p_stage_id': selectedStage['stage_id'],
          'p_competition_type': 'fewest_moves',
          'p_ends_at': null,
        },
      );
      await load();
      if (mounted) {
        setState(() => message =
            'تم إرسال تحدي ${gameLabel(gameId)} · المرحلة ${number(selectedStage['stage_number'])}.');
      }
    } on PostgrestException catch (error) {
      if (mounted) {
        final details = error.message;
        setState(() {
          message = details.contains('selected_stage_already_completed')
              ? 'أكمل أحد الطرفين هذه المرحلة من قبل. اختر مرحلة أخرى.'
              : details.contains('selected_stage_already_in_active_challenge')
                  ? 'هذه المرحلة مستخدمة في تحدٍ نشط مع أحد الطرفين.'
                  : 'تعذر إرسال التحدي. تأكد من وجود صداقة نشطة واختر مرحلة متاحة.';
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() => message =
            'تعذر إرسال التحدي. تحقق من الاتصال ومن حالة المرحلة المختارة.');
      }
    } finally {
      if (mounted && busy) setState(() => busy = false);
    }
  }

  Future<void> respondChallenge(String challengeId, bool accept) async {
    if (busy) return;
    setState(() { busy = true; message = null; });
    try {
      await Supabase.instance.client.rpc<dynamic>(
        'respond_friend_challenge',
        params: {'p_challenge_id': challengeId, 'p_accept': accept},
      );
      await load();
    } catch (_) {
      if (mounted) setState(() => message = 'تعذر تحديث التحدي.');
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Widget section(String title, {Widget? trailing}) => Padding(
    padding: const EdgeInsets.only(top: 20, bottom: 8),
    child: Row(children: [
      Expanded(child: Text(title, style: Theme.of(context).textTheme.titleLarge)),
      if (trailing != null) trailing,
    ]),
  );

  Widget playerTile(Map<String, dynamic> row, {bool request = false}) {
    final id = textValue(row['user_id'], '');
    final name = textValue(row['display_name'], textValue(row['username']));
    return Card(child: Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      child: Row(children: [
        const CircleAvatar(child: Icon(Icons.person_outline)),
        const SizedBox(width: 10),
        Expanded(child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(name, style: Theme.of(context).textTheme.titleMedium),
            Text('@' + textValue(row['username']) +
                ' · المستوى ' + number(row['player_level']).toString()),
            if (row['friend_code'] != null)
              Text('الرمز: ' + textValue(row['friend_code']),
                  style: Theme.of(context).textTheme.labelSmall),
          ],
        )),
        if (request)
          Wrap(children: [
            IconButton(
              tooltip: 'قبول',
              onPressed: busy ? null : () => unawaited(respondRequest(
                  textValue(row['request_id']), true)),
              icon: const Icon(Icons.check_circle_outline),
            ),
            IconButton(
              tooltip: 'رفض',
              onPressed: busy ? null : () => unawaited(respondRequest(
                  textValue(row['request_id']), false)),
              icon: const Icon(Icons.close),
            ),
          ])
        else
          PopupMenuButton<String>(
            enabled: !busy,
            onSelected: (action) {
              if (action == 'challenge') unawaited(createChallenge(id));
              if (action == 'remove') unawaited(removeFriend(id));
              if (action == 'block') unawaited(blockPlayer(id));
            },
            itemBuilder: (_) => const [
              PopupMenuItem(value: 'challenge', child: Text('تحدي')),
              PopupMenuItem(value: 'remove', child: Text('إزالة صديق')),
              PopupMenuItem(value: 'block', child: Text('حظر')),
            ],
          ),
      ]),
    ));
  }

  Widget challengeCard(Map<String, dynamic> row) {
    final id = textValue(row['challenge_id'], '');
    final creatorId = textValue(row['creator_user_id'], '');
    final status = textValue(row['status']);
    final isInvite = creatorId != userId && status == 'pending';
    final stageNumber = number(row['stage_number']).clamp(1, 500);
    final gameId = textValue(row['game_id'], 'sudoku');
    final participants = _asRows(row['participants']);
    final winnerId = textValue(row['winner_user_id'], '');
    final winner = participants.where(
      (participant) => textValue(participant['user_id'], '') == winnerId,
    );
    final winnerName = winner.isEmpty
        ? '—'
        : textValue(winner.first['display_name'],
            textValue(winner.first['username']));
    final names = participants
        .map((participant) =>
            textValue(participant['display_name'],
                textValue(participant['username'])))
        .join('، ');

    Widget participantResult(Map<String, dynamic> participant) {
      final result = participant['result'] is Map
          ? Map<String, dynamic>.from(participant['result'] as Map)
          : null;
      final name = textValue(
        participant['display_name'],
        textValue(participant['username']),
      );
      if (result == null) {
        return Padding(
          padding: const EdgeInsets.only(top: 4),
          child: Text('• $name: لم يكمل المرحلة بعد'),
        );
      }
      final payload = result['result_payload'] is Map
          ? Map<String, dynamic>.from(result['result_payload'] as Map)
          : <String, dynamic>{};
      return Padding(
        padding: const EdgeInsets.only(top: 4),
        child: Text(
          '• $name: ' +
              number(payload['move_count']).toString() + ' حركة · ' +
              number(payload['error_count']).toString() + ' أخطاء · ' +
              number(payload['elapsed_seconds']).toString() + ' ثانية',
        ),
      );
    }

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'تحدي ' + gameId + ' · المرحلة ' + stageNumber.toString(),
              style: Theme.of(context).textTheme.titleMedium,
            ),
            Text(
              'الحالة: $status · النوع: ' +
                  textValue(row['competition_type']),
            ),
            if (names.isNotEmpty) Text('المشاركون: ' + names),
            if (participants.any((participant) => participant['result'] != null)) ...[
              const SizedBox(height: 8),
              const Text('النتائج الموثّقة:'),
              ...participants.map(participantResult),
            ],
            if (status == 'completed') ...[
              const SizedBox(height: 8),
              Text(
                winnerId.isEmpty || winnerName == '—'
                    ? 'اكتمل التحدي.'
                    : 'الفائز: $winnerName',
                style: Theme.of(context).textTheme.titleSmall,
              ),
            ],
            if (isInvite)
              Row(
                children: [
                  TextButton(
                    onPressed: busy
                        ? null
                        : () => unawaited(respondChallenge(id, false)),
                    child: const Text('رفض'),
                  ),
                  const Spacer(),
                  FilledButton.tonal(
                    onPressed: busy
                        ? null
                        : () => unawaited(respondChallenge(id, true)),
                    child: const Text('قبول التحدي'),
                  ),
                ],
              )
            else if (status == 'accepted' || status == 'in_progress')
              Align(
                alignment: AlignmentDirectional.centerEnd,
                child: FilledButton.tonalIcon(
                  onPressed: () => context.go(
                    '/games/$gameId?stage=$stageNumber',
                  ),
                  icon: const Icon(Icons.play_arrow),
                  label: const Text('ابدأ المرحلة'),
                ),
              )
            else if (status == 'pending')
              const Text('بانتظار قبول الصديق للدعوة.'),
          ],
        ),
      ),
    );
  }

  Widget leaderboardRow(Map<String, dynamic> row) => Card(
    child: ListTile(
      leading: CircleAvatar(child: Text(textValue(row['rank']))),
      title: Text(textValue(row['display_name'], textValue(row['username']))),
      subtitle: Text('المستوى ' + number(row['player_level']).toString() +
          ' · ' + number(row['stages_completed']).toString() + ' مرحلة'),
      trailing: Text(number(row['experience']).toString() + ' XP'),
    ),
  );

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: const Text('الأصدقاء والتحديات'),
      actions: [
        IconButton(onPressed: loading ? null : () => unawaited(load()),
            icon: const Icon(Icons.refresh)),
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
                  Card(child: Padding(
                    padding: const EdgeInsets.all(12),
                    child: Text(message!),
                  )),
                Card(child: Padding(
                  padding: const EdgeInsets.all(12),
                  child: Column(children: [
                    TextField(
                      controller: searchController,
                      textInputAction: TextInputAction.search,
                      onSubmitted: (_) => unawaited(searchPlayers()),
                      decoration: InputDecoration(
                        labelText: 'ابحث باسم اللاعب أو رمز الصداقة',
                        suffixIcon: IconButton(
                          onPressed: busy ? null : () => unawaited(searchPlayers()),
                          icon: const Icon(Icons.search),
                        ),
                      ),
                    ),
                    if (searchResults.isNotEmpty) ...[
                      const SizedBox(height: 10),
                      ...searchResults.map((row) => ListTile(
                        title: Text(textValue(row['display_name'],
                            textValue(row['username']))),
                        subtitle: Text('@' + textValue(row['username']) +
                            ' · ' + textValue(row['friend_code'])),
                        trailing: IconButton(
                          tooltip: 'إرسال طلب صداقة',
                          onPressed: busy ? null : () =>
                              sendRequest(textValue(row['friend_code'])),
                          icon: const Icon(Icons.person_add_alt),
                        ),
                      )),
                    ],
                  ]),
                )),
                section('طلبات الصداقة الواردة'),
                if (incoming.isEmpty)
                  const Text('لا توجد طلبات جديدة.')
                else
                  ...incoming.map((row) => playerTile(row, request: true)),
                if (outgoing.isNotEmpty) ...[
                  section('طلبات الصداقة المرسلة'),
                  ...outgoing.map((row) => Card(
                    child: ListTile(
                      leading: const Icon(Icons.schedule),
                      title: Text(textValue(row['display_name'],
                          textValue(row['username']))),
                      subtitle: const Text('بانتظار الرد'),
                    ),
                  )),
                ],
                section('أصدقائي'),
                if (friends.isEmpty)
                  const Text('أضف أصدقاء باستخدام الاسم أو رمز الصداقة.')
                else
                  ...friends.map(playerTile),
                section('تحديات الأصدقاء'),
                if (challenges.isEmpty)
                  const Text('لا توجد تحديات حالية.')
                else
                  ...challenges.map(challengeCard),
                if (daily != null) ...[
                  section('تحدي اليوم'),
                  Card(child: ListTile(
                    leading: Icon(
                      daily!['entry_status'] == 'completed' ||
                              daily!['entry_status'] == 'claimed'
                          ? Icons.verified
                          : Icons.today,
                    ),
                    title: Text(textValue(daily!['game_id'])),
                    subtitle: Text(
                      'الحالة: ' +
                          textValue(daily!['entry_status'], 'غير مشترك') +
                          ' · المكافأة ' +
                          number(daily!['reward_xp']).toString() + ' XP و' +
                          number(daily!['reward_coins']).toString() + ' عملة',
                    ),
                    trailing: daily!['entry_status'] == 'completed' ||
                            daily!['entry_status'] == 'claimed'
                        ? const Chip(label: Text('مكتمل'))
                        : FilledButton.tonal(
                            onPressed: () => context.go(
                              '/games/' +
                                  textValue(daily!['game_id']) +
                                  '?stage=' +
                                  dailyStageNumber.toString(),
                            ),
                            child: const Text('العب'),
                          ),
                  )),
                ],
                if (weekly != null) ...[
                  section(textValue(weekly!['title_ar'], 'تحدي الأسبوع')),
                  Card(child: ListTile(
                    leading: const Icon(Icons.calendar_view_week),
                    title: Text(textValue(weekly!['description_ar'])),
                    subtitle: Text('الهدف: ' +
                        number(weekly!['target_value']).toString() +
                        ' · المكافأة ' +
                        number(weekly!['reward_coins']).toString() + ' عملة'),
                  )),
                ],
                section('لوحة الترتيب'),
                if (leaderboard.isEmpty)
                  const Text('لا توجد نتائج ترتيب حتى الآن.')
                else
                  ...leaderboard.take(30).map(leaderboardRow),
                const SizedBox(height: 16),
                OutlinedButton.icon(
                  onPressed: () => context.go('/player'),
                  icon: const Icon(Icons.person_outline),
                  label: const Text('العودة إلى ملف اللاعب'),
                ),
              ],
            ),
          ),
  );
}
