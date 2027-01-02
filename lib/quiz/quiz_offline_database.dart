import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:sqflite/sqflite.dart';

import 'quiz_models.dart';

late final QuizOfflineDatabase appOfflineDatabase;

/// SQLite-backed offline question cache and resumable local sessions.
///
/// The bundled questions are stored as local practice content. This class
/// deliberately does not mark them as editorially reviewed or publish them
/// to the online question bank.
class QuizOfflineDatabase {
  Database? _database;

  bool get isAvailable => !kIsWeb && _database != null;

  Future<void> initialize(List<QuizQuestion> bundledQuestions) async {
    if (kIsWeb) return;

    final root = await getDatabasesPath();
    final database = await openDatabase(
      '$root/maydan_offline.db',
      version: 2,
      onCreate: (db, version) async {
        await db.execute('''
          CREATE TABLE offline_questions (
            question_id TEXT PRIMARY KEY,
            category_id TEXT NOT NULL,
            prompt TEXT NOT NULL,
            options_json TEXT NOT NULL,
            correct_index INTEGER NOT NULL,
            explanation TEXT NOT NULL,
            source_label TEXT NOT NULL,
            source_url TEXT,
            difficulty INTEGER NOT NULL CHECK (difficulty BETWEEN 1 AND 5),
            content_status TEXT NOT NULL DEFAULT 'local_unreviewed',
            updated_at TEXT NOT NULL
          )
        ''');
        await db.execute(
          'CREATE INDEX offline_questions_category_difficulty '
          'ON offline_questions(category_id, difficulty)',
        );
        await db.execute('''
          CREATE TABLE offline_sessions (
            session_key TEXT PRIMARY KEY,
            category_id TEXT NOT NULL,
            difficulty_mode INTEGER NOT NULL,
            draft_json TEXT NOT NULL,
            updated_at TEXT NOT NULL
          )
        ''');
      },
      onUpgrade: (db, oldVersion, newVersion) async {
        if (oldVersion < 2) {
          await db.execute('ALTER TABLE offline_questions ADD COLUMN source_url TEXT');
        }
      },
    );
    _database = database;
    await _seedBundledQuestions(bundledQuestions);
  }

  Future<void> _seedBundledQuestions(List<QuizQuestion> questions) async {
    final database = _database;
    if (database == null || questions.isEmpty) return;

    final now = DateTime.now().toUtc().toIso8601String();
    await database.transaction((transaction) async {
      final batch = transaction.batch();
      for (final question in questions) {
        if (!question.hasValidAnswer || question.options.length != 4) {
          continue;
        }
        batch.insert(
          'offline_questions',
          <String, Object?>{
            'question_id': question.id,
            'category_id': question.categoryId,
            'prompt': question.prompt,
            'options_json': jsonEncode(question.options),
            'correct_index': question.correctIndex,
            'explanation': question.explanation,
            'source_label': question.sourceLabel,
            'source_url': question.sourceUrl,
            'difficulty': question.difficulty.clamp(1, 5),
            'content_status': 'local_unreviewed',
            'updated_at': now,
          },
          conflictAlgorithm: ConflictAlgorithm.replace,
        );
      }
      await batch.commit(noResult: true);
    });
  }

  Future<List<QuizQuestion>> drawQuestions({
    required String categoryId,
    required int difficultyMode,
    required int limit,
    Set<String> excludedIds = const <String>{},
  }) async {
    final database = _database;
    if (database == null || limit <= 0) return const <QuizQuestion>[];

    final clauses = <String>[];
    final arguments = <Object?>[];
    if (categoryId != 'mixed') {
      clauses.add('category_id = ?');
      arguments.add(categoryId);
    }
    switch (difficultyMode) {
      case 1:
        clauses.add('difficulty <= 2');
        break;
      case 2:
        clauses.add('difficulty BETWEEN 3 AND 4');
        break;
      case 3:
        clauses.add('difficulty >= 4');
        break;
    }
    if (excludedIds.isNotEmpty) {
      final placeholders = List<String>.filled(excludedIds.length, '?').join(',');
      clauses.add('question_id NOT IN ($placeholders)');
      arguments.addAll(excludedIds);
    }

    final where = clauses.isEmpty ? '' : 'WHERE ${clauses.join(' AND ')}';
    final rows = await database.rawQuery(
      'SELECT * FROM offline_questions $where ORDER BY RANDOM() LIMIT ?',
      <Object?>[...arguments, limit],
    );
    return rows.map(_questionFromRow).toList(growable: false);
  }

