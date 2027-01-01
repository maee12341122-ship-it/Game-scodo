import 'dart:math';

import 'package:supabase_flutter/supabase_flutter.dart';

class ServerQuizQuestion {
  const ServerQuizQuestion({
    required this.id,
    required this.prompt,
    required this.optionKeys,
    required this.optionLabels,
    required this.difficulty,
    required this.activatedAt,
  });

  final String id;
  final String prompt;
  final List<String> optionKeys;
  final List<String> optionLabels;
  final int difficulty;
  final DateTime? activatedAt;
}

class ServerQuizPreviousAnswer {
  const ServerQuizPreviousAnswer({
    required this.position,
    required this.selectedOptionKey,
    required this.correctOptionKey,
    required this.isCorrect,
    required this.pointsEarned,
    required this.elapsedMilliseconds,
    required this.explanation,
  });

  final int position;
  final String selectedOptionKey;
  final String correctOptionKey;
  final bool isCorrect;
  final int pointsEarned;
  final int elapsedMilliseconds;
  final String explanation;
}

class ServerQuizSession {
  const ServerQuizSession({
    required this.id,
    required this.questions,
    this.currentQuestionNumber = 1,
    this.score = 0,
    this.correctCount = 0,
    this.isCompleted = false,
    this.rewardXp = 0,
    this.previousAnswers = const <ServerQuizPreviousAnswer>[],
    this.serverNow,
  });

  final String id;
  final List<ServerQuizQuestion> questions;
  final int currentQuestionNumber;
  final int score;
  final int correctCount;
  final bool isCompleted;
  final int rewardXp;
  final List<ServerQuizPreviousAnswer> previousAnswers;
  final DateTime? serverNow;
}

class ServerQuizAnswer {
  const ServerQuizAnswer({
    required this.isCorrect,
    required this.correctOptionKey,
    required this.pointsEarned,
    required this.score,
    required this.correctCount,
    required this.sessionStatus,
    required this.explanation,
    required this.idempotentReplay,
    required this.timedOut,
    required this.nextQuestionActivatedAt,
    this.serverNow,
  });

  final bool isCorrect;
  final String correctOptionKey;
  final int pointsEarned;
  final int score;
  final int correctCount;
  final String sessionStatus;
  final String explanation;
  final bool idempotentReplay;
  final bool timedOut;
  final DateTime? nextQuestionActivatedAt;
  final DateTime? serverNow;
}

class QuizSessionRepository {
  QuizSessionRepository(this._client);

  final SupabaseClient _client;

  Future<ServerQuizSession> start({
    required String categoryId,
    required int questionCount,
    required String idempotencyKey,
  }) async {
    final response = await _client.rpc<Map<String, dynamic>>(
      'start_solo_quiz',
      params: {
        'p_category_id': categoryId,
        'p_question_count': questionCount,
        'p_idempotency_key': idempotencyKey,
      },
    );
    return _parseSession(
      response,
      expectedQuestionCount: questionCount,
    );
  }

  Future<ServerQuizSession> startDaily() async {
    final response = await _client.rpc<Map<String, dynamic>>(
      'start_daily_quiz',
    );
    return _parseSession(
      response,
      expectedQuestionCount: (response['question_count'] as num?)?.toInt(),
    );
  }

  Future<ServerQuizSession> startTournament({
    required String tournamentId,
  }) async {
    final response = await _client.rpc<Map<String, dynamic>>(
      'start_quiz_tournament',
      params: {'p_tournament_id': tournamentId},
    );
    return _parseSession(
      response,
      expectedQuestionCount: (response['question_count'] as num?)?.toInt(),
    );
  }


