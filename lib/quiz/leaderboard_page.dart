import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:go_router/go_router.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../core/maydan_theme.dart';

class LeaderboardPage extends StatefulWidget {
  const LeaderboardPage({this.cloudReady = false, super.key});

  final bool cloudReady;

  @override
  State<LeaderboardPage> createState() => _LeaderboardPageState();
}

class _LeaderboardPageState extends State<LeaderboardPage> {
  late Future<List<Map<String, dynamic>>> _future;
  late Future<Map<String, dynamic>> _seasonFuture;
  bool _dailyMode = false;

  @override
  void initState() {
    super.initState();
    _future = _loadLeaderboard();
    _seasonFuture = _loadSeason();
  }

  Future<Map<String, dynamic>> _loadSeason() async {
    if (!widget.cloudReady) return <String, dynamic>{};
    final raw = await Supabase.instance.client.rpc<dynamic>(
      'get_current_quiz_season_secure',
      params: {'p_limit': 5},
    );
    if (raw is! Map) return <String, dynamic>{};
    return Map<String, dynamic>.from(raw);
  }

  Future<List<Map<String, dynamic>>> _loadLeaderboard() async {
    if (!widget.cloudReady) return <Map<String, dynamic>>[];
    final response = _dailyMode
        ? await Supabase.instance.client.rpc<List<dynamic>>(
            'get_daily_challenge_leaderboard',
            params: {
              'p_challenge_date': null,
              'p_limit': 50,
            },
          )
        : await Supabase.instance.client.rpc<List<dynamic>>(
            'get_quiz_leaderboard',
            params: {'p_limit': 50, 'p_country_code': null},
          );
    return response
        .whereType<Map<String, dynamic>>()
        .map((row) => Map<String, dynamic>.from(row))
        .toList(growable: false);
  }

  Future<void> _refresh() async {
    setState(() {
      _future = _loadLeaderboard();
      _seasonFuture = _loadSeason();
    });
    await Future.wait([_future, _seasonFuture]);
  }

