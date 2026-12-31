import 'dart:async';
import 'dart:convert';

import 'package:material_ui/material_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:uuid/uuid.dart';

import '../../../core/bootstrap/app_bootstrap.dart';
import '../content/skyscrapers_stage_generator.dart';
import '../data/local_session_repository.dart';
import '../domain/skyscrapers_engine.dart';
import 'game_hint_action.dart';
import 'game_text.dart';

class SkyscrapersPage extends StatefulWidget {
  const SkyscrapersPage({super.key, this.stageNumber = 1});

  final int stageNumber;

  @override
  State<SkyscrapersPage> createState() => _SkyscrapersPageState();
}

class _SkyscrapersPageState extends State<SkyscrapersPage>
    with WidgetsBindingObserver {
  late final SkyscrapersEngine _engine;
  late final LocalSessionRepository _sessions;
  late final String? _userId;
  late final List<GeneratedSkyscrapersStage> _stages;
  late int _stageIndex;
  late GeneratedSkyscrapersStage _stage;
  late SkyscrapersSession _session;
  late String _sessionId;

  int? _selectedRow;
  int? _selectedColumn;
  bool _restoring = true;
  bool _switching = false;
  String _status = '';

  SkyscrapersPuzzle get _puzzle => _stage.puzzle;
  String get _stageId => _stage.stageId;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _engine = SkyscrapersEngine();
    _sessions = LocalSessionRepository(AppBootstrap.database);
    _stages = const SkyscrapersStageGenerator().generatePack();
    _stageIndex = widget.stageNumber.clamp(1, _stages.length).toInt() - 1;
    _stage = _stages[_stageIndex];
    _userId = AppBootstrap.isSupabaseInitialized
        ? Supabase.instance.client.auth.currentUser?.id
        : null;
    _sessionId = const Uuid().v4();
    _session = _engine.createSession(_puzzle);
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
        _session = _engine.restoreSession(
          SkyscrapersSnapshot(
            puzzle: stage.puzzle,
            board: board,
            moves: data['moves'] as int,
            errors: data['errors'] as int,
          ),
        );
        _sessionId = saved.sessionId;
      }
      setState(() {
        _restoring = false;
        _status = _engine.validate(_session).isComplete
            ? gameText(context, 'تم استعادة مرحلة مكتملة.', 'Completed stage restored.')
            : gameText(context, 'تم استعادة تقدمك المحلي.', 'Your local progress was restored.');
      });
    } catch (error, stackTrace) {
      debugPrint('Skyscrapers restore failed: $error\n$stackTrace');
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
    unawaited(_persist().catchError((Object error, StackTrace stackTrace) {
      debugPrint('Skyscrapers save failed: $error\n$stackTrace');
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
        _session = _engine.createSession(_puzzle);
        _selectedRow = null;
        _selectedColumn = null;
        _status = gameText(context, 'يتم تحميل المرحلة $number…', 'Loading stage $number…');
      });
      await _restore();
    } catch (error, stackTrace) {
      debugPrint('Skyscrapers stage switch failed: $error\n$stackTrace');
      if (mounted) setState(() => _status = gameText(context, 'تعذر الانتقال إلى المرحلة.', 'Could not move to that stage.'));
    } finally {
      if (mounted) setState(() => _switching = false);
    }
  }

  void _enter(int value) {
    if (_restoring || _switching || _engine.validate(_session).isComplete) {
      return;
    }
    if (_selectedRow == null || _selectedColumn == null) {
      setState(() => _status = gameText(context, 'اختر خلية غير ثابتة أولاً.', 'Select an editable cell first.'));
      return;
    }
    final result = _engine.applyMove(
      _session,
      SkyscrapersMove(_selectedRow!, _selectedColumn!, value),
    );
    final validation = _engine.validate(_session);
    setState(() {
      _status = result.accepted
          ? (validation.isComplete
              ? gameText(context, 'ممتاز! اكتشفت ترتيب المباني في المرحلة ${_stage.stageNumber}.', 'Great! You found the building arrangement in stage ${_stage.stageNumber}.')
              : gameText(context, 'تم حفظ الحركة.', 'Move saved.'))
          : gameText(context, 'الرقم يسبب تعارضاً في الصف أو العمود أو في أرقام الرؤية.', 'That number conflicts with a row, column, or visibility clue.');
    });
    _persistQuietly();
  }

  void _restart() {
    if (_switching) return;
    setState(() {
      _session = _engine.createSession(_puzzle);
      _sessionId = const Uuid().v4();
      _selectedRow = null;
      _selectedColumn = null;
      _status = gameText(context, gameText(context, gameText(context, 'أعيدت المرحلة.', 'Stage reset.'), 'Stage reset.'), 'Stage reset.');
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
    final solved = _engine.validate(_session).isComplete;
    const cellSize = 50.0;
    return Scaffold(
      appBar: AppBar(
        title: const Text('Skyscrapers 4×4'),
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
            tooltip: gameText(context, 'إعادة', 'Reset'),
          ),
        ],
      ),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 500),
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(16),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(gameText(context, 'المرحلة ${_stage.stageNumber}', 'Stage ${_stage.stageNumber}')),
                    Chip(label: Text(_difficultyLabel(_stage.difficulty))),
                    Text(gameText(context, '${_stage.givenCount} أرقام ثابتة', '${_stage.givenCount} fixed numbers')),
                  ],
                ),
                const SizedBox(height: 10),
                const Text(
                  gameText(context, 'الأرقام من 1 إلى 4 دون تكرار. الرقم على الحافة يحدد عدد المباني المرئية من ذلك الاتجاه.', 'Use numbers 1–4 without repeats. The number on an edge tells how many buildings are visible from that direction.'),
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 14),
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    const SizedBox(width: 30),
                    for (var column = 0; column < 4; column++)
                      SizedBox(
                        width: cellSize,
                        child: Center(
                          child: Text(
                            _puzzle.top[column] == 0
                                ? '·'
                                : _puzzle.top[column].toString(),
                            style: Theme.of(context).textTheme.titleMedium,
                          ),
                        ),
                      ),
                    const SizedBox(width: 30),
                  ],
                ),
                const SizedBox(height: 4),
                for (var row = 0; row < 4; row++)
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      SizedBox(
                        width: 30,
                        child: Center(
                          child: Text(
                            _puzzle.left[row] == 0
                                ? '·'
                                : _puzzle.left[row].toString(),
                          ),
                        ),
                      ),
                      for (var column = 0; column < 4; column++)
                        Padding(
                          padding: const EdgeInsets.all(1),
                          child: SizedBox(
                            width: cellSize - 2,
                            height: cellSize - 2,
                            child: InkWell(
                              onTap: _puzzle.givens[row][column] != 0 ||
                                      _switching ||
                                      _restoring ||
                                      solved
                                  ? null
                                  : () => setState(() {
                                        _selectedRow = row;
                                        _selectedColumn = column;
                                      }),
                              child: Container(
                                decoration: BoxDecoration(
                                  color: _selectedRow == row &&
                                          _selectedColumn == column
                                      ? Theme.of(context)
                                          .colorScheme
                                          .primaryContainer
                                      : Theme.of(context)
                                          .colorScheme
                                          .surfaceContainerHighest,
                                  borderRadius: BorderRadius.circular(8),
                                  border: Border.all(
                                    color: Theme.of(context)
                                        .colorScheme
                                        .outlineVariant,
                                  ),
                                ),
                                child: Center(
                                  child: Text(
                                    _session.board[row][column] == 0
                                        ? ''
                                        : _session.board[row][column].toString(),
                                    style: Theme.of(context)
                                        .textTheme
                                        .titleLarge
                                        ?.copyWith(
                                          fontWeight:
                                              _puzzle.givens[row][column] != 0
                                                  ? FontWeight.bold
                                                  : FontWeight.w500,
                                        ),
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                      SizedBox(
                        width: 30,
                        child: Center(
                          child: Text(
                            _puzzle.right[row] == 0
                                ? '·'
                                : _puzzle.right[row].toString(),
                          ),
                        ),
                      ),
                    ],
                  ),
                const SizedBox(height: 4),
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    const SizedBox(width: 30),
                    for (var column = 0; column < 4; column++)
                      SizedBox(
                        width: cellSize,
                        child: Center(
                          child: Text(
                            _puzzle.bottom[column] == 0
                                ? '·'
                                : _puzzle.bottom[column].toString(),
                            style: Theme.of(context).textTheme.titleMedium,
                          ),
                        ),
                      ),
                    const SizedBox(width: 30),
                  ],
                ),
                const SizedBox(height: 18),
                Wrap(
                  alignment: WrapAlignment.center,
                  spacing: 8,
                  children: List<Widget>.generate(
                    4,
                    (index) => FilledButton.tonal(
                      onPressed: _switching || _restoring || solved
                          ? null
                          : () => _enter(index + 1),
                      child: Text((index + 1).toString()),
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                Text(_status.isEmpty ? gameText(context, 'املأ اللوحة من 1 إلى 4، مع مراعاة أعداد المباني الظاهرة من كل جهة.', 'Fill the board with 1–4, observing the number of buildings visible from each side.') : _status, textAlign: TextAlign.center),
                if (_restoring || _switching) ...[
                  const SizedBox(height: 10),
                  const CircularProgressIndicator(),
                ],
                if (solved && _stageIndex < _stages.length - 1) ...[
                  const SizedBox(height: 12),
                  FilledButton.icon(
                    onPressed: _switching
                        ? null
                        : () => unawaited(
                              _switchStage(_stage.stageNumber + 1),
                            ),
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
