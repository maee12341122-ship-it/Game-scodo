import 'dart:async';
import 'dart:convert';

import 'package:material_ui/material_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:uuid/uuid.dart';

import '../../../core/bootstrap/app_bootstrap.dart';
import '../content/nonogram_stage_generator.dart';
import '../data/local_session_repository.dart';
import '../domain/nonogram_engine.dart';
import 'game_hint_action.dart';
import 'game_text.dart';

class NonogramPage extends StatefulWidget {
  const NonogramPage({super.key, this.stageNumber = 1});

  final int stageNumber;

  @override
  State<NonogramPage> createState() => _NonogramPageState();
}

class _NonogramPageState extends State<NonogramPage>
    with WidgetsBindingObserver {
  late final NonogramEngine _engine;
  late final LocalSessionRepository _sessions;
  late final String? _userId;
  late final List<GeneratedNonogramStage> _stages;
  late int _stageIndex;
  late GeneratedNonogramStage _stage;
  late NonogramSession _session;
  late String _sessionId;

  bool _restoring = true;
  bool _switching = false;
  bool _markEmpty = false;
  String _status = '';

  String get _stageId => _stage.stageId;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _engine = NonogramEngine();
    _sessions = LocalSessionRepository(AppBootstrap.database);
    _stages = const NonogramStageGenerator().generatePack();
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
        final board = (data['board'] as List<dynamic>)
            .map((row) => (row as List<dynamic>).cast<int>())
            .toList();
        _session = _engine.restoreSession(
          NonogramSnapshot(
            puzzle: stage.puzzle,
            board: board,
            moves: data['moves'] as int,
          ),
        );
        _sessionId = saved.sessionId;
      }
      setState(() {
        _restoring = false;
        _status = _engine.validate(_session).isComplete
            ? gameText(context, 'تم استعادة مرحلة مكتملة.', 'Completed stage restored.')
            : gameText(context, 'تم تحميل تقدمك المحلي.', 'Your local progress was loaded.');
      });
    } catch (error, stackTrace) {
      debugPrint('Nonogram restore failed: $error\n$stackTrace');
      if (mounted && _stage.stageId == stageId) {
        setState(() {
          _restoring = false;
          _status = gameText(context, 'بدأت مرحلة محلية جديدة.', 'A new local stage was started.');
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
      state: _engine.validate(_session).isComplete ? 'completed' : 'in_progress',
      userId: _userId,
      stageNumber: widget.stageNumber,
      contentVersion: 2,
      moveCount: snapshot.moves,
      completionAnswer: snapshot.board
          .map((row) => row.map((cell) => cell == 1).toList())
          .toList(),
      snapshot: <String, Object?>{
        'board': snapshot.board,
        'moves': snapshot.moves,
        'stageNumber': _stage.stageNumber,
      },
    );
  }

  void _persistQuietly() {
    unawaited(_persist().catchError((Object error, StackTrace stackTrace) {
      debugPrint('Nonogram save failed: $error\n$stackTrace');
      if (mounted) setState(() => _status = gameText(context, 'تعذر حفظ التقدم محلياً.', 'Could not save progress on this device.'));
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
        _markEmpty = false;
        _status = gameText(context, 'يتم تحميل المرحلة $number…', 'Loading stage $number…');
      });
      await _restore();
    } catch (error, stackTrace) {
      debugPrint('Nonogram stage switch failed: $error\n$stackTrace');
      if (mounted) setState(() => _status = gameText(context, 'تعذر الانتقال إلى المرحلة.', 'Could not move to that stage.'));
    } finally {
      if (mounted) setState(() => _switching = false);
    }
  }

  void _changeCell(int row, int column, int state) {
    if (_restoring || _switching || _engine.validate(_session).isComplete) {
      return;
    }
    final result = _engine.applyMove(
      _session,
      NonogramMove(row, column, state),
    );
    if (!result.accepted) return;
    final validation = _engine.validate(_session);
    setState(() {
      _status = validation.isComplete
          ? gameText(context, 'أحسنت! اكتشفت الصورة في المرحلة ${_stage.stageNumber}.', 'Well done! You revealed the picture in stage ${_stage.stageNumber}.')
          : validation.isValid
              ? gameText(context, 'تم حفظ الحركة.', 'Move saved.')
              : gameText(context, 'راجع أرقام الصفوف أو الأعمدة.', 'Check the row or column clues.');
    });
    _persistQuietly();
  }

  void _tapCell(int row, int column) {
    final current = _session.board[row][column];
    final next = _markEmpty ? -1 : current == 1 ? 0 : 1;
    _changeCell(row, column, next);
  }

  void _markCellEmpty(int row, int column) {
    _changeCell(row, column, -1);
  }

  void _restart() {
    if (_switching) return;
    setState(() {
      _session = _engine.createSession(_stage.puzzle);
      _sessionId = const Uuid().v4();
      _status = gameText(context, 'أعيدت المرحلة.', 'Stage reset.');
    });
    _persistQuietly();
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
    const cellSize = 48.0;
    final clueWidth = MediaQuery.sizeOf(context).width < 390 ? 48.0 : 58.0;
    final solved = _engine.validate(_session).isComplete;
    final puzzle = _stage.puzzle;
    return Scaffold(
      appBar: AppBar(
        title: const Text('Nonogram 5×5'),
        actions: <Widget>[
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
            tooltip: gameText(context, 'إعادة المرحلة', 'Reset stage'),
            onPressed: _switching ? null : _restart,
            icon: const Icon(Icons.restart_alt),
          ),
        ],
      ),
      body: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(12),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(gameText(context, 'المرحلة ${_stage.stageNumber}', 'Stage ${_stage.stageNumber}')),
                  Chip(label: Text(_difficultyLabel(_stage.difficulty))),
                  Text(gameText(context, 'كثافة ${_stage.densityPercent}%', 'Density ${_stage.densityPercent}%')),
                ],
              ),
              const SizedBox(height: 8),
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: <Widget>[
                  SizedBox(width: clueWidth, height: 70),
                  for (var column = 0; column < puzzle.width; column++)
                    SizedBox(
                      width: cellSize,
                      height: 70,
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.end,
                        children: puzzle.columnClues[column]
                            .map((number) => Text(
                                  '$number',
                                  style: Theme.of(context).textTheme.labelMedium,
                                ))
                            .toList(),
                      ),
                    ),
                ],
              ),
              for (var row = 0; row < puzzle.height; row++)
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: <Widget>[
                    SizedBox(
                      width: clueWidth,
                      child: Align(
                        alignment: Alignment.centerRight,
                        child: Text(
                          puzzle.rowClues[row].join(' '),
                          style: Theme.of(context).textTheme.labelLarge,
                        ),
                      ),
                    ),
                    for (var column = 0; column < puzzle.width; column++)
                      Padding(
                        padding: const EdgeInsets.all(1),
                        child: SizedBox(
                          width: cellSize - 2,
                          height: cellSize - 2,
                          child: _NonogramCell(
                            value: _session.board[row][column],
                            onTap: () => _tapCell(row, column),
                            onLongPress: () => _markCellEmpty(row, column),
                          ),
                        ),
                      ),
                  ],
                ),
              const SizedBox(height: 18),
              SegmentedButton<bool>(
                segments: const <ButtonSegment<bool>>[
                  ButtonSegment<bool>(
                    value: false,
                    icon: Icon(Icons.brush_outlined),
                    label: Text(gameText(context, 'تعبئة', 'Fill')),
                  ),
                  ButtonSegment<bool>(
                    value: true,
                    icon: Icon(Icons.close),
                    label: Text(gameText(context, 'فارغ', 'Empty')),
                  ),
                ],
                selected: <bool>{_markEmpty},
                onSelectionChanged: _switching || solved
                    ? null
                    : (value) => setState(() => _markEmpty = value.first),
              ),
              const SizedBox(height: 14),
              Text(_status.isEmpty ? gameText(context, 'يتم استعادة آخر جلسة محفوظة…', 'Restoring the last saved session…') : _status, textAlign: TextAlign.center),
              if (_restoring || _switching) ...<Widget>[
                const SizedBox(height: 12),
                const CircularProgressIndicator(),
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
    );
  }
}

class _NonogramCell extends StatelessWidget {
  const _NonogramCell({
    required this.value,
    required this.onTap,
    required this.onLongPress,
  });

  final int value;
  final VoidCallback onTap;
  final VoidCallback onLongPress;

  @override
  Widget build(BuildContext context) {
    final color = value == 1
        ? Theme.of(context).colorScheme.primary
        : Theme.of(context).colorScheme.surfaceContainerHighest;
    return Material(
      color: color,
      child: InkWell(
        onTap: onTap,
        onLongPress: onLongPress,
        child: DecoratedBox(
          decoration: BoxDecoration(
            border: Border.all(
              color: Theme.of(context).colorScheme.outlineVariant,
            ),
          ),
          child: Center(
            child: value == -1
                ? Icon(
                    Icons.close,
                    size: 17,
                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                  )
                : null,
          ),
        ),
      ),
    );
  }
}