  Widget _seasonCard(Map<String, dynamic> data) {
    final season = Map<String, dynamic>.from(data['season'] as Map<String, dynamic>? ?? <String, dynamic>{});
    final player = Map<String, dynamic>.from(data['player'] as Map<String, dynamic>? ?? <String, dynamic>{});
    final rows = List<Map<String, dynamic>>.from(
      (data['leaderboard'] as List? ?? [])
          .whereType<Map<String, dynamic>>()
          .map((row) => Map<String, dynamic>.from(row)),
    );
    final points = (player['points'] as num?)?.toInt() ?? 0;
    final rank = (player['rank_position'] as num?)?.toInt();
    final next = (player['next_league_points'] as num?)?.toInt() ?? 0;
    final league = player['league']?.toString() ?? 'bronze';
    final leagueTitle = switch (league) {
      'silver' => 'الفضي',
      'gold' => 'الذهبي',
      'platinum' => 'البلاتيني',
      'diamond' => 'الماسي',
      _ => 'البرونزي',
    };
    final floor = switch (league) {
      'silver' => 1000,
      'gold' => 5000,
      'platinum' => 10000,
      'diamond' => 20000,
      _ => 0,
    };
    final ratio = next <= 0
        ? 1.0
        : ((points - floor) / (next - floor)).clamp(0.0, 1.0).toDouble();

    return Container(
      margin: const EdgeInsets.only(bottom: 18),
      padding: const EdgeInsets.all(17),
      decoration: BoxDecoration(
        color: MaydanColors.ink,
        borderRadius: BorderRadius.circular(22),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(children: [
            const Icon(Icons.workspace_premium_rounded, color: MaydanColors.yellow, size: 28),
            const SizedBox(width: 9),
            Expanded(child: Text(
              season['title_ar']?.toString() ?? 'الموسم الحالي',
              style: const TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.w900),
            )),
            Text('الدوري $leagueTitle',
              style: const TextStyle(color: MaydanColors.yellow, fontWeight: FontWeight.w900)),
          ]),
          const SizedBox(height: 10),
          Row(children: [
            Expanded(child: Text('$points نقطة موسمية',
              style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800))),
            Text(rank == null ? 'لم تدخل الترتيب بعد' : 'مركزك #$rank',
              style: const TextStyle(color: Color(0xFFD2D8E4), fontSize: 12)),
          ]),
          if (next > 0) ...[
            const SizedBox(height: 10),
            ClipRRect(
              borderRadius: BorderRadius.circular(10),
              child: LinearProgressIndicator(
                value: ratio,
                minHeight: 8,
                backgroundColor: Colors.white24,
                color: MaydanColors.yellow,
              ),
            ),
            const SizedBox(height: 5),
            Text('باقي ${next - points} نقطة للوصول إلى الدوري التالي',
              style: const TextStyle(color: Color(0xFFD2D8E4), fontSize: 11)),
          ] else
            const Padding(
              padding: EdgeInsets.only(top: 7),
              child: Text('أنت في أعلى دوري لهذا الموسم.',
                style: TextStyle(color: MaydanColors.yellow, fontWeight: FontWeight.w800)),
            ),
          if (rows.isNotEmpty) ...[
            const Divider(height: 22, color: Colors.white24),
            const Text('مقدمة الترتيب الموسمي',
              style: TextStyle(color: Colors.white, fontWeight: FontWeight.w900)),
            const SizedBox(height: 5),
            ...rows.take(3).map((row) => Padding(
              padding: const EdgeInsets.symmetric(vertical: 4),
              child: Row(children: [
                SizedBox(width: 30, child: Text('#${row['rank_position'] ?? '—'}',
                  style: const TextStyle(color: MaydanColors.yellow, fontWeight: FontWeight.w900))),
                Expanded(child: Text(row['display_name']?.toString() ?? 'لاعب',
                  style: const TextStyle(color: Colors.white))),
                Text('${row['points'] ?? 0}',
                  style: const TextStyle(color: Color(0xFFD2D8E4), fontWeight: FontWeight.w800)),
              ]),
            )),
          ],
        ],
      ),
    );
  }

  Widget _seasonSection() {
    if (!widget.cloudReady) return const SizedBox.shrink();
    return FutureBuilder<Map<String, dynamic>>(
      future: _seasonFuture,
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting && !snapshot.hasData) {
          return const Padding(
            padding: EdgeInsets.only(bottom: 16),
            child: LinearProgressIndicator(minHeight: 3),
          );
        }
        if (snapshot.hasError) {
          return const Card(child: ListTile(
            leading: Icon(Icons.cloud_off_rounded),
            title: Text('تعذر تحميل الموسم'),
            subtitle: Text('أعد تحديث الصفحة لعرض نقاط الدوري الموسمي.'),
          ));
        }
        return _seasonCard(snapshot.data ?? <String, dynamic>{});
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: RefreshIndicator(
          onRefresh: _refresh,
          child: ListView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.fromLTRB(20, 22, 20, 28),
            children: [
              Text(
                'لوحة الصدارة',
                style: Theme.of(context).textTheme.displayMedium?.copyWith(fontSize: 31),
              ),
              const SizedBox(height: 6),
              Text(
                'ترتيب اللاعبين بحسب نقاط الخبرة المعتمدة من الخادم.',
                style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                      color: MaydanColors.muted,
                    ),
              ),
              const SizedBox(height: 18),
              _seasonSection(),
              Row(
                children: [
                  Expanded(
                    child: _modeButton(
                      label: 'الترتيب العام',
                      selected: !_dailyMode,
                      onPressed: () => _changeMode(false),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: _modeButton(
                      label: 'تحدي اليوم',
                      selected: _dailyMode,
                      onPressed: () => _changeMode(true),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 18),
              FutureBuilder<List<Map<String, dynamic>>>(
                future: _future,
                builder: (context, snapshot) {
                  if (!widget.cloudReady) return _offlineCard();
                  if (snapshot.connectionState == ConnectionState.waiting &&
                      !snapshot.hasData) {
                    return const Padding(
                      padding: EdgeInsets.symmetric(vertical: 70),
                      child: Center(child: CircularProgressIndicator()),
                    );
                  }
                  if (snapshot.hasError) {
                    return _errorCard();
                  }
                  final rows = snapshot.data ?? <Map<String, dynamic>>[];
                  if (rows.isEmpty) return _emptyCard();
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      _TopThree(
                        rows: rows.take(3).toList(),
                        dailyMode: _dailyMode,
                      ),
                      const SizedBox(height: 24),
                      Text(
                        'أفضل اللاعبين',
                        style: Theme.of(context).textTheme.titleLarge,
                      ),
                      const SizedBox(height: 12),
                      ...rows.skip(3).map(_rankingRow),
                      const SizedBox(height: 12),
                      Center(
                        child: Text(
                          'يظهر هنا اللاعبون الذين سمحوا بعرض ملفاتهم العامة.',
                          textAlign: TextAlign.center,
                          style: Theme.of(context).textTheme.bodySmall,
                        ),
                      ),
                    ],
                  );
                },
              ),
              const SizedBox(height: 18),
              if (widget.cloudReady)
                OutlinedButton.icon(
                  onPressed: () => unawaited(_refresh()),
                  icon: const Icon(Icons.refresh_rounded),
                  label: const Text('تحديث الترتيب'),
                )
              else
                FilledButton.icon(
                  onPressed: () => context.push('/account'),
                  icon: const Icon(Icons.login_rounded),
                  label: const Text('تسجيل الدخول بعد الاتصال بالخادم'),
                ),
            ],
          ),
        ),
      ),
    );
  }

  void _changeMode(bool daily) {
    if (_dailyMode == daily) return;
    setState(() {
      _dailyMode = daily;
      _future = _loadLeaderboard();
    });
  }

  Widget _modeButton({
    required String label,
    required bool selected,
    required VoidCallback onPressed,
  }) {
    return selected
        ? FilledButton(
            onPressed: onPressed,
            child: Text(label),
          )
        : OutlinedButton(
            onPressed: onPressed,
            child: Text(label),
          );
  }

  Widget _offlineCard() {
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: MaydanColors.ink,
        borderRadius: BorderRadius.circular(23),
      ),
      child: const Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(Icons.cloud_off_rounded, color: MaydanColors.yellow, size: 31),
          SizedBox(height: 13),
          Text(
            'الترتيب غير متصل',
            style: TextStyle(color: Colors.white, fontSize: 21, fontWeight: FontWeight.w900),
          ),
          SizedBox(height: 7),
          Text(
            'لوحة الصدارة تحتاج اتصالًا بخادم مِيدان. يمكنك مواصلة التدريب المحلي، ولن نخلط نقاط الضيف بنتائج الترتيب العام.',
            style: TextStyle(color: Color(0xFFD2D8E4), height: 1.55),
          ),
        ],
      ),
    );
  }

  Widget _errorCard() {
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: const Color(0xFFFFE9E3),
        borderRadius: BorderRadius.circular(19),
      ),
      child: Column(
        children: [
          const Icon(Icons.cloud_off_rounded, color: MaydanColors.danger, size: 30),
          const SizedBox(height: 10),
          const Text(
            'تعذر تحميل الترتيب من الخادم.',
            textAlign: TextAlign.center,
            style: TextStyle(color: MaydanColors.danger, fontWeight: FontWeight.w800),
          ),
          const SizedBox(height: 12),
          FilledButton.tonal(
            onPressed: () => unawaited(_refresh()),
            child: const Text('إعادة المحاولة'),
          ),
        ],
      ),
    );
  }

  Widget _emptyCard() {
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: MaydanColors.ink,
        borderRadius: BorderRadius.circular(23),
      ),
      child: const Column(
        children: [
          Icon(Icons.emoji_events_outlined, color: MaydanColors.yellow, size: 39),
          SizedBox(height: 12),
          Text(
            'لم يظهر لاعبون في الترتيب بعد',
            style: TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.w900),
          ),
          SizedBox(height: 7),
          Text(
            'ستظهر النتائج بعد إكمال اللاعبين مسابقات متصلة والسماح بعرض ملفاتهم العامة.',
            textAlign: TextAlign.center,
            style: TextStyle(color: Color(0xFFD2D8E4), height: 1.5),
          ),
        ],
      ),
    );
  }

  Widget _rankingRow(Map<String, dynamic> row) {
    final rank = (row['rank_position'] as num?)?.toInt() ?? 0;
    final name = row['display_name']?.toString() ?? 'لاعب ميدان';
    final username = row['username']?.toString() ?? '';
    final xp = ((row[_dailyMode ? 'score' : 'total_xp'] as num?)?.toInt() ?? 0);
    final quizzes = (row['total_quizzes'] as num?)?.toInt() ?? 0;
    final detail = _dailyMode
        ? ((row['correct_count'] as num?)?.toInt() ?? 0).toString() + ' إجابات صحيحة'
        : quizzes.toString() + ' مسابقات';
    final country = row['country_code']?.toString().trim() ?? '';
    return Container(
      margin: const EdgeInsets.only(bottom: 9),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: MaydanColors.line),
      ),
      child: Row(
        children: [
          SizedBox(
            width: 32,
            child: Text(
              rank.toString(),
              textAlign: TextAlign.center,
              style: const TextStyle(
                color: MaydanColors.muted,
                fontWeight: FontWeight.w900,
                fontSize: 15,
              ),
            ),
          ),
          const SizedBox(width: 9),
          CircleAvatar(
            radius: 20,
            backgroundColor: MaydanColors.blue.withValues(alpha: 0.12),
            child: const Icon(Icons.person_rounded, color: MaydanColors.blue, size: 22),
          ),
          const SizedBox(width: 11),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(name, style: const TextStyle(fontWeight: FontWeight.w900)),
                const SizedBox(height: 2),
                Text(
                  [if (username.isNotEmpty) '@$username', if (country.isNotEmpty) country]
                      .join(' · '),
                  style: const TextStyle(color: MaydanColors.muted, fontSize: 10),
                ),
                const SizedBox(height: 2),
                Text(
                  detail,
                  style: const TextStyle(color: MaydanColors.muted, fontSize: 10),
                ),
              ],
            ),
          ),
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Text(
                xp.toString(),
                style: const TextStyle(
                  color: MaydanColors.ink,
                  fontSize: 16,
                  fontWeight: FontWeight.w900,
                ),
              ),
              Text(
                _dailyMode ? 'نقطة' : 'XP',
                style: const TextStyle(
                  color: MaydanColors.coral,
                  fontSize: 9,
                  fontWeight: FontWeight.w900,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _TopThree extends StatelessWidget {
  const _TopThree({
    required this.rows,
    required this.dailyMode,
  });
  final List<Map<String, dynamic>> rows;
  final bool dailyMode;

  int _points(Map<String, dynamic> row) =>
      (row[dailyMode ? 'score' : 'total_xp'] as num?)?.toInt() ?? 0;

  @override
  Widget build(BuildContext context) {
    if (rows.length < 3) {
      return Column(
        children: rows
            .map(
              (row) => _PodiumCompactRow(
                row: row,
                points: _points(row),
                dailyMode: dailyMode,
              ),
            )
            .toList(),
      );
    }
    final podium = [rows[1], rows[0], rows[2]];
    const colors = [MaydanColors.blue, MaydanColors.yellow, MaydanColors.coral];
    const heights = [112.0, 142.0, 96.0];
    return Container(
      padding: const EdgeInsets.fromLTRB(13, 18, 13, 15),
      decoration: BoxDecoration(
        color: MaydanColors.ink,
        borderRadius: BorderRadius.circular(23),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: List.generate(podium.length, (index) {
          final row = podium[index];
          final rank = (row['rank_position'] as num?)?.toInt() ?? 0;
          final name = row['display_name']?.toString() ?? 'لاعب';
          final xp = _points(row);
          final color = colors[index];
          return Expanded(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 4),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  Icon(
                    rank == 1 ? Icons.emoji_events_rounded : Icons.person_rounded,
                    color: rank == 1 ? MaydanColors.yellow : Colors.white70,
                    size: rank == 1 ? 26 : 21,
                  ),
                  const SizedBox(height: 6),
                  Text(
                    name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 11,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  Text(
                    xp.toString() + (dailyMode ? ' نقطة' : ' XP'),
                    style: const TextStyle(color: Color(0xFFD5DCE7), fontSize: 10),
                  ),
                  const SizedBox(height: 8),
                  Container(
                    height: heights[index],
                    alignment: Alignment.topCenter,
                    padding: const EdgeInsets.only(top: 10),
                    decoration: BoxDecoration(
                      color: color,
                      borderRadius: const BorderRadius.vertical(top: Radius.circular(12)),
                    ),
                    child: Text(
                      rank.toString(),
                      style: const TextStyle(
                        color: MaydanColors.ink,
                        fontSize: 25,
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          );
        }),
      ),
    );
  }
}

class _PodiumCompactRow extends StatelessWidget {
  const _PodiumCompactRow({
    required this.row,
    required this.points,
    required this.dailyMode,
  });
  final Map<String, dynamic> row;
  final int points;
  final bool dailyMode;

  @override
  Widget build(BuildContext context) {
    final rank = (row['rank_position'] as num?)?.toInt() ?? 0;
    final name = row['display_name']?.toString() ?? 'لاعب ميدان';
    final xp = points;
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 12),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(14),
      ),
      child: Row(
        children: [
          Text(
            rank.toString(),
            style: const TextStyle(
              color: MaydanColors.yellow,
              fontWeight: FontWeight.w900,
            ),
          ),
          const SizedBox(width: 11),
          Expanded(
            child: Text(
              name,
              style: const TextStyle(
                color: Colors.white,
                fontWeight: FontWeight.w800,
              ),
            ),
          ),
          Text(
            '$xp ${dailyMode ? 'نقطة' : 'XP'}',
            style: const TextStyle(
              color: Color(0xFFD5DCE7),
              fontWeight: FontWeight.w800,
            ),
          ),
        ],
      ),
    );
  }
}
