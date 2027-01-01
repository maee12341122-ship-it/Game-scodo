import 'dart:async';
import 'dart:convert';

import 'package:material_ui/material_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:uuid/uuid.dart';

import '../../../core/bootstrap/app_bootstrap.dart';
import '../content/sudoku_stage_generator.dart';
import '../data/local_session_repository.dart';
import '../domain/sudoku_engine.dart';
import 'game_hint_action.dart';
import 'game_text.dart';

class SudokuPracticePage extends StatefulWidget {
  const SudokuPracticePage({super.key, this.stageNumber = 1});

  final int stageNumber;

  @override
  State<SudokuPracticePage> createState() => _SudokuPracticePageState();
}

class _SudokuPracticePageState extends State<SudokuPracticePage> {
  late final SudokuEngine _engine;
  late final String? _userId;
  late final LocalSessionRepository _localSessions;
  late final List<GeneratedSudokuStage> _stages;
  late int _stageIndex;
  late GeneratedSudokuStage _stage;
  late SudokuSession _session;
  late String _sessionId;
  int? _selectedRow;
  int? _selectedColumn;
  bool _switching = false;
  String _status = '';

  String get _stageId => _stage.stageId;

  @override
  void initState() {
    super.initState();
    _engine = SudokuEngine();
    _localSessions = LocalSessionRepository(AppBootstrap.database);
    _stages = const SudokuStageGenerator().generatePack();
    _stageIndex = widget.stageNumber.clamp(1, _stages.length).toInt() - 1;
    _stage = _stages[_stageIndex];
    _sessionId = const Uuid().v4();
    _userId = AppBootstrap.isSupabaseInitialized
        ? Supabase.instance.client.auth.currentUser?.id
        : null;
    _session = _engine.createSession(_stage.puzzle);
    unawaited(_restoreSession());
  }

  String _difficultyLabel(String difficulty) => switch (difficulty) {
        'beginner' => gameText(context, 'مبتدئ', 'Beginner'),
        'easy' => gameText(context, 'سهل', 'Easy'),
        'medium' => gameText(context, 'متوسط', 'Medium'),
        'advanced' => gameText(context, 'متقدم', 'Advanced'),
        'expert' => gameText(context, 'خبير', 'Expert'),
        _ => difficulty,
      };

  Future<void> _restoreSession() async {
    final stage = _stage;
    final stageId = stage.stageId;
    try {
      final saved = await _localSessions.latest(
        gameId: _engine.gameId,
        stageId: stageId,
        userId: _userId,);
      if (!mounted || _stage.stageId != stageId) return;
      if (saved == null) {
        setState(() {
          _status = gameText(context, 'ابدأ المرحلة ${stage.stageNumber}. يتم الحفظ محلياً بعد كل حركة.', 'Stage ${stage.stageNumber} started. Your moves are saved on this device.');
        });
        return;
      }

      final data = jsonDecode(saved.snapshotJson) as Map<String, dynamic>;
      final board = (data['board'] as List<dynamic>)
          .map(
            (row) => (row as List<dynamic>)
                .map((value) => value as int)
                .toList(),
          )
          .toList();
      final snapshot = SudokuSnapshot(
        puzzle: stage.puzzle,
        board: board,
        moves: data['moves'] as int,
        errors: data['errors'] as int,
      );
      final restored = _engine.restoreSession(snapshot);
      setState(() {
        _session = restored;
        _sessionId = saved.sessionId;
        _status = _engine.validate(restored).isComplete
            ? gameText(context, 'تم استعادة مرحلة مكتملة.', 'Completed stage restored.')
            : gameText(context, 'تمت استعادة الجلسة المحفوظة على هذا الجهاز.', 'The saved session on this device was restored.');
      });
    } catch (error, stackTrace) {
      debugPrint('MIND ORBIT Sudoku restore failed: $error\n$stackTrace');
      if (mounted && _stage.stageId == stageId) {
        setState(() {
          _status = gameText(context, 'تعذر استعادة الجلسة السابقة؛ يمكنك المتابعة من جديد.', 'The previous session could not be restored. You can start again.');
        });
      }
    }
  }

