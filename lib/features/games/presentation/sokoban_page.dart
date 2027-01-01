import 'dart:async';
import 'dart:convert';

import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:uuid/uuid.dart';

import '../../../core/bootstrap/app_bootstrap.dart';
import '../content/sokoban_stage_generator.dart';
import '../data/local_session_repository.dart';
import '../domain/sokoban_engine.dart';
import 'game_hint_action.dart';
import 'game_text.dart';

class SokobanPage extends StatefulWidget {
  const SokobanPage({super.key, this.stageNumber = 1});

  final int stageNumber;

  @override
  State<SokobanPage> createState() => _SokobanPageState();
}

class _SokobanPageState extends State<SokobanPage>
    with WidgetsBindingObserver {
  late final String _stageId;

  late final SokobanEngine _engine;
  late final SokobanStage _stage;
  late final LocalSessionRepository _sessions;
  late final String? _userId;
  late SokobanSession _session;
  late String _sessionId;
  final List<SokobanSnapshot> _undoStack = <SokobanSnapshot>[];

  bool _restoring = true;
  String _status = '';

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _engine = SokobanEngine();
    final generatedStage = SokobanStageGenerator()
        .generatePack(count: widget.stageNumber)
        .last;
    _stageId = generatedStage.stageId;
    _stage = generatedStage.stage;
    _sessions = LocalSessionRepository(AppBootstrap.database);
    _userId = AppBootstrap.isSupabaseInitialized
        ? Supabase.instance.client.auth.currentUser?.id
        : null;
    _sessionId = const Uuid().v4();
    _session = _engine.createSession(_stage);
    unawaited(_restore());
  }

  Map<String, Object?> _snapshotMap(SokobanSnapshot snapshot) =>
      <String, Object?>{
        'player': <int>[snapshot.player.x, snapshot.player.y],
        'crates': snapshot.crates
            .map((point) => <int>[point.x, point.y])
            .toList(),
        'moves': snapshot.moves,
        'pushes': snapshot.pushes,
      };

  SokobanSnapshot _snapshotFromMap(Map<String, dynamic> data) {
    final player = (data['player'] as List<dynamic>).cast<int>();
    final crates = (data['crates'] as List<dynamic>)
        .map((entry) {
          final values = (entry as List<dynamic>).cast<int>();
          if (values.length != 2) {
            throw const FormatException('Invalid Sokoban crate coordinate.');
          }
          return GridPoint(values[0], values[1]);
        })
        .toList();
    if (player.length != 2) {
      throw const FormatException('Invalid Sokoban player coordinate.');
    }
    return SokobanSnapshot(
      stage: _stage,
      player: GridPoint(player[0], player[1]),
      crates: crates,
      moves: data['moves'] as int,
      pushes: data['pushes'] as int,
    );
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
        _session = _engine.restoreSession(_snapshotFromMap(data));
        _sessionId = saved.sessionId;
        final undo = (data['undo'] as List<dynamic>? ?? <dynamic>[])
            .cast<Map<String, dynamic>>()
            .map(_snapshotFromMap);
        _undoStack.addAll(undo);
      }
      setState(() {
        _restoring = false;
        _status = _session.isComplete
            ? gameText(context, 'أحسنت! وصلت الصندوق إلى الهدف.', 'Well done! You moved the box onto the goal.')
            : gameText(context, 'تم استعادة آخر وضع محفوظ.', 'The last saved position was restored.');
      });
    } catch (error, stackTrace) {
      debugPrint('Sokoban restore failed: $error\n$stackTrace');
      if (mounted) {
        setState(() {
          _restoring = false;
          _status = gameText(context, 'تعذر استعادة الوضع السابق؛ بدأت جلسة جديدة.', 'The previous position could not be restored, so a new session was started.');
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
      completionAnswer: <String, Object?>{
        'finalPlayer': <int>[snapshot.player.x, snapshot.player.y],
        'finalCrates': snapshot.crates
            .map((point) => <int>[point.x, point.y])
            .toList()
          ..sort((a, b) {
            final rowOrder = a[1].compareTo(b[1]);
            return rowOrder != 0 ? rowOrder : a[0].compareTo(b[0]);
          }),
      },
      snapshot: <String, Object?>{
        ..._snapshotMap(snapshot),
        'undo': _undoStack.map(_snapshotMap).toList(),
      },
    );
  }

  void _persistQuietly() {
    unawaited(_persist().catchError((Object error, StackTrace stackTrace) {
      debugPrint('Sokoban save failed: $error\n$stackTrace');
      if (mounted) setState(() => _status = gameText(context, 'تعذر حفظ المرحلة محلياً.', 'Could not save the stage on this device.'));
    }));
  }

  void _move(SokobanDirection direction) {
    if (_restoring || _session.isComplete) return;
    final before = _engine.saveSession(_session);
    final result = _engine.applyMove(_session, direction);
    if (!result.accepted) {
      setState(() => _status = gameText(context, 'لا يمكن التحرك في هذا الاتجاه.', 'You cannot move in that direction.'));
      return;
    }
    _undoStack.add(before);
    final validation = _engine.validate(_session);
    setState(() {
      _status = validation.isComplete
          ? gameText(context, 'ممتاز! أكملت المرحلة.', 'Great! You completed the stage.')
          : validation.message == 'deadlock_detected'
              ? gameText(context, 'انتبه: الصندوق عالق في زاوية.', 'Careful: the box is stuck in a corner.')
              : gameText(context, 'حركة محفوظة.', 'Move saved.');
    });
    _persistQuietly();
  }

  void _undo() {
    if (_restoring || _undoStack.isEmpty) return;
    setState(() {
      _session = _engine.restoreSession(_undoStack.removeLast());
      _status = gameText(context, 'تم التراجع عن الحركة الأخيرة.', 'Undid the last move.');
    });
    _persistQuietly();
  }

  void _restart() {
    setState(() {
      _session = _engine.createSession(_stage);
      _sessionId = const Uuid().v4();
      _undoStack.clear();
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

  Widget _cell(GridPoint point) {
    final isWall = _stage.walls.contains(point);
    final isGoal = _stage.goals.contains(point);
    final hasCrate = _session.crates.contains(point);
    final isPlayer = _session.player == point;
    final background = isWall
        ? const Color(0xFF26334F)
        : Theme.of(context).colorScheme.surfaceContainerHighest;

    Widget? child;
    if (isPlayer) {
      child = const Icon(Icons.person, color: Colors.white, size: 28);
    } else if (hasCrate) {
      child = const Icon(Icons.inventory_2, color: Color(0xFFFFD166), size: 26);
    } else if (isGoal) {
      child = const Icon(Icons.star, color: Color(0xFFFFC857), size: 24);
    } else if (isWall) {
      child = const Icon(Icons.square, color: Colors.white24, size: 16);
    }

    return Container(
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(7),
        border: Border.all(
          color: Theme.of(context).colorScheme.outlineVariant,
          width: 0.6,
        ),
      ),
      child: Center(child: child),
    );
  }

  Widget _directionButton(
    IconData icon,
    SokobanDirection direction,
    String label,
  ) =>
      SizedBox(
        width: 58,
        height: 52,
        child: FilledButton.tonal(
          onPressed: _restoring || _session.isComplete
              ? null
              : () => _move(direction),
          style: FilledButton.styleFrom(padding: EdgeInsets.zero),
          child: Icon(icon, semanticLabel: label),
        ),
      );

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text('Sokoban · ${widget.stageNumber}/500'),
        actions: <Widget>[
          GameHintAction(onGenerate: (level) => _engine.generateHint(_session, level), enabled: !_restoring),
          IconButton(
            tooltip: gameText(context, 'تراجع', 'Undo'),
            onPressed: _undoStack.isEmpty ? null : _undo,
            icon: const Icon(Icons.undo),
          ),
          IconButton(
            tooltip: gameText(context, 'إعادة', 'Reset'),
            onPressed: _restoring ? null : _restart,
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
                  mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                  children: <Widget>[
                    _SokobanMetric(label: gameText(context, 'الحركات', 'Moves'), value: '${_session.moves}'),
                    _SokobanMetric(label: gameText(context, 'الدفع', 'Pushes'), value: '${_session.pushes}'),
                    _SokobanMetric(label: gameText(context, 'الأهداف', 'Goals'), value: '${_session.crates.where(_stage.goals.contains).length}/${_stage.goals.length}'),
                  ],
                ),
                const SizedBox(height: 18),
                AspectRatio(
                  aspectRatio: 1,
                  child: GridView.builder(
                    physics: const NeverScrollableScrollPhysics(),
                    gridDelegate:
                        SliverGridDelegateWithFixedCrossAxisCount(
                      crossAxisCount: _stage.width,
                      mainAxisSpacing: 3,
                      crossAxisSpacing: 3,
                    ),
                    itemCount: _stage.width * _stage.height,
                    itemBuilder: (context, index) {
                      final point = GridPoint(
                        index % _stage.width,
                        index ~/ _stage.width,
                      );
                      return _cell(point);
                    },
                  ),
                ),
                const SizedBox(height: 18),
                Column(
                  children: <Widget>[
                    _directionButton(Icons.keyboard_arrow_up, SokobanDirection.up, gameText(context, 'أعلى', 'Up')),
                    const SizedBox(height: 6),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: <Widget>[
                        _directionButton(Icons.keyboard_arrow_left, SokobanDirection.left, gameText(context, 'يسار', 'Left')),
                        const SizedBox(width: 8),
                        _directionButton(Icons.keyboard_arrow_down, SokobanDirection.down, gameText(context, 'أسفل', 'Down')),
                        const SizedBox(width: 8),
                        _directionButton(Icons.keyboard_arrow_right, SokobanDirection.right, gameText(context, 'يمين', 'Right')),
                      ],
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                Text(_status.isEmpty ? gameText(context, 'ادفع الصندوق إلى الهدف. لا يمكنك سحبه للخلف.', 'Push the box onto the goal. You cannot pull it backwards.') : _status, textAlign: TextAlign.center),
                const SizedBox(height: 12),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    OutlinedButton.icon(
                      onPressed: widget.stageNumber <= 1
                          ? null
                          : () => context.go(
                                '/games/sokoban?stage=${widget.stageNumber - 1}',
                              ),
                      icon: const Icon(Icons.chevron_left),
                      label: Text(gameText(context, 'السابق', 'Previous')),
                    ),
                    FilledButton.icon(
                      onPressed: widget.stageNumber >= 500
                          ? null
                          : () => context.go(
                                '/games/sokoban?stage=${widget.stageNumber + 1}',
                              ),
                      icon: const Icon(Icons.chevron_right),
                      label: Text(gameText(context, 'التالي', 'Next')),
                    ),
                  ],
                ),
                if (_restoring) ...<Widget>[
                  const SizedBox(height: 10),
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

class _SokobanMetric extends StatelessWidget {
  const _SokobanMetric({required this.label, required this.value});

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