  Future<QuizQuestion?> drawPartyQuestion({
    required String categoryId,
    required int points,
    Set<String> excludedIds = const <String>{},
  }) async {
    final database = _database;
    if (database == null) return null;

    final level = (points ~/ 100).clamp(1, 5).toInt();
    final clauses = <String>['category_id = ?', 'difficulty = ?'];
    final arguments = <Object?>[categoryId, level];
    if (excludedIds.isNotEmpty) {
      final placeholders = List<String>.filled(excludedIds.length, '?').join(',');
      clauses.add('question_id NOT IN ($placeholders)');
      arguments.addAll(excludedIds);
    }
    final rows = await database.rawQuery(
      'SELECT * FROM offline_questions '
      'WHERE ${clauses.join(' AND ')} ORDER BY RANDOM() LIMIT 1',
      arguments,
    );
    if (rows.isEmpty) return null;
    return _questionFromRow(rows.first);
  }

  QuizQuestion _questionFromRow(Map<String, Object?> row) {
    final rawOptions = jsonDecode(row['options_json']! as String);
    if (rawOptions is! List || rawOptions.length != 4) {
      throw const FormatException('Invalid local question options.');
    }
    return QuizQuestion(
      id: row['question_id']! as String,
      categoryId: row['category_id']! as String,
      prompt: row['prompt']! as String,
      options: rawOptions.map((value) => value.toString()).toList(growable: false),
      correctIndex: row['correct_index']! as int,
      explanation: row['explanation']! as String,
      sourceLabel: row['source_label']! as String,
      sourceUrl: row['source_url'] as String?,
      difficulty: row['difficulty']! as int,
    );
  }

  Future<List<QuizQuestion>> loadQuestionsByIds(List<String> ids) async {
    final database = _database;
    if (database == null || ids.isEmpty) return const <QuizQuestion>[];
    final placeholders = List<String>.filled(ids.length, '?').join(',');
    final rows = await database.query(
      'offline_questions',
      where: 'question_id IN ($placeholders)',
      whereArgs: ids,
    );
    final byId = <String, QuizQuestion>{
      for (final row in rows)
        (row['question_id']! as String): _questionFromRow(row),
    };
    return ids
        .where(byId.containsKey)
        .map((id) => byId[id]!)
        .toList(growable: false);
  }

  String _sessionKey(String categoryId, int difficultyMode) =>
      '$categoryId:$difficultyMode';

  Future<Map<String, Object?>?> loadDraftSession(
    String categoryId,
    int difficultyMode,
  ) async {
    final database = _database;
    if (database == null) return null;
    final rows = await database.query(
      'offline_sessions',
      columns: <String>['draft_json'],
      where: 'session_key = ?',
      whereArgs: <Object?>[_sessionKey(categoryId, difficultyMode)],
      limit: 1,
    );
    if (rows.isEmpty) return null;
    try {
      final decoded = jsonDecode(rows.first['draft_json']! as String);
      if (decoded is Map) {
        return decoded.map((key, value) => MapEntry(key.toString(), value));
      }
    } on FormatException {
      await clearDraftSession(categoryId, difficultyMode);
    }
    return null;
  }

  Future<void> saveDraftSession(
    String categoryId,
    int difficultyMode,
    Map<String, Object?> draft,
  ) async {
    final database = _database;
    if (database == null) return;
    await database.insert(
      'offline_sessions',
      <String, Object?>{
        'session_key': _sessionKey(categoryId, difficultyMode),
        'category_id': categoryId,
        'difficulty_mode': difficultyMode,
        'draft_json': jsonEncode(draft),
        'updated_at': DateTime.now().toUtc().toIso8601String(),
      },
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  Future<void> clearDraftSession(
    String categoryId,
    int difficultyMode,
  ) async {
    final database = _database;
    if (database == null) return;
    await database.delete(
      'offline_sessions',
      where: 'session_key = ?',
      whereArgs: <Object?>[_sessionKey(categoryId, difficultyMode)],
    );
  }

  Future<int> questionCount() async {
    final database = _database;
    if (database == null) return 0;
    final rows = await database.rawQuery(
      'SELECT COUNT(*) AS total FROM offline_questions',
    );
    return Sqflite.firstIntValue(rows) ?? 0;
  }
}
