import 'dart:async';
import 'dart:math';

import 'package:material_ui/material_ui.dart';
import 'package:go_router/go_router.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../core/maydan_theme.dart';
import '../core/maydan_cloud.dart';
import 'question_bank.dart';
import 'quiz_local_store.dart';
import 'quiz_offline_database.dart';
import 'local_hint_action.dart';
import 'quiz_models.dart';
import 'quiz_session_repository.dart';

class QuizPlayPage extends StatefulWidget {
  const QuizPlayPage({required this.config, super.key});
  final QuizRunConfig config;

  @override
  State<QuizPlayPage> createState() => _QuizPlayPageState();
}

class _QuizPlayPageState extends State<QuizPlayPage> with WidgetsBindingObserver {
  static const _secondsPerQuestion = 20;
  late List<QuizQuestion> _questions;
  final List<QuizAnswerRecord> _records = [];
  Timer? _timer;
  int _index = 0;
  int _secondsLeft = _secondsPerQuestion;
  int _score = 0;
  int _serverBonusXp = 0;
  int? _selectedIndex;
  int _localHintStage = 0;
  final Set<int> _eliminatedOptionIndexes = <int>{};
  bool _locked = false;
  bool _loading = true;
  bool _submitting = false;
  bool _serverMode = false;
  DateTime? _startedAt;
  String? _loadError;
  String? _answerError;
  QuizSessionRepository? _repository;
  ServerQuizSession? _serverSession;
  ServerQuizAnswer? _serverFeedback;
  String? _startIdempotencyKey;
  String? _pendingAnswerIdempotencyKey;
  int? _pendingServerOptionIndex;
  int? _pendingElapsedMilliseconds;
  DateTime? _currentServerQuestionActivatedAt;
  DateTime? _nextServerQuestionActivatedAt;
  Duration _serverClockOffset = Duration.zero;

  DateTime get _serverAdjustedNow =>
      DateTime.now().toUtc().add(_serverClockOffset);

