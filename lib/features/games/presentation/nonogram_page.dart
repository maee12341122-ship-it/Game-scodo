import 'dart:async';
import 'dart:convert';

import 'package:material_ui/material_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:uuid/uuid.dart';

import '../../../core/bootstrap/app_bootstrap.dart';
import '../data/local_session_repository.dart';
import '../domain/nonogram_engine.dart';

class NonogramPage extends StatefulWidget {
  const NonogramPage({super.key});

  @override
  State<NonogramPage> createState() => _NonogramPageState();
}

class _NonogramPageState extends State<NonogramPage>
    with WidgetsBindingObserver {
  static const _stageId = 'nonogram.standard.demo';

  late final NonogramEngine _engine;
  late final NonogramPuzzle _puzzle;
  late final LocalSessionRepository _sessions;
  late final String? _userId;
  late NonogramSession _session;
  late String _sessionId;

  bool _restoring = true;
  bool _markEmpty = false;
  String _status = 'املأ الخلايا وفق أرقام الصفوف والأعمدة.';

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _engine = NonogramEngine();
    _puzzle = NonogramPuzzle(
      width: 5,
      height: 5,
      rowClues: const <List<int>>[
        <int>[3],
        <int>[5],
        <int>[5],
        <int>[3],
        <int>[1],
      ],
      columnClues: const <List<int>>[
        <int>[2],
        <int>[4],
        <int>[5],
        <int>[4],
        <int>[2],
      ],
      solution: const <List<bool>>[
        <bool>[false, true, true, true, false],
        <bool>[true, true, true, true, true],
        <bool>[true, true, true, true, true],
        <bool>[false, true, true, true, false],
        <bool>[false, false, true, false, false],
      ],
    );
    _sessions = LocalSessionRepository(AppBootstrap.database);
    _userId = AppBootstrap.isSupabaseInitialized
        ? Supabase.instance.client.auth.currentUser?.id
        : null;
    _sessionId = const Uuid().v4();
    _session = _engine.createSession(_puzzle);
    unawaited(_restore());
  }

  Future<void> _restore() async {
    try {
      final saved = await _sessions.latest(
        gameId: _engine.gameId,
        stageId: _stageId,
        userId: _userId,
      );
      if (!mounted) return;
      if (saved != null) {
        final data = jsonDecode(saved.snapshotJson) as Map<String, dynamic>;
        final board = (data['board'] as List<dynamic>)
            .map((row) => (row as List<dynamic>).cast<int>())
            .toList();
        _session = _engine.restoreSession(
          NonogramSnapshot(
            puzzle: _puzzle,
            board: board,
            moves: data['moves'] as int,
          ),
        );
        _sessionId = saved.sessionId;
      }
      setState(() {
        _restoring = false;
        _status = 'تم تحميل تقدمك المحلي.';
      });
    } catch (error, stackTrace) {
      debugPrint('Nonogram restore failed: $error\n$stackTrace');
      if (mounted) {
        setState(() {
          _restoring = false;
          _status = 'بدأت مرحلة محلية جديدة.';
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
      moveCount: snapshot.moves,
      completionAnswer: const <List<bool>>[
        <bool>[false, true, true, true, false],
        <bool>[true, true, true, true, true],
        <bool>[true, true, true, true, true],
        <bool>[false, true, true, true, false],
        <bool>[false, false, true, false, false],
      ],
      snapshot: <String, Object?>{
        'board': snapshot.board,
        'moves': snapshot.moves,
      },
    );
  }

  void _persistQuietly() {
    unawaited(_persist().catchError((Object error, StackTrace stackTrace) {
      debugPrint('Nonogram save failed: $error\n$stackTrace');
      if (mounted) setState(() => _status = 'تعذر حفظ التقدم محلياً.');
    }));
  }

  void _changeCell(int row, int column, int state) {
    if (_restoring) return;
    final result = _engine.applyMove(
      _session,
      NonogramMove(row, column, state),
    );
    if (!result.accepted) return;
    final validation = _engine.validate(_session);
    setState(() {
      _status = validation.isComplete
          ? 'أحسنت! اكتشفت الصورة.'
          : validation.message == 'row_clue_mismatch' ||
                  validation.message == 'column_clue_mismatch'
              ? 'راجع أرقام الصفوف أو الأعمدة.'
              : 'تم حفظ الحركة.';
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
    setState(() {
      _session = _engine.createSession(_puzzle);
      _sessionId = const Uuid().v4();
      _status = 'أعيدت المرحلة.';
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
    return Scaffold(
      appBar: AppBar(
        title: const Text('Nonogram 5×5'),
        actions: <Widget>[
          IconButton(
            tooltip: 'إعادة المرحلة',
            onPressed: _restoring ? null : _restart,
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
                mainAxisAlignment: MainAxisAlignment.center,
                children: <Widget>[
                  SizedBox(width: clueWidth, height: 70),
                  for (var column = 0; column < 5; column++)
                    SizedBox(
                      width: cellSize,
                      height: 70,
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.end,
                        children: _puzzle.columnClues[column]
                            .map((n) => Text(
                                  '$n',
                                  style: Theme.of(context).textTheme.labelMedium,
                                ))
                            .toList(),
                      ),
                    ),
                ],
              ),
              for (var row = 0; row < 5; row++)
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: <Widget>[
                    SizedBox(
                      width: clueWidth,
                      child: Align(
                        alignment: Alignment.centerRight,
                        child: Text(
                          _puzzle.rowClues[row].join(' '),
                          style: Theme.of(context).textTheme.labelLarge,
                        ),
                      ),
                    ),
                    for (var column = 0; column < 5; column++)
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
                    label: Text('تعبئة'),
                  ),
                  ButtonSegment<bool>(
                    value: true,
                    icon: Icon(Icons.close),
                    label: Text('فارغ'),
                  ),
                ],
                selected: <bool>{_markEmpty},
                onSelectionChanged: (value) =>
                    setState(() => _markEmpty = value.first),
              ),
              const SizedBox(height: 14),
              Text(_status, textAlign: TextAlign.center),
              if (_restoring) ...<Widget>[
                const SizedBox(height: 12),
                const CircularProgressIndicator(),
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