  ServerQuizSession _parseSession(
    Map<String, dynamic> response, {
    int? expectedQuestionCount,
  }) {
    final sessionId = response['session_id']?.toString();
    final rawQuestions = response['questions'];
    if (sessionId == null || sessionId.isEmpty || rawQuestions is! List) {
      throw const FormatException('Invalid server quiz session response.');
    }

    final questions = <ServerQuizQuestion>[];
    for (final raw in rawQuestions) {
      if (raw is! Map) {
        throw const FormatException('Invalid server question entry.');
      }
      final item = raw.map((key, value) => MapEntry(key.toString(), value));
      final rawOptions = item['options'];
      if (rawOptions is! List || rawOptions.length != 4) {
        throw const FormatException('A server question must contain four options.');
      }

      final keys = <String>[];
      final labels = <String>[];
      for (final rawOption in rawOptions) {
        if (rawOption is! Map) {
          throw const FormatException('Invalid server question option.');
        }
        final option = rawOption.map((key, value) => MapEntry(key.toString(), value));
        final key = option['key']?.toString() ?? '';
        final label = option['label']?.toString() ?? '';
        if (key.isEmpty || label.isEmpty) {
          throw const FormatException('Server option is missing a key or label.');
        }
        keys.add(key);
        labels.add(label);
      }
      if (keys.toSet().length != keys.length) {
        throw const FormatException('Server question option keys must be unique.');
      }

      final id = item['question_id']?.toString();
      final prompt = item['question_ar']?.toString();
      if (id == null || id.isEmpty || prompt == null || prompt.trim().isEmpty) {
        throw const FormatException('Server question is missing an id or prompt.');
      }
      questions.add(
        ServerQuizQuestion(
          id: id,
          prompt: prompt,
          optionKeys: List<String>.unmodifiable(keys),
          optionLabels: List<String>.unmodifiable(labels),
          difficulty: (item['difficulty'] as num?)?.toInt() ?? 1,
          activatedAt: DateTime.tryParse(item['activated_at']?.toString() ?? ''),
        ),
      );
    }

    if (questions.isEmpty) {
      throw const FormatException('A server quiz must contain at least one question.');
    }
    if (expectedQuestionCount != null &&
        questions.length != expectedQuestionCount) {
      throw FormatException(
        'Expected $expectedQuestionCount questions, received ${questions.length}.',
      );
    }

    final previousAnswers = <ServerQuizPreviousAnswer>[];
    final rawAnswers = response['answers'];
    if (rawAnswers is List) {
      for (final raw in rawAnswers) {
        if (raw is! Map) continue;
        final answer = raw.map((key, value) => MapEntry(key.toString(), value));
        final selectedKey = answer['selected_option_key']?.toString() ?? '';
        final correctKey = answer['correct_option_key']?.toString() ?? '';
        final isCorrect = answer['is_correct'];
        if (selectedKey.isEmpty || correctKey.isEmpty || isCorrect is! bool) {
          continue;
        }
        previousAnswers.add(
          ServerQuizPreviousAnswer(
            position: (answer['position'] as num?)?.toInt() ?? 0,
            selectedOptionKey: selectedKey,
            correctOptionKey: correctKey,
            isCorrect: isCorrect,
            pointsEarned: (answer['points_earned'] as num?)?.toInt() ?? 0,
            elapsedMilliseconds: (answer['elapsed_ms'] as num?)?.toInt() ?? 0,
            explanation: answer['explanation_ar']?.toString() ?? '',
          ),
        );
      }
    }

    final sessionStatus = response['session_status']?.toString() ?? 'in_progress';
    return ServerQuizSession(
      id: sessionId,
      questions: List<ServerQuizQuestion>.unmodifiable(questions),
      currentQuestionNumber:
          (response['current_question_number'] as num?)?.toInt() ?? 1,
      score: (response['score'] as num?)?.toInt() ?? 0,
      correctCount: (response['correct_count'] as num?)?.toInt() ?? 0,
      isCompleted:
          response['is_completed'] == true || sessionStatus == 'completed',
      rewardXp: (response['reward_xp'] as num?)?.toInt() ?? 0,
      previousAnswers:
          List<ServerQuizPreviousAnswer>.unmodifiable(previousAnswers),
      serverNow: DateTime.tryParse(response['server_now']?.toString() ?? ''),
    );
  }

  Future<ServerQuizAnswer> submit({
    required String sessionId,
    required String questionId,
    required String optionKey,
    required int elapsedMilliseconds,
    required String idempotencyKey,
  }) async {
    final response = await _client.rpc<Map<String, dynamic>>(
      'submit_solo_quiz_answer',
      params: {
        'p_session_id': sessionId,
        'p_question_id': questionId,
        'p_option_key': optionKey,
        'p_elapsed_ms': elapsedMilliseconds.clamp(0, 120000).toInt(),
        'p_idempotency_key': idempotencyKey,
      },
    );

    final correctKey = response['correct_option_key']?.toString();
    final isCorrect = response['is_correct'];
    if (correctKey == null || correctKey.isEmpty || isCorrect is! bool) {
      throw const FormatException('Invalid server answer response.');
    }

    return ServerQuizAnswer(
      isCorrect: isCorrect,
      correctOptionKey: correctKey,
      pointsEarned: (response['points_earned'] as num?)?.toInt() ?? 0,
      score: (response['score'] as num?)?.toInt() ?? 0,
      correctCount: (response['correct_count'] as num?)?.toInt() ?? 0,
      sessionStatus: response['session_status']?.toString() ?? 'in_progress',
      explanation: response['explanation_ar']?.toString() ?? '',
      idempotentReplay: response['idempotent_replay'] == true,
      timedOut: response['timed_out'] == true,
      nextQuestionActivatedAt: DateTime.tryParse(
        response['next_question_activated_at']?.toString() ?? '',
      ),
      serverNow: DateTime.tryParse(response['server_now']?.toString() ?? ''),
    );
  }

  String createIdempotencyKey() {
    final random = Random.secure();
    final bytes = List<int>.generate(16, (_) => random.nextInt(256));
    bytes[6] = (bytes[6] & 0x0f) | 0x40;
    bytes[8] = (bytes[8] & 0x3f) | 0x80;
    final hex = bytes.map((value) => value.toRadixString(16).padLeft(2, '0')).join();
    return hex.substring(0, 8) +
        '-' +
        hex.substring(8, 12) +
        '-' +
        hex.substring(12, 16) +
        '-' +
        hex.substring(16, 20) +
        '-' +
        hex.substring(20);
  }
}