  Future<void> _persistSession() async {
    final snapshot = _engine.saveSession(_session);
    await _localSessions.save(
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
    unawaited(
      _persistSession().catchError((Object error, StackTrace stackTrace) {
        debugPrint('MIND ORBIT Sudoku save failed: $error\n$stackTrace');
        if (mounted) {
          setState(() => _status = gameText(context, 'تعذر حفظ الحركة محلياً. أعد المحاولة.', 'Could not save the move on this device. Try again.'));
        }
      }),
    );
  }

  Future<void> _switchStage(int requestedStage) async {
    if (_switching || requestedStage < 1 || requestedStage > _stages.length) {
      return;
    }
    if (requestedStage == _stage.stageNumber) return;
    setState(() => _switching = true);
    try {
      await _persistSession();
      if (!mounted) return;
      final nextIndex = requestedStage - 1;
      setState(() {
        _stageIndex = nextIndex;
        _stage = _stages[nextIndex];
        _sessionId = const Uuid().v4();
        _session = _engine.createSession(_stage.puzzle);
        _selectedRow = null;
        _selectedColumn = null;
        _status = gameText(context, 'يتم تحميل المرحلة ${_stage.stageNumber}…', 'Loading stage ${_stage.stageNumber}…');
      });
      await _restoreSession();
    } catch (error, stackTrace) {
      debugPrint('MIND ORBIT Sudoku stage switch failed: $error\n$stackTrace');
      if (mounted) setState(() => _status = gameText(context, 'تعذر الانتقال إلى المرحلة التالية.', 'Could not move to the next stage.'));
    } finally {
      if (mounted) setState(() => _switching = false);
    }
  }

  void _enter(int value) {
    if (_switching) return;
    final row = _selectedRow;
    final column = _selectedColumn;
    if (row == null || column == null) {
      setState(() => _status = gameText(context, 'اختر خلية أولاً', 'Select a cell first.'));
      return;
    }
    final outcome = _engine.applyMove(_session, SudokuMove(row, column, value));
    setState(() {
      _status = outcome.accepted
          ? gameText(context, 'تم تسجيل الحركة وحفظها محلياً', 'Move recorded and saved on this device.')
          : outcome.message == 'fixed_cell'
              ? gameText(context, 'هذه خلية ثابتة', 'This cell is fixed.')
              : gameText(context, 'الحركة تخالف قواعد السودوكو', 'That move breaks the Sudoku rules.');
      if (_engine.validate(_session).isComplete) {
        _status = gameText(context, 'أحسنت! أكملت المرحلة ${_stage.stageNumber}.', 'Well done! You completed stage ${_stage.stageNumber}.');
      }
    });
    _persistQuietly();
  }

  void _restart() {
    if (_switching) return;
    setState(() {
      _session = _engine.createSession(_stage.puzzle);
      _selectedRow = null;
      _selectedColumn = null;
      _status = gameText(context, 'أعيدت المرحلة ${_stage.stageNumber}.', 'Stage ${_stage.stageNumber} was reset.');
    });
    _persistQuietly();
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
        title: const Text('Sudoku 4×4'),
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
            tooltip: gameText(context, 'تحقق', 'Check'),
            onPressed: _switching
                ? null
                : () {
                    final result = _engine.validate(_session);
                    setState(() => _status = result.isComplete
                        ? gameText(context, 'تم الحل بنجاح', 'Solved successfully.')
                        : result.isValid
                            ? gameText(context, 'ما زالت هناك خلايا', 'Some cells are still empty.')
                            : gameText(context, 'هناك تعارض في اللوحة', 'There is a conflict on the board.'));
                    _persistQuietly();
                  },
            icon: const Icon(Icons.check_circle_outline),
          ),
          IconButton(
            tooltip: gameText(context, 'إعادة', 'Reset'),
            onPressed: _switching ? null : _restart,
            icon: const Icon(Icons.restart_alt),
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
              children: <Widget>[
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      gameText(context, 'المرحلة ${_stage.stageNumber}', 'Stage ${_stage.stageNumber}'),
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                    Chip(label: Text(_difficultyLabel(_stage.difficulty))),
                    Text(gameText(context, '$clueCount/16 تلميحاً', '$clueCount/16 clues')),
                  ],
                ),
                const SizedBox(height: 10),
                Text(
                  gameText(context, 'اختر الخلية ثم الرقم المناسب', 'Select a cell, then choose the correct number.'),
                  style: Theme.of(context).textTheme.titleMedium,
                ),
                const SizedBox(height: 20),
                AspectRatio(
                  aspectRatio: 1,
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      border: Border.all(
                        color: Theme.of(context).colorScheme.primary,
                        width: 2,
                      ),
                    ),
                    child: GridView.builder(
                      physics: const NeverScrollableScrollPhysics(),
                      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                        crossAxisCount: 4,
                      ),
                      itemCount: 16,
                      itemBuilder: (context, index) {
                        final row = index ~/ 4;
                        final column = index % 4;
                        final fixed = _session.puzzle.givens[row][column] != 0;
                        final selected =
                            _selectedRow == row && _selectedColumn == column;
                        final thickRight = column == 1;
                        final thickBottom = row == 1;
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
                                  : null,
                              border: Border(
                                right: BorderSide(
                                  color: Theme.of(context).colorScheme.outline,
                                  width: thickRight ? 2 : 0.5,
                                ),
                                bottom: BorderSide(
                                  color: Theme.of(context).colorScheme.outline,
                                  width: thickBottom ? 2 : 0.5,
                                ),
                              ),
                            ),
                            alignment: Alignment.center,
                            child: Text(
                              _session.board[row][column] == 0
                                  ? ''
                                  : _session.board[row][column].toString(),
                              style: Theme.of(context).textTheme.headlineMedium?.copyWith(
                                    fontWeight: fixed ? FontWeight.bold : FontWeight.normal,
                                  ),
                            ),
                          ),
                        );
                      },
                    ),
                  ),
                ),
                const SizedBox(height: 18),
                Wrap(
                  alignment: WrapAlignment.center,
                  spacing: 8,
                  runSpacing: 8,
                  children: List<Widget>.generate(
                    4,
                    (index) => FilledButton.tonal(
                      onPressed: _switching || solved
                          ? null
                          : () => _enter(index + 1),
                      child: Text('${index + 1}'),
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
