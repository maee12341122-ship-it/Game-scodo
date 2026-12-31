import 'dart:convert';

import 'package:drift/drift.dart' hide Column;
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/bootstrap/app_bootstrap.dart';
import '../../../core/database/app_database.dart';

class StageMapPage extends StatefulWidget {
  const StageMapPage({super.key, required this.gameId});

  final String gameId;

  @override
  State<StageMapPage> createState() => _StageMapPageState();
}

class _StageMapPageState extends State<StageMapPage> {
  late Future<Map<int, String>> _difficultyFuture;

  static const Map<String, ({String ar, String en, IconData icon})> _games = {
    'sudoku': (ar: 'سودوكو', en: 'Sudoku', icon: Icons.grid_4x4),
    'nonogram': (ar: 'نونوجرام', en: 'Nonogram', icon: Icons.palette_outlined),
    'memory_match': (ar: 'تطابق الذاكرة', en: 'Memory Match', icon: Icons.extension),
    'sokoban': (ar: 'سوكوبان', en: 'Sokoban', icon: Icons.inventory_2_outlined),
    'futoshiki': (ar: 'فوتوشيكي', en: 'Futoshiki', icon: Icons.compare_arrows),
    'kakuro': (ar: 'كاكورو', en: 'Kakuro', icon: Icons.calculate_outlined),
    'shikaku': (ar: 'شيكاكو', en: 'Shikaku', icon: Icons.crop_square),
    'battleships': (ar: 'السفن الحربية', en: 'Battleships', icon: Icons.directions_boat),
    'skyscrapers': (ar: 'ناطحات السحاب', en: 'Skyscrapers', icon: Icons.location_city),
    'rush_hour': (ar: 'ساعة الذروة', en: 'Rush Hour', icon: Icons.directions_car),
    'laser_lab': (ar: 'مختبر الليزر', en: 'Laser Lab', icon: Icons.bolt),
    'tangram': (ar: 'تانغرام', en: 'Tangram', icon: Icons.change_history),
  };

  @override
  void initState() {
    super.initState();
    _difficultyFuture = _loadDifficulties();
  }

