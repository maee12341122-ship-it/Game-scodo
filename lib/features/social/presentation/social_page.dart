import 'dart:async';

import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/bootstrap/app_bootstrap.dart';
import '../../games/presentation/game_text.dart';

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

  bool get isArabic => Localizations.localeOf(context).languageCode == 'ar';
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
        message = gameText(context, 'يلزم تسجيل الدخول لإدارة الأصدقاء والتحديات.', 'Sign in to manage friends and challenges.');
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
        message = gameText(context, 'تعذر تحميل الأصدقاء أو الترتيب. تحقق من الاتصال.', 'Could not load friends or rankings. Check your connection.');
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
      setState(() => message = gameText(context, 'أدخل ثلاثة أحرف على الأقل أو رمز الصداقة.', 'Enter at least three characters or a friend code.'));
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
      if (mounted) setState(() => message = gameText(context, 'تعذر البحث عن اللاعب.', 'Could not find the player.'));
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
      if (mounted) setState(() => message = gameText(context, 'تم إرسال طلب الصداقة.', 'Friend request sent.'));
    } catch (_) {
      if (mounted) setState(() => message = gameText(context, 'تعذر إرسال الطلب؛ ربما أنتم أصدقاء بالفعل أو يوجد طلب قائم.', 'Could not send the request. You may already be friends or have a pending request.'));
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
      if (mounted) setState(() => message = gameText(context, 'تعذر تحديث طلب الصداقة.', 'Could not update the friend request.'));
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
      if (mounted) setState(() => message = gameText(context, 'تعذر إزالة الصديق.', 'Could not remove the friend.'));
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
      if (mounted) setState(() => message = gameText(context, 'تم حظر اللاعب وإزالة الصداقة.', 'Player blocked and removed from friends.'));
    } catch (_) {
      if (mounted) setState(() => message = gameText(context, 'تعذر حظر اللاعب.', 'Could not block the player.'));
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  String gameLabel(String id) => switch (id) {
        'sudoku' => gameText(context, 'سودوكو', 'Sudoku'),
        'nonogram' => gameText(context, 'نونوجرام', 'Nonogram'),
        'memory_match' => gameText(context, 'تطابق الذاكرة', 'Memory Match'),
        'sokoban' => gameText(context, 'سوكوبان', 'Sokoban'),
        'futoshiki' => gameText(context, 'فوتوشيكي', 'Futoshiki'),
        'kakuro' => gameText(context, 'كاكورو', 'Kakuro'),
        'shikaku' => gameText(context, 'شيكاكو', 'Shikaku'),
        'battleships' => gameText(context, 'السفن الحربية', 'Battleships'),
        'skyscrapers' => gameText(context, 'ناطحات السحاب', 'Skyscrapers'),
        'rush_hour' => gameText(context, 'ساعة الذروة', 'Rush Hour'),
        'laser_lab' => gameText(context, 'مختبر الليزر', 'Laser Lab'),
        'tangram' => gameText(context, 'تانغرام', 'Tangram'),
        _ => id,
      };

  String difficultyLabel(String difficulty) => switch (difficulty) {
        'beginner' => gameText(context, 'مبتدئ', 'Beginner'),
        'easy' => gameText(context, 'سهل', 'Easy'),
        'medium' => gameText(context, 'متوسط', 'Medium'),
        'advanced' => gameText(context, 'متقدم', 'Advanced'),
        'expert' => gameText(context, 'خبير', 'Expert'),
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
        title: Text(gameText(context, 'اختر لعبة التحدي', 'Choose a challenge game')),
        content: SizedBox(
          width: 360,
          child: ListView(
            shrinkWrap: true,
            children: availableGames.entries.map((entry) {
              return ListTile(
                leading: const Icon(Icons.extension_outlined),
                title: Text(gameLabel(entry.key)),
                subtitle: Text(gameText(context, 'بعدها تختار مرحلة من الحزمة الحالية.', 'Then choose a stage from the current pack.')),
                trailing: const Icon(Icons.chevron_left),
                onTap: () => Navigator.of(dialogContext).pop(entry.value),
              );
            }).toList(),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: Text(gameText(context, 'إلغاء', 'Cancel')),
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
        title: Text(gameText(context, 'اختر مرحلة ${gameLabel(gameId)}', 'Choose a ${gameLabel(gameId)} stage')),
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
            child: Text(gameText(context, 'إلغاء', 'Cancel')),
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
            gameText(context, 'تم إرسال تحدي ${gameLabel(gameId)} · المرحلة ${number(selectedStage['stage_number'])}.', '${gameLabel(gameId)} challenge sent · Stage ${number(selectedStage['stage_number'])}.'));
      }
    } on PostgrestException catch (error) {
      if (mounted) {
        final details = error.message;
        setState(() {
          message = details.contains('challenge_stage_locked')
              ? gameText(context, 'لا يمكن إنشاء هذا التحدي قبل أن تكون المرحلة مفتوحة لدى الطرفين. اختر مرحلة يستطيع كلا اللاعبين الوصول إليها.', 'Both players must have unlocked this stage before creating a challenge. Choose a stage both players can access.')
              : details.contains('selected_stage_already_completed')
                  ? gameText(context, 'أكمل أحد الطرفين هذه المرحلة من قبل. اختر مرحلة أخرى.', 'One of the players has already completed this stage. Choose another stage.')
                  : details.contains('selected_stage_already_in_active_challenge')
                      ? gameText(context, 'هذه المرحلة مستخدمة في تحدٍ نشط مع أحد الطرفين.', 'This stage is already used in an active challenge with one of the players.')
                      : gameText(context, 'تعذر إرسال التحدي. تأكد من وجود صداقة نشطة واختر مرحلة متاحة.', 'Could not send the challenge. Make sure you are active friends and choose an available stage.');
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() => message =
            gameText(context, 'تعذر إرسال التحدي. تحقق من الاتصال ومن حالة المرحلة المختارة.', 'Could not send the challenge. Check your connection and the selected stage.'));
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
      if (mounted) setState(() => message = gameText(context, 'تعذر تحديث التحدي.', 'Could not update the challenge.'));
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
                gameText(context, ' · المستوى ', ' · Level ') + number(row['player_level']).toString()),
            if (row['friend_code'] != null)
              Text(gameText(context, 'الرمز: ', 'Code: ') + textValue(row['friend_code']),
                  style: Theme.of(context).textTheme.labelSmall),
          ],
        )),
        if (request)
          Wrap(children: [
            IconButton(
              tooltip: gameText(context, 'قبول', 'Accept'),
              onPressed: busy ? null : () => unawaited(respondRequest(
                  textValue(row['request_id']), true)),
              icon: const Icon(Icons.check_circle_outline),
            ),
            IconButton(
              tooltip: gameText(context, 'رفض', 'Decline'),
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
            itemBuilder: (_) => [
              PopupMenuItem(value: 'challenge', child: Text(gameText(context, 'تحدي', 'Challenge'))),
              PopupMenuItem(value: 'remove', child: Text(gameText(context, 'إزالة صديق', 'Remove friend'))),
              PopupMenuItem(value: 'block', child: Text(gameText(context, 'حظر', 'Block'))),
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
        .join(isArabic ? '، ' : ', ');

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
          child: Text(gameText(context, '• $name: لم يكمل المرحلة بعد', '• $name: has not completed the stage yet')),
        );
      }
      final payload = result['result_payload'] is Map
          ? Map<String, dynamic>.from(result['result_payload'] as Map)
          : <String, dynamic>{};
      return Padding(
        padding: const EdgeInsets.only(top: 4),
        child: Text(
          '• $name: ' +
              number(payload['move_count']).toString() + gameText(context, ' حركة · ', ' moves · ') +
              number(payload['error_count']).toString() + gameText(context, ' أخطاء · ', ' mistakes · ') +
              number(payload['elapsed_seconds']).toString() + gameText(context, ' ثانية', ' seconds'),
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
              gameText(context, 'تحدي ', 'Challenge ') + gameId + gameText(context, ' · المرحلة ', ' · Stage ') + stageNumber.toString(),
              style: Theme.of(context).textTheme.titleMedium,
            ),
            Text(
              gameText(context, 'الحالة: $status · النوع: ', 'Status: $status · Type: ') +
                  textValue(row['competition_type']),
            ),
            if (names.isNotEmpty) Text(gameText(context, 'المشاركون: ', 'Participants: ') + names),
            if (participants.any((participant) => participant['result'] != null)) ...[
              const SizedBox(height: 8),
              Text(gameText(context, 'النتائج الموثّقة:', 'Verified results:')),
              ...participants.map(participantResult),
            ],
            if (status == 'completed') ...[
              const SizedBox(height: 8),
              Text(
                winnerId.isEmpty || winnerName == '—'
                    ? gameText(context, 'اكتمل التحدي.', 'Challenge completed.')
                    : gameText(context, 'الفائز: $winnerName', 'Winner: $winnerName'),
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
                    child: Text(gameText(context, 'رفض', 'Decline')),
                  ),
                  const Spacer(),
                  FilledButton.tonal(
                    onPressed: busy
                        ? null
                        : () => unawaited(respondChallenge(id, true)),
                    child: Text(gameText(context, 'قبول التحدي', 'Accept challenge')),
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
                  label: Text(gameText(context, 'ابدأ المرحلة', 'Start stage')),
                ),
              )
            else if (status == 'pending')
              Text(gameText(context, 'بانتظار قبول الصديق للدعوة.', 'Waiting for your friend to accept the invitation.')),
          ],
        ),
      ),
    );
  }

  Widget leaderboardRow(Map<String, dynamic> row) => Card(
    child: ListTile(
      leading: CircleAvatar(child: Text(textValue(row['rank']))),
      title: Text(textValue(row['display_name'], textValue(row['username']))),
      subtitle: Text(gameText(context, 'المستوى ', 'Level ') + number(row['player_level']).toString() +
          ' · ' + number(row['stages_completed']).toString() + gameText(context, ' مرحلة', ' stages')),
      trailing: Text(number(row['experience']).toString() + ' XP'),
    ),
  );

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: Text(gameText(context, 'الأصدقاء والتحديات', 'Friends & challenges')),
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
                        labelText: gameText(context, 'ابحث باسم اللاعب أو رمز الصداقة', 'Search by player name or friend code'),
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
                          tooltip: gameText(context, 'إرسال طلب صداقة', 'Send friend request'),
                          onPressed: busy ? null : () =>
                              sendRequest(textValue(row['friend_code'])),
                          icon: const Icon(Icons.person_add_alt),
                        ),
                      )),
                    ],
                  ]),
                )),
                section(gameText(context, 'طلبات الصداقة الواردة', 'Incoming friend requests')),
                if (incoming.isEmpty)
                  Text(gameText(context, 'لا توجد طلبات جديدة.', 'There are no new requests.'))
                else
                  ...incoming.map((row) => playerTile(row, request: true)),
                if (outgoing.isNotEmpty) ...[
                  section(gameText(context, 'طلبات الصداقة المرسلة', 'Sent friend requests')),
                  ...outgoing.map((row) => Card(
                    child: ListTile(
                      leading: const Icon(Icons.schedule),
                      title: Text(textValue(row['display_name'],
                          textValue(row['username']))),
                      subtitle: Text(gameText(context, 'بانتظار الرد', 'Waiting for a response')),
                    ),
                  )),
                ],
                section(gameText(context, 'أصدقائي', 'My friends')),
                if (friends.isEmpty)
                  Text(gameText(context, 'أضف أصدقاء باستخدام الاسم أو رمز الصداقة.', 'Add friends by name or friend code.'))
                else
                  ...friends.map(playerTile),
                section(gameText(context, 'تحديات الأصدقاء', 'Friend challenges')),
                if (challenges.isEmpty)
                  Text(gameText(context, 'لا توجد تحديات حالية.', 'There are no active challenges.'))
                else
                  ...challenges.map(challengeCard),
                if (daily != null) ...[
                  section(gameText(context, 'تحدي اليوم', 'Daily challenge')),
                  Card(child: ListTile(
                    leading: Icon(
                      daily!['entry_status'] == 'completed' ||
                              daily!['entry_status'] == 'claimed'
                          ? Icons.verified
                          : Icons.today,
                    ),
                    title: Text(gameLabel(textValue(daily!['game_id']))),
                    subtitle: Text(
                      gameText(context, 'الحالة: ', 'Status: ') +
                          textValue(daily!['entry_status'], gameText(context, 'غير مشترك', 'Not joined')) +
                          gameText(context, ' · المكافأة ', ' · Reward ') +
                          number(daily!['reward_xp']).toString() + gameText(context, ' XP و', ' XP and ') +
                          number(daily!['reward_coins']).toString() + gameText(context, ' عملة', ' coins'),
                    ),
                    trailing: daily!['entry_status'] == 'completed' ||
                            daily!['entry_status'] == 'claimed'
                        ? Chip(label: Text(gameText(context, 'مكتمل', 'Completed')))
                        : FilledButton.tonal(
                            onPressed: () => context.go(
                              '/games/' +
                                  textValue(daily!['game_id']) +
                                  '?stage=' +
                                  dailyStageNumber.toString(),
                            ),
                            child: Text(gameText(context, 'العب', 'Play')),
                          ),
                  )),
                ],
                if (weekly != null) ...[
                  section(textValue(isArabic ? weekly!['title_ar'] : weekly!['title_en'], gameText(context, 'تحدي الأسبوع', 'Weekly challenge'))),
                  Card(child: ListTile(
                    leading: const Icon(Icons.calendar_view_week),
                    title: Text(textValue(isArabic ? weekly!['description_ar'] : weekly!['description_en'], textValue(isArabic ? weekly!['description_en'] : weekly!['description_ar']))),
                    subtitle: Text(gameText(context, 'الهدف: ', 'Goal: ') +
                        number(weekly!['target_value']).toString() +
                        gameText(context, ' · المكافأة ', ' · Reward ') +
                        number(weekly!['reward_coins']).toString() + gameText(context, ' عملة', ' coins')),
                  )),
                ],
                section(gameText(context, 'لوحة الترتيب', 'Leaderboard')),
                if (leaderboard.isEmpty)
                  Text(gameText(context, 'لا توجد نتائج ترتيب حتى الآن.', 'There are no leaderboard results yet.'))
                else
                  ...leaderboard.take(30).map(leaderboardRow),
                const SizedBox(height: 16),
                OutlinedButton.icon(
                  onPressed: () => context.go('/player'),
                  icon: const Icon(Icons.person_outline),
                  label: Text(gameText(context, 'العودة إلى ملف اللاعب', 'Back to player profile')),
                ),
              ],
            ),
          ),
  );
}