  QuizQuestion get _current => _questions[_index];

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _startedAt = DateTime.now();
    _serverMode = !widget.config.offline &&
        maydanCloudReady &&
        Supabase.instance.client.auth.currentUser != null;
    if (_serverMode) {
      _repository = QuizSessionRepository(Supabase.instance.client);
      unawaited(_loadServerSession());
    } else {
      unawaited(_loadLocalSession());
    }
  }

  Future<void> _loadLocalSession({bool forceNew = false}) async {
    final cachedPool = await appOfflineDatabase.drawQuestions(
      categoryId: widget.config.categoryId,
      difficultyMode: widget.config.trainingDifficulty,
      limit: 10000,
    );
    final pool = (cachedPool.isNotEmpty
            ? cachedPool
            : QuizQuestionBank.forTraining(
                widget.config.categoryId,
                difficultyMode: widget.config.trainingDifficulty,
              ))
        .toList();
    if (cachedPool.isEmpty) pool.shuffle(Random());
    final count = widget.config.questionCount.clamp(1, pool.length).toInt();

    Map<String, Object?>? draft;
    if (!forceNew) {
      draft = await appOfflineDatabase.loadDraftSession(
        widget.config.categoryId,
        widget.config.trainingDifficulty,
      );
      draft ??= await appLocalStore.loadDraftSession(widget.config.categoryId);
    } else {
      await appOfflineDatabase.clearDraftSession(
        widget.config.categoryId,
        widget.config.trainingDifficulty,
      );
      await appLocalStore.clearDraftSession(widget.config.categoryId);
    }

    var restored = false;
    List<QuizQuestion> restoredQuestions = <QuizQuestion>[];
    if (draft != null &&
        draft['questionCount'] == count &&
        draft['trainingDifficulty'] == widget.config.trainingDifficulty &&
        draft['questionIds'] is List &&
        draft['answers'] is List) {
      final ids = (draft['questionIds'] as List)
          .map((value) => value.toString())
          .toList(growable: false);
      restoredQuestions = await appOfflineDatabase.loadQuestionsByIds(ids);
      if (restoredQuestions.length != ids.length) {
        restoredQuestions = ids
            .map(QuizQuestionBank.questionById)
            .whereType<QuizQuestion>()
            .toList(growable: false);
      }
      final restoredById = <String, QuizQuestion>{
        for (final question in restoredQuestions) question.id: question,
      };
      final savedIndex = (draft['currentIndex'] as num?)?.toInt() ?? -1;
      if (restoredQuestions.length == count &&
          savedIndex >= 0 &&
          savedIndex < count) {
        final restoredRecords = <QuizAnswerRecord>[];
        for (final raw in draft['answers'] as List) {
          if (raw is! Map) continue;
          final answer = raw.map(
            (key, value) => MapEntry(key.toString(), value),
          );
          final question = restoredById[
            answer['questionId']?.toString() ?? ''
          ] ?? QuizQuestionBank.questionById(
            answer['questionId']?.toString() ?? '',
          );
          if (question == null) continue;
          restoredRecords.add(
            QuizAnswerRecord(
              question: question,
              selectedIndex:
                  (answer['selectedIndex'] as num?)?.toInt() ?? -1,
              isCorrect: answer['isCorrect'] == true,
              points: (answer['points'] as num?)?.toInt() ?? 0,
              elapsedSeconds:
                  (answer['elapsedSeconds'] as num?)?.toInt() ?? 0,
            ),
          );
        }
        if (restoredRecords.length <= savedIndex + 1) {
          _questions = restoredQuestions;
          _records
            ..clear()
            ..addAll(restoredRecords);
          _index = savedIndex;
          _score = (draft['score'] as num?)?.toInt() ?? 0;
          _secondsLeft = ((draft['secondsLeft'] as num?)?.toInt() ??
                  _secondsPerQuestion)
              .clamp(0, _secondsPerQuestion)
              .toInt();
          _selectedIndex = (draft['selectedIndex'] as num?)?.toInt();
          _locked = draft['locked'] == true;
          _localHintStage = ((draft['localHintStage'] as num?)?.toInt() ?? 0)
              .clamp(0, 1)
              .toInt();
          _eliminatedOptionIndexes
            ..clear()
            ..addAll(
              (draft['eliminatedOptionIndexes'] as List? ?? const [])
                  .whereType<num>()
                  .map((value) => value.toInt())
                  .where((index) => index >= 0 &&
                      index < _questions[_index].options.length &&
                      index != _questions[_index].correctIndex),
            );
          if (_localHintStage == 0) _eliminatedOptionIndexes.clear();
          _startedAt = DateTime.tryParse(
                draft['startedAt']?.toString() ?? '',
              ) ??
              DateTime.now();
          restored = true;
        }
      }
    }

    if (!restored) {
      _questions = pool.take(count).toList(growable: false);
      _records.clear();
      _index = 0;
      _score = 0;
      _secondsLeft = _secondsPerQuestion;
      _selectedIndex = null;
      _localHintStage = 0;
      _eliminatedOptionIndexes.clear();
      _locked = false;
      _startedAt = DateTime.now();
    }

    if (!mounted) return;
    setState(() {
      _loading = false;
      _loadError = null;
    });
    await _persistLocalDraft();
    if (!mounted) return;
    if (_locked) {
      unawaited(
        Future<void>.delayed(
          const Duration(milliseconds: 450),
          _nextQuestion,
        ),
      );
    } else {
      _startTimer();
    }
    if (restored) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('استكملنا جولتك السابقة من حيث توقفت.')),
      );
    }
  }

  Future<void> _persistLocalDraft() async {
    if (_serverMode || _questions.isEmpty || _startedAt == null) return;
    final draft = <String, Object?>{
      'questionCount': _questions.length,
      'trainingDifficulty': widget.config.trainingDifficulty,
      'questionIds': _questions.map((question) => question.id).toList(),
      'currentIndex': _index,
      'score': _score,
      'secondsLeft': _secondsLeft,
      'selectedIndex': _selectedIndex,
      'localHintStage': _localHintStage,
      'eliminatedOptionIndexes': _eliminatedOptionIndexes.toList()..sort(),
      'locked': _locked,
      'startedAt': _startedAt!.toUtc().toIso8601String(),
      'answers': _records
          .map(
            (record) => <String, Object?>{
              'questionId': record.question.id,
              'selectedIndex': record.selectedIndex,
              'isCorrect': record.isCorrect,
              'points': record.points,
              'elapsedSeconds': record.elapsedSeconds,
            },
          )
          .toList(),
    };
    if (appOfflineDatabase.isAvailable) {
      await appOfflineDatabase.saveDraftSession(
        widget.config.categoryId,
        widget.config.trainingDifficulty,
        draft,
      );
    } else {
      await appLocalStore.saveDraftSession(widget.config.categoryId, draft);
    }
  }


  void _applyLocalHint() {
    if (_serverMode || _locked || _submitting || _localHintStage > 0) return;
    final next = LocalHintAction.eliminateOneWrongOption(
      optionCount: _current.options.length,
      correctIndex: _current.correctIndex,
      alreadyEliminated: _eliminatedOptionIndexes,
    );
    if (next.length == _eliminatedOptionIndexes.length) return;
    setState(() {
      _eliminatedOptionIndexes
        ..clear()
        ..addAll(next);
      _localHintStage = 1;
    });
    unawaited(_persistLocalDraft());
  }

  Future<void> _loadServerSession() async {
    final repository = _repository;
    if (repository == null) return;
    try {
      _startIdempotencyKey ??= repository.createIdempotencyKey();
      final tournamentId = widget.config.tournamentId;
      final session = tournamentId != null
          ? await repository.startTournament(tournamentId: tournamentId)
          : widget.config.dailyChallenge
              ? await repository.startDaily()
              : await repository.start(
                  categoryId: widget.config.categoryId,
                  questionCount: widget.config.questionCount,
                  idempotencyKey: _startIdempotencyKey!,
                );
      if (!mounted) return;
      _serverSession = session;
      if (session.serverNow != null) {
        _serverClockOffset =
            session.serverNow!.difference(DateTime.now().toUtc());
      }
      _questions = session.questions.map((question) {
        return QuizQuestion(
          id: question.id,
          categoryId: widget.config.categoryId,
          prompt: question.prompt,
          options: question.optionLabels,
          correctIndex: -1,
          explanation: '',
          sourceLabel: tournamentId != null
              ? 'بطولة مِيدان'
              : widget.config.dailyChallenge
                  ? 'تحدي اليوم'
                  : 'محتوى مِيدان',
        );
      }).toList(growable: false);
      _index = (session.currentQuestionNumber - 1)
          .clamp(0, _questions.length - 1)
          .toInt();
      _score = session.score;
      _serverBonusXp = session.rewardXp;
      _records
        ..clear()
        ..addAll(_restorePreviousAnswers(session));
      _currentServerQuestionActivatedAt =
          _questions.isEmpty ? null : session.questions[_index].activatedAt;

      if (session.isCompleted) {
        final summary = QuizRunSummary(
          categoryId: widget.config.categoryId,
          answers: List<QuizAnswerRecord>.unmodifiable(_records),
          score: session.score,
          elapsedSeconds: 0,
          serverVerified: true,
          bonusXp: session.rewardXp,
        );
        context.go('/quiz/result', extra: summary);
        return;
      }

      setState(() {
        _loading = false;
        _loadError = null;
      });
      _startTimer();
    } on PostgrestException catch (error) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _loadError = _friendlySessionError(error.message);
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _loadError = 'تعذر تحميل أسئلة المسابقة. تحقق من الاتصال وحاول مجددًا.';
      });
    }
  }

  List<QuizAnswerRecord> _restorePreviousAnswers(ServerQuizSession session) {
    final records = <QuizAnswerRecord>[];
    for (final answer in session.previousAnswers) {
      final questionIndex = answer.position - 1;
      if (questionIndex < 0 || questionIndex >= session.questions.length) {
        continue;
      }
      final serverQuestion = session.questions[questionIndex];
      final selectedIndex =
          serverQuestion.optionKeys.indexOf(answer.selectedOptionKey);
      final correctIndex =
          serverQuestion.optionKeys.indexOf(answer.correctOptionKey);
      if (correctIndex < 0) continue;

      final question = QuizQuestion(
        id: serverQuestion.id,
        categoryId: widget.config.categoryId,
        prompt: serverQuestion.prompt,
        options: serverQuestion.optionLabels,
        correctIndex: correctIndex,
        explanation: answer.explanation,
        sourceLabel: widget.config.tournamentId != null
            ? 'بطولة مِيدان'
            : widget.config.dailyChallenge
                ? 'تحدي اليوم'
                : 'محتوى مِيدان',
      );
      records.add(
        QuizAnswerRecord(
          question: question,
          selectedIndex: selectedIndex,
          isCorrect: answer.isCorrect,
          points: answer.pointsEarned,
          elapsedSeconds: (answer.elapsedMilliseconds / 1000).round(),
        ),
      );
    }
    return records;
  }

  String _friendlySessionError(String message) {
    final value = message.toLowerCase();
    if (value.contains('not_enough_published_questions')) {
      return 'لا تتوفر أسئلة منشورة كافية في هذا المجال حتى الآن.';
    }
    if (value.contains('category_unavailable')) {
      return 'هذا المجال غير متاح حاليًا.';
    }
    if (value.contains('authentication_required')) {
      return 'انتهت جلسة حسابك. سجّل الدخول مرة أخرى.';
    }
    return 'لم نتمكن من بدء المسابقة من الخادم. جرّب التدريب المحلي مؤقتًا.';
  }

  void _startLocalTraining() {
    if (_serverMode) {
      _timer?.cancel();
      _serverMode = false;
      _serverSession = null;
      _repository = null;
      _records.clear();
      _index = 0;
      _score = 0;
      _serverBonusXp = 0;
      _selectedIndex = null;
      _localHintStage = 0;
      _eliminatedOptionIndexes.clear();
      _locked = false;
      _serverFeedback = null;
      _currentServerQuestionActivatedAt = null;
      _nextServerQuestionActivatedAt = null;
      _pendingServerOptionIndex = null;
      _pendingAnswerIdempotencyKey = null;
      _loadError = null;
      _startedAt = DateTime.now();
      setState(() => _loading = true);
      unawaited(_loadLocalSession(forceNew: true));
    }
  }

  void _startTimer() {
    _timer?.cancel();
    if (_serverMode && _serverSession != null) {
      final activatedAt = _currentServerQuestionActivatedAt ??
          DateTime.now().toUtc();
      final elapsedMilliseconds = _serverAdjustedNow
          .difference(activatedAt.toUtc())
          .inMilliseconds;
      _secondsLeft = max(
        0,
        ((_secondsPerQuestion * 1000 - elapsedMilliseconds) / 1000).ceil(),
      );
      if (_secondsLeft == 0) {
        unawaited(_submitAnswer(-1));
        return;
      }
    }
    _timer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (!mounted || _locked) {
        timer.cancel();
        return;
      }
      if (_secondsLeft <= 1) {
        timer.cancel();
        unawaited(_submitAnswer(-1));
      } else {
        setState(() => _secondsLeft--);
      }
    });
  }

  Future<void> _submitAnswer(int index) async {
    if (_locked || !mounted || _submitting) return;
    _timer?.cancel();

    if (_serverMode) {
      await _submitServerAnswer(index);
      return;
    }

    final correct = index == _current.correctIndex;
    final elapsed = _secondsPerQuestion - _secondsLeft;
    final basePoints = 100 + (_secondsLeft * 3);
    final points = correct
        ? max(30, basePoints - (_localHintStage > 0 ? 20 : 0))
        : 0;
    setState(() {
      _locked = true;
      _selectedIndex = index;
      if (correct) _score += points;
      _records.add(
        QuizAnswerRecord(
          question: _current,
          selectedIndex: index,
          isCorrect: correct,
          points: points,
          elapsedSeconds: elapsed,
          hintUsed: _localHintStage > 0,
        ),
      );
    });
    unawaited(_persistLocalDraft());
    unawaited(Future<void>.delayed(const Duration(milliseconds: 1050), _nextQuestion));
  }

  Future<void> _submitServerAnswer(int index) async {
    final repository = _repository;
    final session = _serverSession;
    if (repository == null || session == null || index < -1) return;

    if (_pendingServerOptionIndex != null &&
        _pendingServerOptionIndex != index) {
      return;
    }

    _pendingServerOptionIndex ??= index;
    _pendingElapsedMilliseconds ??=
        ((_secondsPerQuestion - _secondsLeft) * 1000).clamp(0, 120000).toInt();
    _pendingAnswerIdempotencyKey ??= repository.createIdempotencyKey();

    setState(() {
      _submitting = true;
      _selectedIndex = index;
      _answerError = null;
    });

    try {
      final serverQuestion = session.questions[_index];
      final optionKey = index < 0
          ? '__timeout__'
          : serverQuestion.optionKeys[index];
      final feedback = await repository.submit(
        sessionId: session.id,
        questionId: serverQuestion.id,
        optionKey: optionKey,
        elapsedMilliseconds: _pendingElapsedMilliseconds!,
        idempotencyKey: _pendingAnswerIdempotencyKey!,
      );

      if (!mounted) return;
      if (feedback.serverNow != null) {
        _serverClockOffset =
            feedback.serverNow!.difference(DateTime.now().toUtc());
      }
      final correctIndex =
          serverQuestion.optionKeys.indexOf(feedback.correctOptionKey);
      final reviewedQuestion = QuizQuestion(
        id: serverQuestion.id,
        categoryId: widget.config.categoryId,
        prompt: serverQuestion.prompt,
        options: serverQuestion.optionLabels,
        correctIndex: correctIndex,
        explanation: feedback.explanation,
        sourceLabel: 'محتوى ميدان',
        difficulty: serverQuestion.difficulty,
      );
      final elapsedSeconds =
          (_pendingElapsedMilliseconds! / 1000).ceil();
      setState(() {
        _serverFeedback = feedback;
        _nextServerQuestionActivatedAt = feedback.nextQuestionActivatedAt;
        _score = feedback.score;
        _locked = true;
        _submitting = false;
        _answerError = null;
        _records.add(
          QuizAnswerRecord(
            question: reviewedQuestion,
            selectedIndex: index,
            isCorrect: feedback.isCorrect,
            points: feedback.pointsEarned,
            elapsedSeconds: elapsedSeconds,
          ),
        );
      });

      _pendingServerOptionIndex = null;
      _pendingElapsedMilliseconds = null;
      _pendingAnswerIdempotencyKey = null;

      unawaited(
        Future<void>.delayed(
          const Duration(milliseconds: 1200),
          _nextQuestion,
        ),
      );
    } on PostgrestException catch (error) {
      if (!mounted) return;
      setState(() {
        _submitting = false;
        _answerError = _friendlyAnswerError(error.message);
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _submitting = false;
        _answerError =
            'لم يصلنا تأكيد الإجابة. أعد الإرسال بنفس الاختيار حتى لا تُحسب مرتين.';
      });
    }
  }

  String _friendlyAnswerError(String message) {
    final value = message.toLowerCase();
    if (value.contains('question_not_current')) {
      return 'انتهى ترتيب هذا السؤال أو لم يعد نشطًا. أعد فتح المسابقة.';
    }
    if (value.contains('quiz_session_not_active')) {
      return 'انتهت جلسة المسابقة على الخادم.';
    }
    if (value.contains('question_timeout_not_reached')) {
      return 'لم تنتهِ المهلة حسب ساعة الخادم بعد. أعد المحاولة بعد لحظة.';
    }
    if (value.contains('invalid_option_key')) {
      return 'الخيار غير صالح. حدّث المسابقة وحاول مجددًا.';
    }
    if (value.contains('idempotency_key_conflict')) {
      return 'تعارض طلب الإجابة. لا تعِد اختيار إجابة مختلفة لهذا السؤال.';
    }
    return 'تعذر تأكيد الإجابة. أعد إرسال الاختيار نفسه.';
  }

  Future<void> _nextQuestion() async {
    if (!mounted) return;
    if (_index + 1 >= _questions.length) {
      final elapsed = _serverMode
          ? DateTime.now().difference(_startedAt!).inSeconds
          : _records.fold<int>(
                0,
                (total, answer) => total + answer.elapsedSeconds,
              ) +
              (_secondsPerQuestion - _secondsLeft).clamp(0, _secondsPerQuestion);
      final result = QuizRunSummary(
        categoryId: widget.config.categoryId,
        answers: List<QuizAnswerRecord>.unmodifiable(_records),
        score: _score,
        elapsedSeconds: elapsed,
        serverVerified: _serverMode,
        bonusXp: _serverMode ? _serverBonusXp : 0,
        isDailyChallenge: widget.config.dailyChallenge,
        isTournament: widget.config.tournamentId != null,
      );
      if (!_serverMode) {
        await appLocalStore.recordResult(result);
        await appOfflineDatabase.clearDraftSession(
          widget.config.categoryId,
          widget.config.trainingDifficulty,
        );
        await appLocalStore.clearDraftSession(widget.config.categoryId);
      }
      if (!mounted) return;
      context.go('/quiz/result', extra: result);
      return;
    }
    setState(() {
      _index++;
      if (_serverMode && _serverSession != null) {
        _currentServerQuestionActivatedAt =
            _nextServerQuestionActivatedAt ?? DateTime.now().toUtc();
        _nextServerQuestionActivatedAt = null;
        final activatedAt = _currentServerQuestionActivatedAt!;
        final elapsedMilliseconds = _serverAdjustedNow
            .difference(activatedAt.toUtc())
            .inMilliseconds;
        _secondsLeft = max(
          0,
          ((_secondsPerQuestion * 1000 - elapsedMilliseconds) / 1000).ceil(),
        );
      } else {
        _secondsLeft = _secondsPerQuestion;
      }
      _selectedIndex = null;
      _locked = false;
      _serverFeedback = null;
    });
    if (!_serverMode) unawaited(_persistLocalDraft());
    _startTimer();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.inactive ||
        state == AppLifecycleState.hidden ||
        state == AppLifecycleState.paused ||
        state == AppLifecycleState.detached) {
      _timer?.cancel();
      if (!_serverMode) unawaited(_persistLocalDraft());
      return;
    }
    if (state == AppLifecycleState.resumed && mounted && !_loading && !_locked) {
      // Server games recalculate against the server activation timestamp;
      // local practice resumes with the last safely saved remaining time.
      _startTimer();
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) {
      return const Scaffold(
        body: Center(child: CircularProgressIndicator()),
      );
    }
    if (_loadError != null || _questions.isEmpty) {
      return Scaffold(
        appBar: AppBar(
          title: const Text('تعذر بدء المسابقة'),
          leading: IconButton(
            onPressed: () => context.go('/'),
            icon: const Icon(Icons.arrow_forward_rounded),
          ),
        ),
        body: Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(Icons.cloud_off_rounded, size: 42, color: MaydanColors.muted),
                const SizedBox(height: 14),
                Text(
                  _loadError ?? 'لا توجد أسئلة متاحة حاليًا.',
                  textAlign: TextAlign.center,
                  style: Theme.of(context).textTheme.titleMedium,
                ),
                const SizedBox(height: 18),
                FilledButton(
                  onPressed: _loading ? null : () {
                    setState(() {
                      _loading = true;
                      _loadError = null;
                    });
                    unawaited(_loadServerSession());
                  },
                  child: const Text('إعادة المحاولة'),
                ),
                const SizedBox(height: 8),
                OutlinedButton(
                  onPressed: _startLocalTraining,
                  child: const Text('العب كتدريب محلي'),
                ),
              ],
            ),
          ),
        ),
      );
    }

    final category = QuizQuestionBank.categoryById(widget.config.categoryId);
    final progress = (_index + 1) / _questions.length;

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, result) {
        if (!didPop) _confirmExit();
      },
      child: Scaffold(
        appBar: AppBar(
          automaticallyImplyLeading: false,
          title: Text(
            widget.config.dailyChallenge ? 'تحدي اليوم' : category.title,
          ),
          actions: [
            TextButton(
              onPressed: () => _confirmExit(),
              child: const Text('إنهاء'),
            ),
            const SizedBox(width: 8),
          ],
        ),
        body: SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 4, 20, 22),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      'السؤال ' + (_index + 1).toString() + ' من ' + _questions.length.toString(),
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                    Row(
                      children: [
                        const Icon(Icons.bolt_rounded, color: MaydanColors.coral, size: 19),
                        const SizedBox(width: 4),
                        Text(
                          _score.toString(),
                          style: const TextStyle(
                            color: MaydanColors.ink,
                            fontWeight: FontWeight.w900,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                ClipRRect(
                  borderRadius: BorderRadius.circular(20),
                  child: LinearProgressIndicator(
                    value: progress,
                    minHeight: 7,
                    backgroundColor: MaydanColors.line,
                    color: category.color,
                  ),
                ),
                const SizedBox(height: 20),
                Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                      decoration: BoxDecoration(
                        color: _secondsLeft <= 5
                            ? MaydanColors.coral.withValues(alpha: 0.12)
                            : Colors.white,
                        borderRadius: BorderRadius.circular(13),
                      ),
                      child: Row(
                        children: [
                          Icon(
                            Icons.timer_outlined,
                            size: 17,
                            color: _secondsLeft <= 5
                                ? MaydanColors.coral
                                : MaydanColors.muted,
                          ),
                          const SizedBox(width: 6),
                          Text(
                            '$_secondsLeft ثانية',
                            style: TextStyle(
                              color: _secondsLeft <= 5
                                  ? MaydanColors.coral
                                  : MaydanColors.ink,
                              fontWeight: FontWeight.w900,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const Spacer(),
                    Text(
                      widget.config.dailyChallenge && !_serverMode
                          ? 'تدريب محلي — لا يدخل ترتيب اليوم'
                          : widget.config.dailyChallenge
                              ? 'التحدي اليومي الرسمي'
                              : '20 ثانية لكل سؤال',
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                  ],
                ),
                const SizedBox(height: 22),
                Expanded(
                  child: SingleChildScrollView(
                    physics: const BouncingScrollPhysics(),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          _current.prompt,
                          style: Theme.of(context).textTheme.headlineLarge?.copyWith(
                                fontSize: 26,
                                height: 1.35,
                              ),
                        ),
                        const SizedBox(height: 18),
                        if (!_serverMode && !_locked && _localHintStage == 0)
                          Align(
                            alignment: AlignmentDirectional.centerStart,
                            child: OutlinedButton.icon(
                              onPressed: _submitting ? null : _applyLocalHint,
                              icon: const Icon(Icons.filter_alt_off_rounded),
                              label: const Text('استبعاد خيار خاطئ'),
                            ),
                          ),
                        if (!_serverMode && !_locked && _localHintStage > 0)
                          const Padding(
                            padding: EdgeInsets.only(bottom: 8),
                            child: Row(
                              children: [
                                Icon(Icons.auto_awesome_rounded, color: MaydanColors.blue, size: 17),
                                SizedBox(width: 7),
                                Text('تم استبعاد خيار واحد من اللوحة', style: TextStyle(color: MaydanColors.blue, fontWeight: FontWeight.w800, fontSize: 11)),
                              ],
                            ),
                          ),
                        const SizedBox(height: 8),
                        ...List.generate(_current.options.length, (index) => index)
                            .where((index) => !_eliminatedOptionIndexes.contains(index))
                            .map((index) {
                          final isCorrect = _serverMode
                              ? _serverFeedback?.correctOptionKey ==
                                  (_serverSession?.questions[_index].optionKeys[index])
                              : index == _current.correctIndex;
                          final isSelected = index == _selectedIndex;
                          var background = Colors.white;
                          var border = MaydanColors.line;
                          var foreground = MaydanColors.ink;
                          IconData? trailing;
                          if (_locked && isCorrect) {
                            background = const Color(0xFFE3F5EE);
                            border = MaydanColors.success;
                            foreground = MaydanColors.success;
                            trailing = Icons.check_circle_rounded;
                          } else if (_locked && isSelected && !isCorrect) {
                            background = const Color(0xFFFFE9E3);
                            border = MaydanColors.coral;
                            foreground = MaydanColors.danger;
                            trailing = Icons.cancel_rounded;
                          }

                          return Padding(
                            padding: const EdgeInsets.only(bottom: 11),
                            child: Material(
                              color: background,
                              borderRadius: BorderRadius.circular(18),
                              child: InkWell(
                                onTap: _locked ||
                                        _submitting ||
                                        _pendingServerOptionIndex != null
                                    ? null
                                    : () => unawaited(_submitAnswer(index)),
                                borderRadius: BorderRadius.circular(18),
                                child: AnimatedContainer(
                                  duration: const Duration(milliseconds: 160),
                                  constraints: const BoxConstraints(minHeight: 61),
                                  padding: const EdgeInsets.symmetric(horizontal: 15, vertical: 12),
                                  decoration: BoxDecoration(
                                    borderRadius: BorderRadius.circular(18),
                                    border: Border.all(color: border, width: 1.2),
                                  ),
                                  child: Row(
                                    children: [
                                      Container(
                                        width: 31,
                                        height: 31,
                                        alignment: Alignment.center,
                                        decoration: BoxDecoration(
                                          color: category.color.withValues(alpha: 0.14),
                                          borderRadius: BorderRadius.circular(10),
                                        ),
                                        child: Text(
                                          String.fromCharCode(65 + index),
                                          style: TextStyle(
                                            color: category.darkColor,
                                            fontWeight: FontWeight.w900,
                                          ),
                                        ),
                                      ),
                                      const SizedBox(width: 12),
                                      Expanded(
                                        child: Text(
                                          _current.options[index],
                                          style: TextStyle(
                                            color: foreground,
                                            fontWeight: FontWeight.w700,
                                            fontSize: 15,
                                          ),
                                        ),
                                      ),
                                      if (trailing != null)
                                        Icon(trailing, color: foreground, size: 21),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                          );
                        }),
                        if (_locked) ...[
                          const SizedBox(height: 5),
                          Container(
                            width: double.infinity,
                            padding: const EdgeInsets.all(14),
                            decoration: BoxDecoration(
                              color: (_serverMode
                                          ? _serverFeedback?.isCorrect == true
                                          : _selectedIndex == _current.correctIndex)
                                  ? const Color(0xFFE3F5EE)
                                  : const Color(0xFFFFF2DA),
                              borderRadius: BorderRadius.circular(17),
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  _serverMode && _serverFeedback?.timedOut == true
                                      ? 'انتهى الوقت — لم تُحتسب نقاط لهذا السؤال'
                                      : (_serverMode
                                          ? (_serverFeedback?.isCorrect == true
                                              ? 'إجابة صحيحة'
                                              : 'إجابة غير صحيحة')
                                          : (_selectedIndex == _current.correctIndex
                                              ? 'إجابة صحيحة'
                                              : 'إجابة غير صحيحة')),
                                  style: const TextStyle(
                                    color: MaydanColors.ink,
                                    fontWeight: FontWeight.w900,
                                  ),
                                ),
                                const SizedBox(height: 5),
                                Text(
                                  _serverMode
                                      ? (_serverFeedback?.explanation ?? '')
                                      : _current.explanation,
                                  style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                                        fontWeight: FontWeight.w700,
                                      ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 7),
                if (_answerError != null) ...[
                  Text(
                    _answerError!,
                    style: const TextStyle(
                      color: MaydanColors.danger,
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 5),
                  FilledButton.tonal(
                    onPressed: _submitting || _pendingServerOptionIndex == null
                        ? null
                        : () => unawaited(
                              _submitAnswer(_pendingServerOptionIndex!),
                            ),
                    child: Text(_submitting ? 'جارٍ تأكيد الإجابة…' : 'إعادة إرسال الإجابة'),
                  ),
                ] else
                  Text(
                    _submitting
                        ? 'جارٍ تأكيد الإجابة من الخادم…'
                        : _locked
                            ? 'تم اعتماد إجابتك من الخادم'
                            : 'اختر إجابة واحدة فقط',
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _confirmExit() async {
    final exitAction = await showDialog<String>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('تغادر الجولة؟'),
        content: Text(
          _serverMode
              ? 'يمكنك استئناف المسابقة المتصلة من الخادم عند العودة.'
              : 'يمكنك حفظ تقدمك والعودة لاحقًا، أو إنهاء الجولة دون احتسابها.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text('متابعة اللعب'),
          ),
          if (!_serverMode)
            OutlinedButton(
              onPressed: () => Navigator.pop(dialogContext, 'save'),
              child: const Text('حفظ والخروج'),
            ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, 'discard'),
            child: Text(_serverMode ? 'الخروج' : 'إنهاء دون حفظ'),
          ),
        ],
      ),
    );
    if (exitAction == null || !mounted) return;
    if (!_serverMode) {
      if (exitAction == 'save') {
        await _persistLocalDraft();
      } else if (exitAction == 'discard') {
        await appOfflineDatabase.clearDraftSession(
          widget.config.categoryId,
          widget.config.trainingDifficulty,
        );
        await appLocalStore.clearDraftSession(widget.config.categoryId);
      }
    }
    if (mounted) context.go('/');
  }
}