  @override
  void didUpdateWidget(covariant StageMapPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.gameId != widget.gameId) {
      _difficultyFuture = _loadDifficulties();
    }
  }

  Future<Map<int, String>> _readDifficultyCache() async {
    final key = 'stage_difficulty_cache:' + widget.gameId;
    final row = await (AppBootstrap.database.select(
      AppBootstrap.database.localUserSettings,
    )..where((setting) => setting.settingKey.equals(key)))
        .getSingleOrNull();
    if (row == null) return <int, String>{};

    try {
      final decoded = jsonDecode(row.settingValue) as Map<String, dynamic>;
      final values = decoded['difficulties'] as Map<String, dynamic>? ??
          <String, dynamic>{};
      final result = <int, String>{};
      for (final entry in values.entries) {
        final stageNumber = int.tryParse(entry.key);
        final difficulty = entry.value?.toString();
        if (stageNumber != null &&
            stageNumber >= 1 &&
            stageNumber <= 500 &&
            difficulty != null &&
            difficulty.isNotEmpty) {
          result[stageNumber] = difficulty;
        }
      }
      return result;
    } on Object {
      return <int, String>{};
    }
  }

  Future<Map<int, String>> _loadDifficulties() async {
    final cached = await _readDifficultyCache();
    if (!AppBootstrap.isSupabaseInitialized) return cached;

    try {
      final client = Supabase.instance.client;
      final catalog = await client
          .from('game_catalog')
          .select('content_version')
          .eq('game_id', widget.gameId)
          .maybeSingle();
      final version = (catalog?['content_version'] as num?)?.toInt();
      if (version == null) return cached;

      final rows = await client
          .from('game_stage_catalog')
          .select('stage_number,difficulty')
          .eq('game_id', widget.gameId)
          .eq('content_version', version)
          .eq('validation_status', 'published');

      final result = <int, String>{};
      for (final row in rows) {
        final stageNumber = (row['stage_number'] as num?)?.toInt();
        final difficulty = row['difficulty']?.toString();
        if (stageNumber != null &&
            stageNumber >= 1 &&
            stageNumber <= 500 &&
            difficulty != null &&
            difficulty.isNotEmpty) {
          result[stageNumber] = difficulty;
        }
      }

      final cachePayload = jsonEncode(<String, Object?>{
        'content_version': version,
        'difficulties': <String, String>{
          for (final entry in result.entries)
            entry.key.toString(): entry.value,
        },
      });
      final key = 'stage_difficulty_cache:' + widget.gameId;
      await AppBootstrap.database.into(
        AppBootstrap.database.localUserSettings,
      ).insertOnConflictUpdate(
        LocalUserSettingsCompanion.insert(
          settingKey: key,
          settingValue: cachePayload,
          updatedAt: DateTime.now().toUtc(),
        ),
      );
      return result;
    } on Object catch (error, stackTrace) {
      debugPrint('MIND ORBIT stage difficulty cache used: $error\n$stackTrace');
      return cached;
    }
  }

  String _difficultyLabel(String? value, bool isArabic) {
    return switch (value) {
      'beginner' => isArabic ? 'مبتدئ' : 'Beginner',
      'easy' => isArabic ? 'سهل' : 'Easy',
      'medium' => isArabic ? 'متوسط' : 'Medium',
      'advanced' => isArabic ? 'متقدم' : 'Advanced',
      'expert' => isArabic ? 'خبير' : 'Expert',
      _ => '',
    };
  }

  @override
  Widget build(BuildContext context) {
    final game = _games[widget.gameId];
    final isArabic = Localizations.localeOf(context).languageCode == 'ar';
    if (game == null) {
      return Directionality(
        textDirection: isArabic ? TextDirection.rtl : TextDirection.ltr,
        child: Scaffold(
          appBar: AppBar(title: Text(isArabic ? 'المراحل' : 'Stages')),
          body: Center(
            child: Text(isArabic ? 'اللعبة غير موجودة.' : 'Game not found.'),
          ),
        ),
      );
    }

    return Directionality(
      textDirection: isArabic ? TextDirection.rtl : TextDirection.ltr,
      child: Scaffold(
        appBar: AppBar(
          title: Text(isArabic ? game.ar : game.en),
          actions: <Widget>[
            IconButton(
              tooltip: isArabic ? 'العودة للألعاب' : 'Back to games',
              onPressed: () => context.go('/'),
              icon: const Icon(Icons.grid_view_rounded),
            ),
          ],
        ),
        body: Column(
          children: <Widget>[
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
              child: Card(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Row(
                    children: <Widget>[
                      CircleAvatar(
                        radius: 24,
                        child: Icon(game.icon),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: <Widget>[
                            Text(isArabic ? '500 مرحلة' : '500 stages'),
                            const SizedBox(height: 4),
                            Text(
                              isArabic
                                  ? 'اختر رقماً لبدء المرحلة أو استكمالها.'
                                  : 'Choose a stage to start or continue.',
                            ),
                          ],
                        ),
                      ),
                      const Text('1–500'),
                    ],
                  ),
                ),
              ),
            ),
            Expanded(
              child: FutureBuilder<Map<int, String>>(
                future: _difficultyFuture,
                builder: (context, snapshot) {
                  final difficulties = snapshot.data ?? <int, String>{};
                  return LayoutBuilder(
                    builder: (context, constraints) {
                      final columns = constraints.maxWidth >= 900
                          ? 10
                          : constraints.maxWidth >= 600
                              ? 8
                              : 5;
                      return GridView.builder(
                        padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
                        itemCount: 500,
                        gridDelegate:
                            SliverGridDelegateWithFixedCrossAxisCount(
                          crossAxisCount: columns,
                          mainAxisSpacing: 8,
                          crossAxisSpacing: 8,
                          childAspectRatio: 1,
                        ),
                        itemBuilder: (context, index) {
                          final stage = index + 1;
                          final difficulty = _difficultyLabel(
                            difficulties[stage],
                            isArabic,
                          );
                          return Material(
                            color: Theme.of(context)
                                .colorScheme
                                .surfaceContainerHighest,
                            borderRadius: BorderRadius.circular(12),
                            child: InkWell(
                              borderRadius: BorderRadius.circular(12),
                              onTap: () => context.go(
                                '/games/' + widget.gameId + '?stage=' +
                                    stage.toString(),
                              ),
                              child: Column(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: <Widget>[
                                  Text(
                                    stage.toString(),
                                    style: Theme.of(context)
                                        .textTheme
                                        .titleMedium
                                        ?.copyWith(
                                          fontWeight: FontWeight.bold,
                                        ),
                                  ),
                                  if (difficulty.isNotEmpty) ...[
                                    const SizedBox(height: 2),
                                    Text(
                                      difficulty,
                                      style: Theme.of(context)
                                          .textTheme
                                          .labelSmall,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                  ],
                                ],
                              ),
                            ),
                          );
                        },
                      );
                    },
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}
