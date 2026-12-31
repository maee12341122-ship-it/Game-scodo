import 'dart:async';
import 'dart:convert';

import 'package:material_ui/material_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:uuid/uuid.dart';

import '../../../core/bootstrap/app_bootstrap.dart';
import '../content/futoshiki_stage_generator.dart';
import '../data/local_session_repository.dart';
import '../domain/futoshiki_engine.dart';
import 'game_hint_action.dart';
import 'game_text.dart';

class FutoshikiPage extends StatefulWidget {
  const FutoshikiPage({super.key, this.stageNumber = 1});

  final int stageNumber;

  @override
  State<FutoshikiPage> createState() => _FutoshikiPageState();
}

class _FutoshikiPageState extends State<FutoshikiPage>
    with WidgetsBindingObserver {
  late final FutoshikiEngine _engine;
  late final LocalSessionRepository _sessions;
  late final String? _userId;
  late final List<GeneratedFutoshikiStage> _stages;
  late int _stageIndex;
  late GeneratedFutoshikiStage _stage;
  late FutoshikiSession _session;
  late String _sessionId;
  int? _selectedRow;
  int? _selectedColumn;
  bool _switching = false;
  String _status = '';

  String get _stageId => _stage.stageId;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _engine = FutoshikiEngine();
    _sessions = LocalSessionRepository(AppBootstrap.database);
    _stages = const FutoshikiStageGenerator().generatePack();
    _stageIndex = widget.stageNumber.clamp(1, _stages.length).toInt() - 1;
    _stage = _stages[_stageIndex];
    _userId = AppBootstrap.isSupabaseInitialized
        ? Supabase.instance.client.auth.currentUser?.id
        : null;
    _sessionId = const Uuid().v4();
    _session = _engine.createSession(_stage.puzzle);
    unawaited(_restore());
  }

  String _difficultyLabel(String difficulty) => switch (difficulty) {
        'beginner' => gameText(context, 'مبتدئ', 'Beginner'),
        'easy' => gameText(context, 'سهل', 'Easy'),
        'medium' => gameText(context, 'متوسط', 'Medium'),
        'advanced' => gameText(context, 'متقدم', 'Advanced'),
        'expert' => gameText(context, 'خبير', 'Expert'),
        _ => difficulty,
      };

  Future<void> _restore() async {
    final stage = _stage;
    final stageId = stage.stageId;
    try {
      final saved = await _sessions.latest(
        gameId: _engine.gameId,
        stageId: stageId,
        userId: _userId,);
      if (!mounted || _stage.stageId != stageId) return;
      if (saved != null) {
        final data = jsonDecode(saved.snapshotJson) as Map<String, dynamic>;
        final board = (data['board'] as List)
            .map((row) => (row as List).cast<int>())
            .toList();
        _session = _engine.restoreSession(FutoshikiSnapshot(
          puzzle: stage.puzzle,
          board: board,
          moves: data['moves'] as int,
          errors: data['errors'] as int,
        ));
        _sessionId = saved.sessionId;
      }
      setState(() {
        _status = _engine.validate(_session).isComplete
            ? gameText(context, 'تم استعادة مرحلة مكتملة.', 'Completed stage restored.')
            : gameText(context, 'تم استعادة تقدمك المحلي.', 'Your local progress was restored.');
      });
    } catch (error, stack) {
      debugPrint('Futoshiki restore failed: $error\n$stack');
      if (mounted && _stage.stageId == stageId) {
        setState(() => _status = gameText(context, 'بدأت جلسة محلية جديدة.', 'A new local stage was started.'));
      }
    }
  }

  Future<void> _persist() async {
    final snapshot = _engine.saveSession(_session);
    await _sessions.save(
      sessionId: _sessionId,
      gameId: _engine.gameId,
      stageId: _stageId,
      state: _engine.validate(_session).isComplete ? 'completed' : 'in_progress',
      userId: _userId,
      stageNumber: _stage.stageNumber,
      contentVersion: 3,
      moveCount: snapshot.moves,
      errorCount: snapshot.errors,
      completionAnswer: snapshot.board,
      snapshot: <String, Object?>{
        'board': snapshot.board,
        'moves': snapshot.moves,
        'errors': snapshot.errors,
        'stageNumber': _stage.stageNumber,
      },
    );
  }

  void _persistQuietly() {
    unawaited(_persist().catchError((Object error, StackTrace stack) {
      debugPrint('Futoshiki save failed: $error\n$stack');
      if (mounted) setState(() => _status = gameText(context, gameText(context, 'تعذر حفظ التقدم محلياً.', 'Could not save progress on this device.'), 'Could not save progress on this device.'));
    }));
  }

  Future<void> _switchStage(int number) async {
    if (_switching || number < 1 || number > _stages.length) return;
    if (number == _stage.stageNumber) return;
    setState(() => _switching = true);
    try {
      await _persist();
      if (!mounted) return;
      setState(() {
        _stageIndex = number - 1;
        _stage = _stages[_stageIndex];
        _sessionId = const Uuid().v4();
        _session = _engine.createSession(_stage.puzzle);
        _selectedRow = null;
        _selectedColumn = null;
        _status = gameText(context, gameText(context, 'يتم تحميل المرحلة $number…', 'Loading stage $number…'), 'Loading stage $number…');
      });
      await _restore();
    } catch (error, stack) {
      debugPrint('Futoshiki stage switch failed: $error\n$stack');
      if (mounted) setState(() => _status = gameText(context, gameText(context, 'تعذر الانتقال إلى المرحلة.', 'Could not move to that stage.'), 'Could not move to that stage.'));
    } finally {
      if (mounted) setState(() => _switching = false);
    }
  }

  void _enter(int value) {
    if (_switching || _engine.validate(_session).isComplete) return;
    if (_selectedRow == null || _selectedColumn == null) {
      setState(() => _status = gameText(context, 'اختر خلية غير ثابتة أولاً.', 'Select an editable cell first.'));
      return;
    }
    final result = _engine.applyMove(
      _session,
      FutoshikiMove(_selectedRow!, _selectedColumn!, value),
    );
    final validation = _engine.validate(_session);
    setState(() {
      _status = result.accepted
          ? (validation.isComplete
              ? gameText(context, 'ممتاز! حللت المرحلة ${_stage.stageNumber}.', 'Great! You solved stage ${_stage.stageNumber}.')
              : gameText(context, 'تم تسجيل الحركة.', 'Move recorded.'))
          : gameText(context, 'الرقم يسبب تعارضاً في الصف أو العمود أو الإشارة.', 'That number conflicts with a row, column, or inequality.');
    });
    _persistQuietly();
  }

  void _restart() {
    if (_switching) return;
    setState(() {
      _session = _engine.createSession(_stage.puzzle);
      _sessionId = const Uuid().v4();
      _selectedRow = null;
      _selectedColumn = null;
      _status = gameText(context, gameText(context, 'أعيدت المرحلة.', 'Stage reset.'), 'Stage reset.');
    });
    _persistQuietly();
  }

  String _inequalityAt(int row, int column) {
    for (final rule in _stage.puzzle.inequalities) {
      if (rule.smaller.row == row && rule.smaller.column == column) {
        return '<';
      }
      if (rule.larger.row == row && rule.larger.column == column) {
        return '>';
      }
    }
    return '';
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
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final solved = _engine.validate(_session).isComplete;
    final clueCount = _stage.puzzle.givens
        .expand((row) => row)
        .where((value) => value != 0)
        .length;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Futoshiki 4×4'),
        actions: [
          GameHintAction(onGenerate: (level) => _engine.generateHint(_session, level), enabled: !_switching),
          IconButton(
            tooltip: gameText(context, 'المرحلة السابقة', 'Previous stage'),
            onPressed: _switching || _stageIndex == 0
                ? null
                : () => unawaited(_switchStage(_stage.stageNumber - 1)),
            icon: const Icon(Icons.chevron_left),
          ),
          Center(
            child: Text(
              '${_stage.stageNumber}/${_stages.length}',
              style: Theme.of(context).textTheme.labelLarge,
            ),
          ),
          IconButton(
            tooltip: gameText(context, 'المرحلة التالية', 'Next stage'),
            onPressed: _switching || _stageIndex == _stages.length - 1
                ? null
                : () => unawaited(_switchStage(_stage.stageNumber + 1)),
            icon: const Icon(Icons.chevron_right),
          ),
          IconButton(
            onPressed: _switching ? null : _restart,
            icon: const Icon(Icons.restart_alt),
            tooltip: gameText(context, gameText(context, 'إعادة', 'Reset'), 'Reset'),
          ),
        ],
      ),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 520),
          child: Padding(
            padding: const EdgeInsets.all(20),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(gameText(context, gameText(context, 'المرحلة ${_stage.stageNumber}', 'Stage ${_stage.stageNumber}'), 'Stage ${_stage.stageNumber}')),
                    Chip(label: Text(_difficultyLabel(_stage.difficulty))),
                    Text(gameText(context, '$clueCount تلميحات', '$clueCount clues')),
                  ],
                ),
                const SizedBox(height: 8),
                Text(gameText(context, 'الأرقام 1 إلى 4 دون تكرار في الصف أو العمود، واتبع إشارات الأصغر والأكبر.', 'Use numbers 1–4 without repeating them in a row or column, and follow the inequality signs.')),
                const SizedBox(height: 12),
                AspectRatio(
                  aspectRatio: 1,
                  child: GridView.builder(
                    physics: const NeverScrollableScrollPhysics(),
                    gridDelegate:
                        const SliverGridDelegateWithFixedCrossAxisCount(
                      crossAxisCount: 4,
                      mainAxisSpacing: 3,
                      crossAxisSpacing: 3,
                    ),
                    itemCount: 16,
                    itemBuilder: (context, index) {
                      final row = index ~/ 4;
                      final column = index % 4;
                      final fixed =
                          _stage.puzzle.givens[row][column] != 0;
                      final selected =
                          _selectedRow == row && _selectedColumn == column;
                      final inequality = _inequalityAt(row, column);
                      return InkWell(
                        onTap: fixed || _switching || solved
                            ? null
                            : () => setState(() {
                                  _selectedRow = row;
                                  _selectedColumn = column;
                                }),
                        child: Container(
                          decoration: BoxDecoration(
                            color: selected
                                ? Theme.of(context).colorScheme.primaryContainer
                                : Theme.of(context).colorScheme.surfaceContainerHighest,
                            borderRadius: BorderRadius.circular(10),
                            border: Border.all(
                              color: selected
                                  ? Theme.of(context).colorScheme.primary
                                  : Theme.of(context).colorScheme.outlineVariant,
                              width: selected ? 2 : 1,
                            ),
                          ),
                          child: Stack(
                            children: [
                              Center(
                                child: Text(
                                  _session.board[row][column] == 0
                                      ? ''
                                      : _session.board[row][column].toString(),
                                  style: Theme.of(context)
                                      .textTheme
                                      .headlineMedium
                                      ?.copyWith(
                                        fontWeight: fixed
                                            ? FontWeight.bold
                                            : FontWeight.w500,
                                      ),
                                ),
                              ),
                              if (inequality.isNotEmpty)
                                Positioned(
                                  top: 3,
                                  right: 5,
                                  child: Text(
                                    inequality,
                                    style: Theme.of(context).textTheme.labelSmall,
                                  ),
                                ),
                            ],
                          ),
                        ),
                      );
                    },
                  ),
                ),
                const SizedBox(height: 16),
                Wrap(
                  alignment: WrapAlignment.center,
                  spacing: 8,
                  children: List.generate(
                    4,
                    (index) => FilledButton.tonal(
                      onPressed: _switching || solved
                          ? null
                          : () => _enter(index + 1),
                      child: Text((index + 1).toString()),
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                Text(_status.isEmpty ? gameText(context, 'يتم استعادة آخر جلسة محفوظة…', 'Restoring the last saved session…') : _status, textAlign: TextAlign.center),
                if (_switching) ...[
                  const SizedBox(height: 10),
                  const LinearProgressIndicator(),
                ],
                if (solved && _stageIndex < _stages.length - 1) ...[
                  const SizedBox(height: 12),
                  FilledButton.icon(
                    onPressed: _switching
                        ? null
                        : () => unawaited(_switchStage(_stage.stageNumber + 1)),
                    icon: const Icon(Icons.arrow_forward),
                    label: Text(gameText(context, 'المرحلة التالية', 'Next stage')),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}
