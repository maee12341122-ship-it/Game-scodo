import 'dart:convert';

import 'package:drift/drift.dart' hide Column;
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/bootstrap/app_bootstrap.dart';
import '../../../core/database/app_database.dart';
import '../domain/stage_unlock_progress.dart';

class StageMapPage extends StatefulWidget {
  const StageMapPage({super.key, required this.gameId});

  final String gameId;

  @override
  State<StageMapPage> createState() => _StageMapPageState();
}

class _StageMapPageState extends State<StageMapPage> {
  late Future<_StageMapData> _stageMapFuture;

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
    _stageMapFuture = _loadStageMapData();
  }

  @override
  void didUpdateWidget(covariant StageMapPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.gameId != widget.gameId) {
      _stageMapFuture = _loadStageMapData();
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

  Future<_StageMapData> _loadStageMapData() async {
    final difficulties = await _loadDifficulties();
    final progress = await _loadStageProgress();
    return _StageMapData(
      difficulties: difficulties,
      progress: progress,
    );
  }

  Future<StageUnlockProgress> _loadStageProgress() async {
    if (!AppBootstrap.isSupabaseInitialized ||
        Supabase.instance.client.auth.currentUser == null) {
      final row = await (AppBootstrap.database.select(
        AppBootstrap.database.localGameProgress,
      )..where((progress) => progress.gameId.equals(widget.gameId)))
          .getSingleOrNull();
      if (row == null) return StageUnlockProgress();
      return StageUnlockProgress(
        currentStageNumber: row.currentStageNumber,
        completedStages: row.completedStages,
      );
    }

    final client = Supabase.instance.client;
    final userId = client.auth.currentUser!.id;
    final cached = await _readAccountProgressCache(userId);
    try {
      final remote = await client
          .from('user_game_progress')
          .select('current_stage_number,completed_stages')
          .eq('user_id', userId)
          .eq('game_id', widget.gameId)
          .maybeSingle();

      final progress = StageUnlockProgress(
        currentStageNumber:
            (remote?['current_stage_number'] as num?)?.toInt() ?? 1,
        completedStages:
            (remote?['completed_stages'] as num?)?.toInt() ?? 0,
      );
      try {
        await _saveAccountProgressCache(userId, progress);
      } on Object catch (cacheError) {
        debugPrint('MIND ORBIT progress cache write skipped: $cacheError');
      }
      return progress;
    } on Object catch (error, stackTrace) {
      debugPrint('MIND ORBIT account progress cache used: $error\n$stackTrace');
      return cached ?? StageUnlockProgress();
    }
  }

  Future<StageUnlockProgress?> _readAccountProgressCache(
    String userId,
  ) async {
    final key = 'stage_progress_cache:' + userId + ':' + widget.gameId;
    final row = await (AppBootstrap.database.select(
      AppBootstrap.database.localUserSettings,
    )..where((setting) => setting.settingKey.equals(key)))
        .getSingleOrNull();
    if (row == null) return null;
    try {
      final payload = jsonDecode(row.settingValue) as Map<String, dynamic>;
      return StageUnlockProgress(
        currentStageNumber:
            (payload['current_stage_number'] as num?)?.toInt() ?? 1,
        completedStages:
            (payload['completed_stages'] as num?)?.toInt() ?? 0,
      );
    } on Object {
      return null;
    }
  }

  Future<void> _saveAccountProgressCache(
    String userId,
    StageUnlockProgress progress,
  ) async {
    final key = 'stage_progress_cache:' + userId + ':' + widget.gameId;
    final payload = jsonEncode(<String, Object?>{
      'current_stage_number': progress.currentStageNumber,
      'completed_stages': progress.completedStages,
    });
    await AppBootstrap.database.into(
      AppBootstrap.database.localUserSettings,
    ).insertOnConflictUpdate(
      LocalUserSettingsCompanion.insert(
        settingKey: key,
        settingValue: payload,
        updatedAt: DateTime.now().toUtc(),
      ),
    );
  }

  void _refreshStageMap() {
    setState(() {
      _stageMapFuture = _loadStageMapData();
    });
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
              tooltip: isArabic ? 'تحديث التقدم' : 'Refresh progress',
              onPressed: _refreshStageMap,
              icon: const Icon(Icons.refresh),
            ),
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
                        child: FutureBuilder<_StageMapData>(
                          future: _stageMapFuture,
                          builder: (context, snapshot) {
                            final progress =
                                snapshot.data?.progress ?? StageUnlockProgress();
                            return Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: <Widget>[
                                Text(isArabic ? '500 مرحلة' : '500 stages'),
                                const SizedBox(height: 4),
                                Text(
                                  isArabic
                                      ? 'المكتمل: ${progress.completedStages}/500'
                                      : 'Completed: ${progress.completedStages}/500',
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  isArabic
                                      ? 'متاح حتى المرحلة ${progress.unlockedThrough}'
                                      : 'Unlocked through stage ${progress.unlockedThrough}',
                                ),
                              ],
                            );
                          },
                        ),
                      ),
                      const Text('1–500'),
                    ],
                  ),
                ),
              ),
            ),
            Expanded(
              child: FutureBuilder<_StageMapData>(
                future: _stageMapFuture,
                builder: (context, snapshot) {
                  final data = snapshot.data;
                  final difficulties = data?.difficulties ?? <int, String>{};
                  final progress = data?.progress ?? StageUnlockProgress();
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
                          final isUnlocked = progress.isUnlocked(stage);
                          return Material(
                            color: isUnlocked
                                ? Theme.of(context)
                                    .colorScheme
                                    .surfaceContainerHighest
                                : Theme.of(context).colorScheme.surfaceContainerLow,
                            borderRadius: BorderRadius.circular(12),
                            child: InkWell(
                              borderRadius: BorderRadius.circular(12),
                              onTap: isUnlocked
                                  ? () => context.go(
                                        '/games/' + widget.gameId + '?stage=' +
                                            stage.toString(),
                                      )
                                  : null,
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
                                  if (!isUnlocked)
                                    Icon(
                                      Icons.lock_outline,
                                      size: 13,
                                      color: Theme.of(context).colorScheme.outline,
                                    )
                                  else if (difficulty.isNotEmpty) ...[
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


class _StageMapData {
  const _StageMapData({
    required this.difficulties,
    required this.progress,
  });

  final Map<int, String> difficulties;
  final StageUnlockProgress progress;
}
