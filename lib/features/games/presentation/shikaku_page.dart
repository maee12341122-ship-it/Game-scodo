import 'dart:async';
import 'dart:convert';

import 'package:material_ui/material_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:uuid/uuid.dart';

import '../../../core/bootstrap/app_bootstrap.dart';
import '../content/shikaku_stage_generator.dart';
import '../data/local_session_repository.dart';
import '../domain/shikaku_engine.dart';
import 'game_hint_action.dart';
import 'game_text.dart';

class ShikakuPage extends StatefulWidget {
  const ShikakuPage({super.key, this.stageNumber = 1});

  final int stageNumber;

  @override
  State<ShikakuPage> createState() => _ShikakuPageState();
}

class _ShikakuPageState extends State<ShikakuPage>
    with WidgetsBindingObserver {
  static const List<Color> _rectangleColors = <Color>[
    Color(0xFFBBD5FF),
    Color(0xFFFFD8B8),
    Color(0xFFBDE7D0),
    Color(0xFFE3CEF8),
    Color(0xFFFFE5A8),
    Color(0xFFF5C8D8),
    Color(0xFFC7E8ED),
    Color(0xFFDAD7C5),
  ];

  late final ShikakuEngine _engine;
  late final LocalSessionRepository _sessions;
  late final String? _userId;
  late final List<GeneratedShikakuStage> _stages;
  late int _stageIndex;
  late GeneratedShikakuStage _stage;
  late ShikakuSession _session;
  late String _sessionId;

  ShikakuCell? _dragStart;
  ShikakuCell? _dragEnd;
  bool _restoring = true;
  bool _switching = false;
  String _status = '';

  String get _stageId => _stage.stageId;
  ShikakuPuzzle get _puzzle => _stage.puzzle;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _engine = ShikakuEngine();
    _sessions = LocalSessionRepository(AppBootstrap.database);
    _stages = const ShikakuStageGenerator().generatePack();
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
        final rectangles = (data['rectangles'] as List)
            .map((item) {
              final values = (item as List).cast<int>();
              if (values.length != 4) {
                throw const FormatException('Bad Shikaku rectangle.');
              }
              return ShikakuRectangle(
                top: values[0],
                left: values[1],
                height: values[2],
                width: values[3],
              );
            })
            .toList();
        _session = _engine.restoreSession(
          ShikakuSnapshot(
            puzzle: stage.puzzle,
            rectangles: rectangles,
            moves: data['moves'] as int,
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
    } catch (error, stack) {
      debugPrint('Shikaku restore failed: $error\n$stack');
      if (mounted && _stage.stageId == stageId) {
        setState(() {
          _restoring = false;
          _status = gameText(context, 'بدأت مرحلة محلية جديدة.', 'A new local stage was started.');
        });
      }
    }
  }

  List<Map<String, int>> _answerPayload() {
    final snapshot = _engine.saveSession(_session);
    return snapshot.rectangles
        .map((rectangle) => <String, int>{
              'top': rectangle.top,
              'left': rectangle.left,
              'height': rectangle.height,
              'width': rectangle.width,
            })
        .toList()
      ..sort((a, b) {
        final rowOrder = a['top']!.compareTo(b['top']!);
        return rowOrder != 0 ? rowOrder : a['left']!.compareTo(b['left']!);
      });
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
      completionAnswer: _answerPayload(),
      snapshot: <String, Object?>{
        'moves': snapshot.moves,
        'rectangles': snapshot.rectangles
            .map((rectangle) => <int>[
                  rectangle.top,
                  rectangle.left,
                  rectangle.height,
                  rectangle.width,
                ])
            .toList(),
        'stageNumber': _stage.stageNumber,
      },
    );
  }

  void _persistQuietly() {
    unawaited(_persist().catchError((Object error, StackTrace stack) {
      debugPrint('Shikaku save failed: $error\n$stack');
      if (mounted) setState(() => _status = gameText(context, gameText(context, 'تعذر حفظ التقدم محلياً.', 'Could not save progress on this device.'), 'Could not save progress on this device.'));
    }));
  }

  ShikakuCell _cellAt(Offset position, Size size) {
    final column = (position.dx / (size.width / _puzzle.width))
        .floor()
        .clamp(0, _puzzle.width - 1)
        .toInt();
    final row = (position.dy / (size.height / _puzzle.height))
        .floor()
        .clamp(0, _puzzle.height - 1)
        .toInt();
    return ShikakuCell(row, column);
  }

  void _startDrag(DragStartDetails details, Size size) {
    if (_restoring || _switching ||
        _engine.validate(_session).isComplete) {
      return;
    }
    final cell = _cellAt(details.localPosition, size);
    setState(() {
      _dragStart = cell;
      _dragEnd = cell;
    });
  }

  void _updateDrag(DragUpdateDetails details, Size size) {
    if (_dragStart == null || _switching) return;
    setState(() => _dragEnd = _cellAt(details.localPosition, size));
  }

  void _finishDrag() {
    final start = _dragStart;
    final end = _dragEnd;
    if (start == null || end == null || _restoring || _switching) return;

    final top = start.row < end.row ? start.row : end.row;
    final left = start.column < end.column ? start.column : end.column;
    final height = (start.row - end.row).abs() + 1;
    final width = (start.column - end.column).abs() + 1;

    final result = _engine.applyMove(
      _session,
      ShikakuMove(
        top: top,
        left: left,
        height: height,
        width: width,
      ),
    );
    final validation = _engine.validate(_session);
    setState(() {
      _dragStart = null;
      _dragEnd = null;
      _status = result.accepted
          ? (validation.isComplete
              ? gameText(context, 'ممتاز! غطيت اللوحة في المرحلة ${_stage.stageNumber}.', 'Great! You covered the board in stage ${_stage.stageNumber}.')
              : gameText(context, 'تم اعتماد المستطيل.', 'Rectangle accepted.'))
          : gameText(context, 'المستطيل لا يطابق مساحة الرقم أو يحتوي رقماً آخر أو يتداخل.', 'The rectangle has the wrong area, contains another number, or overlaps another rectangle.');
    });
    if (result.accepted) _persistQuietly();
  }

  int? _clueAt(int row, int column) {
    for (final clue in _puzzle.clues) {
      if (clue.cell.row == row && clue.cell.column == column) {
        return clue.area;
      }
    }
    return null;
  }

  int _rectangleIndexAt(int row, int column) {
    for (var index = 0; index < _session.rectangles.length; index++) {
      if (_session.rectangles[index].contains(ShikakuCell(row, column))) {
        return index;
      }
    }
    return -1;
  }

  bool _isInPreview(int row, int column) {
    final start = _dragStart;
    final end = _dragEnd;
    if (start == null || end == null) return false;
    final top = start.row < end.row ? start.row : end.row;
    final bottom = start.row > end.row ? start.row : end.row;
    final left = start.column < end.column ? start.column : end.column;
    final right = start.column > end.column ? start.column : end.column;
    return row >= top && row <= bottom && column >= left && column <= right;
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
        _dragStart = null;
        _dragEnd = null;
        _status = gameText(context, gameText(context, 'يتم تحميل المرحلة $number…', 'Loading stage $number…'), 'Loading stage $number…');
      });
      await _restore();
    } catch (error, stack) {
      debugPrint('Shikaku stage switch failed: $error\n$stack');
      if (mounted) setState(() => _status = gameText(context, gameText(context, 'تعذر الانتقال إلى المرحلة.', 'Could not move to that stage.'), 'Could not move to that stage.'));
    } finally {
      if (mounted) setState(() => _switching = false);
    }
  }

  void _restart() {
    if (_switching) return;
    setState(() {
      _session = _engine.createSession(_puzzle);
      _sessionId = const Uuid().v4();
      _dragStart = null;
      _dragEnd = null;
      _status = gameText(context, gameText(context, 'أعيدت المرحلة.', 'Stage reset.'), 'Stage reset.');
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
    return Scaffold(
      appBar: AppBar(
        title: const Text('Shikaku 5×5'),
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
            padding: const EdgeInsets.all(16),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(gameText(context, gameText(context, 'المرحلة ${_stage.stageNumber}', 'Stage ${_stage.stageNumber}'), 'Stage ${_stage.stageNumber}')),
                    Chip(label: Text(_difficultyLabel(_stage.difficulty))),
                    Text('${_session.rectangles.length}/${_puzzle.clues.length}'),
                  ],
                ),
                const SizedBox(height: 8),
                const Text(
                  gameText(context, 'اسحب من خلية إلى أخرى لرسم مستطيل. يجب أن يحتوي رقماً واحداً فقط ومساحته تساوي الرقم.', 'Drag between cells to draw a rectangle. It must contain exactly one number and have an area equal to that number.'),
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 14),
                AspectRatio(
                  aspectRatio: _puzzle.width / _puzzle.height,
                  child: LayoutBuilder(
                    builder: (context, constraints) {
                      final size = Size(
                        constraints.maxWidth,
                        constraints.maxHeight,
                      );
                      return GestureDetector(
                        behavior: HitTestBehavior.opaque,
                        onPanStart: (details) => _startDrag(details, size),
                        onPanUpdate: (details) => _updateDrag(details, size),
                        onPanEnd: (_) => _finishDrag(),
                        onPanCancel: () => setState(() {
                          _dragStart = null;
                          _dragEnd = null;
                        }),
                        child: GridView.builder(
                          physics: const NeverScrollableScrollPhysics(),
                          gridDelegate:
                              const SliverGridDelegateWithFixedCrossAxisCount(
                            crossAxisCount: 5,
                            mainAxisSpacing: 1,
                            crossAxisSpacing: 1,
                          ),
                          itemCount: 25,
                          itemBuilder: (context, index) {
                            final row = index ~/ 5;
                            final column = index % 5;
                            final clue = _clueAt(row, column);
                            final rectangleIndex =
                                _rectangleIndexAt(row, column);
                            final inPreview = _isInPreview(row, column);
                            final background = rectangleIndex >= 0
                                ? _rectangleColors[
                                    rectangleIndex % _rectangleColors.length]
                                : inPreview
                                    ? Theme.of(context)
                                        .colorScheme
                                        .primaryContainer
                                    : Theme.of(context)
                                        .colorScheme
                                        .surfaceContainerHighest;
                            return Container(
                              decoration: BoxDecoration(
                                color: background,
                                border: Border.all(
                                  color: inPreview
                                      ? Theme.of(context).colorScheme.primary
                                      : Theme.of(context)
                                          .colorScheme
                                          .outlineVariant,
                                  width: inPreview ? 2 : 0.8,
                                ),
                              ),
                              child: Center(
                                child: clue == null
                                    ? (rectangleIndex >= 0
                                        ? const Icon(Icons.check, size: 18)
                                        : null)
                                    : Text(
                                        clue.toString(),
                                        style: Theme.of(context)
                                            .textTheme
                                            .titleLarge
                                            ?.copyWith(
                                              fontWeight: FontWeight.bold,
                                            ),
                                      ),
                              ),
                            );
                          },
                        ),
                      );
                    },
                  ),
                ),
                const SizedBox(height: 14),
                Text(_status.isEmpty ? gameText(context, 'اسحب لرسم مستطيل يحتوي رقماً واحداً ومساحته تساوي الرقم.', 'Drag to draw a rectangle containing exactly one number and with an area equal to that number.') : _status, textAlign: TextAlign.center),
                if (_restoring || _switching) ...[
                  const SizedBox(height: 12),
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
