import 'dart:async';
import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import 'quiz_models.dart';
import 'quiz_badges.dart';

late final QuizLocalStore appLocalStore;

class QuizLocalStore {
  QuizLocalStore(this._preferences);

  final SharedPreferences _preferences;
  Future<void> _writeTail = Future<void>.value();

  static const _statsKey = 'maydan.player.stats.v1';
  static const _historyKey = 'maydan.player.history.v1';
  static const _draftPrefix = 'maydan.player.draft.v1.';
  static const _badgesKey = 'maydan.player.badges.local.v1';

  Future<T> _serialize<T>(Future<T> Function() operation) {
    final completer = Completer<T>();
    _writeTail = _writeTail.then((_) async {
      try {
        completer.complete(await operation());
      } catch (error, stackTrace) {
        completer.completeError(error, stackTrace);
      }
    });
    return completer.future;
  }

  Future<PlayerStats> loadStats() async {
    final raw = _preferences.getString(_statsKey);
    if (raw == null) return const PlayerStats();
    try {
      final decoded = jsonDecode(raw);
      if (decoded is Map<String, Object?>) {
        return PlayerStats.fromJson(decoded);
      }
      if (decoded is Map) {
        return PlayerStats.fromJson(
          decoded.map((key, value) => MapEntry(key.toString(), value)),
        );
      }
    } on FormatException {
      // A damaged local cache must not prevent the app from opening.
    }
    return const PlayerStats();
  }

  Future<void> saveDisplayName(String value) => _serialize(() async {
        final current = await loadStats();
        await _save(current.copyWith(displayName: value.trim()));
      });

  Future<void> recordResult(QuizRunSummary result) => _serialize(() async {
        final current = await loadStats();
        final next = current.copyWith(
          totalQuizzes: current.totalQuizzes + 1,
          totalCorrect: current.totalCorrect + result.correctCount,
          totalQuestions: current.totalQuestions + result.totalCount,
          totalXp: current.totalXp + result.xpEarned,
          bestScore: result.score > current.bestScore
              ? result.score
              : current.bestScore,
        );
        await _save(next);

        final history = _preferences.getStringList(_historyKey) ?? <String>[];
        final entry = <String, Object?>{
          'categoryId': result.categoryId,
          'score': result.score,
          'correct': result.correctCount,
          'total': result.totalCount,
          'elapsedSeconds': result.elapsedSeconds,
          'completedAt': DateTime.now().toUtc().toIso8601String(),
        };
        history.insert(0, jsonEncode(entry));
        if (history.length > 30) {
          history.removeRange(30, history.length);
        }
        await _preferences.setStringList(_historyKey, history);

        // Only local training results award device-scoped badges. Online
        // competitive awards remain server-authoritative.
        final playedCategories = <String>{result.categoryId};
        for (final raw in history) {
          try {
            final value = jsonDecode(raw);
            if (value is Map && value['categoryId'] is String) {
              playedCategories.add(value['categoryId'] as String);
            }
          } on FormatException {
            // Ignore a damaged history row without losing other progress.
          }
        }
        final unlocked = _preferences.getStringList(_badgesKey) ??
            <String>[];
        final nextBadges = <String>{
          ...unlocked,
          ...QuizBadgeCatalog.unlocked(
            totalQuizzes: next.totalQuizzes,
            totalQuestions: next.totalQuestions,
            accuracy: result.accuracy,
            playedCategories: playedCategories,
          ),
        }.toList()..sort();
        await _preferences.setStringList(_badgesKey, nextBadges);
      });

  Future<Set<String>> loadUnlockedBadgeIds() async {
    return (_preferences.getStringList(_badgesKey) ?? <String>[]).toSet();
  }

  Future<List<QuizBadgeDefinition>> loadUnlockedBadges() async {
    final unlocked = await loadUnlockedBadgeIds();
    return QuizBadgeCatalog.badges
        .where((badge) => unlocked.contains(badge.id))
        .toList(growable: false);
  }

  Future<List<Map<String, Object?>>> loadRecentResults() async {
    final history = _preferences.getStringList(_historyKey) ?? <String>[];
    final results = <Map<String, Object?>>[];
    for (final item in history) {
      try {
        final decoded = jsonDecode(item);
        if (decoded is Map) {
          results.add(
            decoded.map((key, value) => MapEntry(key.toString(), value)),
          );
        }
      } on FormatException {
        // Skip only the damaged item; preserve the rest of the history.
      }
    }
    return results;
  }

  String _draftKey(String categoryId) => _draftPrefix + categoryId;

  Future<void> saveDraftSession(
    String categoryId,
    Map<String, Object?> draft,
  ) =>
      _serialize(() async {
        await _preferences.setString(_draftKey(categoryId), jsonEncode(draft));
      });

  Future<Map<String, Object?>?> loadDraftSession(String categoryId) async {
    final raw = _preferences.getString(_draftKey(categoryId));
    if (raw == null) return null;
    try {
      final decoded = jsonDecode(raw);
      if (decoded is Map<String, Object?>) return decoded;
      if (decoded is Map) {
        return decoded.map((key, value) => MapEntry(key.toString(), value));
      }
    } on FormatException {
      await clearDraftSession(categoryId);
    }
    return null;
  }

  Future<void> clearDraftSession(String categoryId) =>
      _serialize(() async {
        await _preferences.remove(_draftKey(categoryId));
      });

  Future<void> _save(PlayerStats stats) async {
    await _preferences.setString(_statsKey, jsonEncode(stats.toJson()));
  }
}
