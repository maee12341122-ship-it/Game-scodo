import 'dart:async';
import 'dart:convert';

import 'package:material_ui/material_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:uuid/uuid.dart';
import 'package:go_router/go_router.dart';

import '../../../core/bootstrap/app_bootstrap.dart';
import '../data/local_session_repository.dart';
import '../domain/memory_match_engine.dart';
import 'game_hint_action.dart';
import 'game_text.dart';
import '../content/memory_match_stage_generator.dart';

class MemoryMatchPage extends StatefulWidget {
  const MemoryMatchPage({super.key, this.stageNumber = 1});

  final int stageNumber;

  @override
  State<MemoryMatchPage> createState() => _MemoryMatchPageState();
}

class _MemoryMatchPageState extends State<MemoryMatchPage>
    with WidgetsBindingObserver {
  late final MemoryMatchEngine _engine;
  late final MemoryMatchStage _stage;
  late final LocalSessionRepository _sessions;
  late final String? _userId;
  late MemoryMatchSession _session;
  late String _sessionId;
  Timer? _mismatchTimer;
  bool _restoring = true;
  bool _hidingMismatch = false;
  String _status = '';

  late final String _stageId;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _engine = MemoryMatchEngine();
    final generatedStage = MemoryMatchStageGenerator()
        .generatePack(count: widget.stageNumber)
        .last;
    _stage = generatedStage.stage;
    _stageId = generatedStage.stageId;
    _sessions = LocalSessionRepository(AppBootstrap.database);
    _userId = AppBootstrap.isSupabaseInitialized
        ? Supabase.instance.client.auth.currentUser?.id
        : null;
    _sessionId = const Uuid().v4();
    _session = _engine.createSession(_stage);
    unawaited(_restore());
  }

  Future<void> _restore() async {
    try {
      final saved = await _sessions.latest(
        gameId: _engine.gameId,
        stageId: _stageId,
        userId: _userId,);
      if (!mounted) return;
      if (saved != null) {
        final data = jsonDecode(saved.snapshotJson) as Map<String, dynamic>;
        final snapshot = MemoryMatchSnapshot(
          stage: _stage,
          visible: (data['visible'] as List<dynamic>).cast<int>(),
          matched: (data['matched'] as List<dynamic>).cast<int>(),
          moves: data['moves'] as int,
          errors: data['errors'] as int,
          firstSelection: data['firstSelection'] as int?,
        );
        _session = _engine.restoreSession(snapshot);
        _sessionId = saved.sessionId;
      }
      setState(() {
        _restoring = false;
        _status = _session.isComplete
            ? gameText(context, 'أحسنت! أكملت جميع الأزواج.', 'Well done! You found all the pairs.')
            : gameText(context, 'تم تحميل تقدمك المحلي.', 'Your local progress was loaded.');
      });
    } catch (error, stackTrace) {
      debugPrint('Memory Match restore failed: $error\n$stackTrace');
      if (mounted) {
        setState(() {
          _restoring = false;
          _status = gameText(context, 'بدأت جلسة محلية جديدة.', 'A new local session was started.');
        });
      }
    }
  }

  Future<void> _persist() async {
    final snapshot = _engine.saveSession(_session);
    await _sessions.save(
      sessionId: _sessionId,
      gameId: _engine.gameId,
      stageId: _stageId,
      state: _session.isComplete ? 'completed' : 'in_progress',
      userId: _userId,
      stageNumber: widget.stageNumber,
      contentVersion: 2,
      moveCount: snapshot.moves,
      errorCount: snapshot.errors,
      completionAnswer: <String, Object?>{
        'matchedIndices': snapshot.matched.toList()..sort(),
        'cardCount': _session.stage.cards.length,
      },
      snapshot: <String, Object?>{
        'visible': snapshot.visible,
        'matched': snapshot.matched,
        'moves': snapshot.moves,
        'errors': snapshot.errors,
        'firstSelection': snapshot.firstSelection,
      },
    );
  }

  void _persistQuietly() {
    unawaited(_persist().catchError((Object error, StackTrace stackTrace) {
      debugPrint('Memory Match save failed: $error\n$stackTrace');
      if (mounted) setState(() => _status = gameText(context, 'تعذر حفظ التقدم على الجهاز.', 'Could not save progress on this device.'));
    }));
  }

  void _selectCard(int index) {
    if (_restoring || _hidingMismatch || _session.isComplete) return;
    final result = _engine.applyMove(_session, MemoryMatchMove(index));
    if (!result.accepted) return;

    setState(() {
      if (_session.matched.contains(index)) {
        _status = gameText(context, 'وجدت زوجاً متطابقاً!', 'You found a matching pair!');
      } else if (_session.visible.length == 2 &&
          _session.firstSelection == null) {
        _status = gameText(context, 'ليستا متطابقتين. حاول تذكّر مكانيهما.', 'They do not match. Try to remember their locations.');
        _hidingMismatch = true;
      } else {
        _status = gameText(context, 'اختر بطاقة ثانية.', 'Choose a second card.');
      }
      if (_session.isComplete) _status = gameText(context, 'رائع! أكملت جميع الأزواج.', 'Great! You found all the pairs.');
    });
    _persistQuietly();

    if (_hidingMismatch) {
      _mismatchTimer?.cancel();
      _mismatchTimer = Timer(const Duration(milliseconds: 850), () {
        if (!mounted) return;
        setState(() {
          _engine.hideMismatch(_session);
          _hidingMismatch = false;
          _status = gameText(context, 'تابع البحث عن الأزواج.', 'Keep looking for matching pairs.');
        });
        _persistQuietly();
      });
    }
  }

  Future<void> _restart() async {
    _mismatchTimer?.cancel();
    setState(() {
      _session = _engine.createSession(_stage);
      _sessionId = const Uuid().v4();
      _hidingMismatch = false;
      _status = gameText(context, 'بدأت مرحلة جديدة.', 'A new stage was started.');
    });
    await _persist();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.inactive ||
        state == AppLifecycleState.paused ||
        state == AppLifecycleState.detached) {
      _persistQuietly();
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _mismatchTimer?.cancel();
    super.dispose();
  }

  String _symbol(String value) => switch (value) {
        'orbit' => '🪐',
        'moon' => '🌙',
        'star' => '⭐',
        'comet' => '☄️',
        'nebula' => '🌌',
        'quasar' => '✨',
        'galaxy' => '🌠',
        'pulsar' => '💫',
        _ => '✦',
      };

  @override
  Widget build(BuildContext context) {
    final width = MediaQuery.sizeOf(context).width;
    final cardSize = ((width - 64) / 3).clamp(72.0, 140.0).toDouble();
    return Scaffold(
      appBar: AppBar(
        title: Text('Memory Match · ${widget.stageNumber}/500'),
        actions: <Widget>[
          GameHintAction(onGenerate: (level) => _engine.generateHint(_session, level), enabled: !_restoring),
          IconButton(
            tooltip: gameText(context, 'إعادة المرحلة', 'Reset stage'),
            onPressed: _restoring ? null : _restart,
            icon: const Icon(Icons.restart_alt),
          ),
        ],
      ),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 560),
          child: Padding(
            padding: const EdgeInsets.all(20),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: <Widget>[
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                  children: <Widget>[
                    _Metric(label: gameText(context, 'الحركات', 'Moves'), value: '${_session.moves}'),
                    _Metric(
                      label: gameText(context, 'الأزواج', 'Pairs'),
                      value: '${_session.matched.length ~/ 2}/${_stage.cards.length ~/ 2}',
                    ),
                    _Metric(label: gameText(context, 'الأخطاء', 'Mistakes'), value: '${_session.errors}'),
                  ],
                ),
                const SizedBox(height: 20),
                Wrap(
                  alignment: WrapAlignment.center,
                  spacing: 10,
                  runSpacing: 10,
                  children: List<Widget>.generate(_stage.cards.length, (index) {
                    final isVisible = _session.visible.contains(index);
                    final isMatched = _session.matched.contains(index);
                    final shown = isVisible || isMatched;
                    return SizedBox(
                      width: cardSize,
                      height: cardSize,
                      child: AnimatedContainer(
                        duration: const Duration(milliseconds: 180),
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(18),
                          gradient: shown
                              ? LinearGradient(
                                  colors: <Color>[
                                    Theme.of(context).colorScheme.primaryContainer,
                                    Theme.of(context).colorScheme.secondaryContainer,
                                  ],
                                )
                              : null,
                          color: shown
                              ? null
                              : Theme.of(context).colorScheme.surfaceContainerHighest,
                          border: Border.all(
                            color: isMatched
                                ? Theme.of(context).colorScheme.primary
                                : Theme.of(context).colorScheme.outlineVariant,
                            width: isMatched ? 2 : 1,
                          ),
                        ),
                        child: Material(
                          color: Colors.transparent,
                          child: InkWell(
                            borderRadius: BorderRadius.circular(18),
                            onTap: shown || _restoring || _hidingMismatch
                                ? null
                                : () => _selectCard(index),
                            child: Center(
                              child: AnimatedSwitcher(
                                duration: const Duration(milliseconds: 160),
                                child: Text(
                                  shown ? _symbol(_stage.cards[index]) : '?',
                                  key: ValueKey<bool>(shown),
                                  style: TextStyle(
                                    fontSize: shown ? cardSize * 0.42 : cardSize * 0.50,
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    );
                  }),
                ),
                const SizedBox(height: 22),
                Text(_status.isEmpty ? gameText(context, 'تذكّر أماكن البطاقات واعثر على الأزواج', 'Remember the card locations and find the matching pairs.') : _status, textAlign: TextAlign.center),
                const SizedBox(height: 12),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: <Widget>[
                    OutlinedButton.icon(
                      onPressed: widget.stageNumber <= 1
                          ? null
                          : () => context.go(
                                '/games/memory_match?stage=${widget.stageNumber - 1}',
                              ),
                      icon: const Icon(Icons.chevron_left),
                      label: Text(gameText(context, 'السابق', 'Previous')),
                    ),
                    FilledButton.icon(
                      onPressed: widget.stageNumber >= 500
                          ? null
                          : () => context.go(
                                '/games/memory_match?stage=${widget.stageNumber + 1}',
                              ),
                      icon: const Icon(Icons.chevron_right),
                      label: Text(gameText(context, 'التالي', 'Next')),
                    ),
                  ],
                ),
                if (_restoring) ...<Widget>[
                  const SizedBox(height: 12),
                  const CircularProgressIndicator(),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _Metric extends StatelessWidget {
  const _Metric({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) => Column(
        children: <Widget>[
          Text(value, style: Theme.of(context).textTheme.titleLarge),
          Text(label, style: Theme.of(context).textTheme.bodySmall),
        ],
      );
}
