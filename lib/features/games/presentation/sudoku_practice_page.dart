import 'dart:async';
import 'dart:convert';

import 'package:material_ui/material_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:uuid/uuid.dart';

import '../../../core/bootstrap/app_bootstrap.dart';
import '../data/local_session_repository.dart';
import '../domain/sudoku_engine.dart';

class SudokuPracticePage extends StatefulWidget {
  const SudokuPracticePage({super.key});

  @override
  State<SudokuPracticePage> createState() => _SudokuPracticePageState();
}

class _SudokuPracticePageState extends State<SudokuPracticePage> {
  late final SudokuEngine _engine;
  late final String? _userId;
  late final LocalSessionRepository _localSessions;
  late SudokuSession _session;
  late String _sessionId;
  int? _selectedRow;
  int? _selectedColumn;
  String _status = 'يتم استعادة آخر جلسة محفوظة…';

  static const String _stageId = 'sudoku.classic.4x4.demo';

  SudokuPuzzle _createPuzzle() => SudokuPuzzle(
        size: 4,
        boxRows: 2,
        boxColumns: 2,
        givens: const <List<int>>[
          <int>[1, 0, 0, 4],
          <int>[0, 4, 1, 0],
          <int>[2, 0, 4, 0],
          <int>[0, 3, 0, 1],
        ],
        solution: const <List<int>>[
          <int>[1, 2, 3, 4],
          <int>[3, 4, 1, 2],
          <int>[2, 1, 4, 3],
          <int>[4, 3, 2, 1],
        ],
      );

  @override
  void initState() {
    super.initState();
    _engine = SudokuEngine();
    _localSessions = LocalSessionRepository(AppBootstrap.database);
    _sessionId = Uuid().v4();
    _userId = AppBootstrap.isSupabaseInitialized
        ? Supabase.instance.client.auth.currentUser?.id
        : null;
    _session = _engine.createSession(_createPuzzle());
    unawaited(_restoreSession());
  }

  Future<void> _restoreSession() async {
    try {
      final saved = await _localSessions.latest(
        gameId: _engine.gameId,
        stageId: _stageId,
        userId: _userId,
      );
      if (!mounted) return;
      if (saved == null) {
        setState(() => _status = 'ابدأ حل اللغز. يتم الحفظ محلياً بعد كل حركة.');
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
        puzzle: _session.puzzle,
        board: board,
        moves: data['moves'] as int,
        errors: data['errors'] as int,
      );
      final restored = _engine.restoreSession(snapshot);
      setState(() {
        _session = restored;
        _sessionId = saved.sessionId;
        _status = 'تمت استعادة الجلسة المحفوظة على هذا الجهاز.';
      });
    } catch (error, stackTrace) {
      debugPrint('MIND ORBIT session restore failed: $error\n$stackTrace');
      if (mounted) {
        setState(() => _status = 'تعذر استعادة الجلسة السابقة؛ يمكنك المتابعة من جديد.');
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
      moveCount: snapshot.moves,
      errorCount: snapshot.errors,
      completionAnswer: const <List<int>>[
        <int>[1, 2, 3, 4], <int>[3, 4, 1, 2],
        <int>[2, 1, 4, 3], <int>[4, 3, 2, 1],
      ],
      snapshot: <String, Object?>{
        'board': snapshot.board,
        'moves': snapshot.moves,
        'errors': snapshot.errors,
      },
    );
  }

  void _persistQuietly() {
    unawaited(
      _persistSession().catchError((Object error, StackTrace stackTrace) {
        debugPrint('MIND ORBIT session save failed: $error\n$stackTrace');
        if (mounted) {
          setState(() => _status = 'تعذر حفظ الحركة محلياً. أعد المحاولة.');
        }
      }),
    );
  }

  void _enter(int value) {
    final row = _selectedRow;
    final column = _selectedColumn;
    if (row == null || column == null) {
      setState(() => _status = 'اختر خلية أولاً');
      return;
    }
    final outcome = _engine.applyMove(_session, SudokuMove(row, column, value));
    setState(() {
      _status = outcome.accepted
          ? 'تم تسجيل الحركة وحفظها محلياً'
          : outcome.message == 'fixed_cell'
              ? 'هذه خلية ثابتة'
              : 'الحركة تخالف قواعد السودوكو';
      final result = _engine.validate(_session);
      if (result.isComplete) _status = 'أحسنت! أكملت اللغز.';
    });
    _persistQuietly();
  }

  void _restart() {
    setState(() {
      _session = _engine.createSession(_session.puzzle);
      _selectedRow = null;
      _selectedColumn = null;
      _status = 'أعيدت المرحلة';
    });
    _persistQuietly();
  }

  @override
  void dispose() {
    super.dispose();
  }


  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Sudoku 4×4'),
        actions: <Widget>[
          IconButton(
            tooltip: 'تحقق',
            onPressed: () {
              final result = _engine.validate(_session);
              setState(() => _status = result.isComplete
                  ? 'تم الحل بنجاح'
                  : result.isValid
                      ? 'ما زالت هناك خلايا'
                      : 'هناك تعارض في اللوحة');
              _persistQuietly();
            },
            icon: const Icon(Icons.check_circle_outline),
          ),
          IconButton(
            tooltip: 'إعادة',
            onPressed: _restart,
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
                Text(
                  'اختر الخلية ثم الرقم المناسب',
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
                          onTap: fixed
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
                      onPressed: () => _enter(index + 1),
                      child: Text('${index + 1}'),
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                Text(_status, textAlign: TextAlign.center),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
