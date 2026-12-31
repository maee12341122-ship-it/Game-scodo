import 'dart:async';
import 'dart:convert';
import 'package:material_ui/material_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:uuid/uuid.dart';
import 'package:go_router/go_router.dart';
import '../../../core/bootstrap/app_bootstrap.dart';
import '../data/local_session_repository.dart';
import '../domain/laser_lab_engine.dart';
import 'game_hint_action.dart';
import 'game_text.dart';
import '../content/laser_lab_stage_generator.dart';

class LaserLabPage extends StatefulWidget {
  const LaserLabPage({super.key, this.stageNumber = 1});

  final int stageNumber;
  @override
  State<LaserLabPage> createState() => _LaserLabPageState();
}

class _LaserLabPageState extends State<LaserLabPage> with WidgetsBindingObserver {
  late final String stageId;
  late final LaserLabEngine engine;
  late final LaserPuzzle puzzle;
  late final LocalSessionRepository sessions;
  late final String? userId;
  late LaserSession session;
  late String sessionId;
  bool restoring = true;
  String status = '';

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    engine = LaserLabEngine();
    final generatedStage = LaserLabStageGenerator()
        .generatePack(count: widget.stageNumber)
        .last;
    stageId = generatedStage.stageId;
    puzzle = generatedStage.puzzle;
    sessions = LocalSessionRepository(AppBootstrap.database);
    userId = AppBootstrap.isSupabaseInitialized ? Supabase.instance.client.auth.currentUser?.id : null;
    sessionId = const Uuid().v4();
    session = engine.createSession(puzzle);
    unawaited(restore());
  }

  Future<void> restore() async {
    try {
      final saved = await sessions.latest(gameId: engine.gameId, stageId: stageId, userId: userId);
      if (!mounted) return;
      if (saved != null) {
        final data = jsonDecode(saved.snapshotJson) as Map<String, dynamic>;
        final mirrors = <LaserCell, LaserMirror>{};
        for (final item in (data['mirrors'] as List)) {
          final v = (item as List).cast<int>();
          mirrors[LaserCell(v[0], v[1])] = v[2] == 0 ? LaserMirror.slash : LaserMirror.backslash;
        }
        session = engine.restoreSession(LaserSnapshot(
          puzzle: puzzle, mirrors: mirrors, rotations: data['rotations'] as int,
        ));
        sessionId = saved.sessionId;
      }
      setState(() { restoring = false; status = messageForTrace(); });
    } catch (error, stack) {
      debugPrint('Laser Lab restore failed: $error\n$stack');
      if (mounted) setState(() { restoring = false; status = gameText(context, 'بدأت مرحلة جديدة.', 'A new stage was started.'); });
    }
  }

  String messageForTrace() {
    final trace = engine.trace(session);
    if (trace.reachedTarget) return gameText(context, 'وصل الشعاع إلى الهدف!', 'The beam reached the target!');
    if (trace.loopDetected) return gameText(context, 'الشعاع دخل في حلقة؛ غيّر اتجاه المرآة.', 'The beam entered a loop. Change the mirror direction.');
    return trace.blocked ? gameText(context, 'الشعاع يخرج من حدود اللوحة أو يصطدم بعائق.', 'The beam leaves the board or hits an obstacle.') : gameText(context, 'لم يصل الشعاع إلى الهدف بعد.', 'The beam has not reached the target yet.');
  }

  Future<void> persist() async {
    final s = engine.saveSession(session);
    await sessions.save(
      sessionId: sessionId, gameId: engine.gameId, stageId: stageId,
      state: engine.validate(session).isComplete ? 'completed' : 'in_progress',
      userId: userId,
      stageNumber: widget.stageNumber,
      contentVersion: 2, moveCount: s.rotations,
      completionAnswer: <String, Object?>{
        'mirrors': s.mirrors.entries
            .map((entry) => <String, Object>{
                  'row': entry.key.row,
                  'column': entry.key.column,
                  'orientation': entry.value == LaserMirror.slash
                      ? 'slash'
                      : 'backslash',
                })
            .toList()
          ..sort((a, b) {
            final rowOrder = (a['row'] as int).compareTo(b['row'] as int);
            return rowOrder != 0
                ? rowOrder
                : (a['column'] as int).compareTo(b['column'] as int);
          }),
      },
      snapshot: {
        'rotations': s.rotations,
        'mirrors': s.mirrors.entries.map((e) => [e.key.row, e.key.column, e.value == LaserMirror.slash ? 0 : 1]).toList(),
      },
    );
  }

  void persistQuietly() {
    unawaited(persist().catchError((Object error, StackTrace stack) {
      debugPrint('Laser Lab save failed: $error\n$stack');
      if (mounted) setState(() => status = gameText(context, gameText(context, 'تعذر حفظ التقدم محلياً.', 'Could not save progress on this device.'), 'Could not save progress on this device.'));
    }));
  }

  void rotateMirror() {
    if (restoring) return;
    final cell = session.mirrors.keys.first;
    final result = engine.applyMove(session, LaserMove(cell));
    setState(() => status = result.accepted ? messageForTrace() : gameText(context, 'تعذر تدوير المرآة.', 'Could not rotate the mirror.'));
    if (result.accepted) persistQuietly();
  }

  void restart() {
    setState(() {
      session = engine.createSession(puzzle);
      sessionId = const Uuid().v4();
      status = messageForTrace();
    });
    persistQuietly();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.inactive || state == AppLifecycleState.paused || state == AppLifecycleState.detached) persistQuietly();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final trace = engine.trace(session);
    return Scaffold(
      appBar: AppBar(
        title: Text('Laser Lab · ${widget.stageNumber}/500'),
        actions: [
          GameHintAction(onGenerate: (level) => engine.generateHint(session, level), enabled: !restoring),IconButton(onPressed: restoring ? null : restart, icon: const Icon(Icons.restart_alt))],
      ),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 470),
          child: Padding(
            padding: const EdgeInsets.all(20),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                AspectRatio(
                  aspectRatio: 1,
                  child: GridView.builder(
                    physics: const NeverScrollableScrollPhysics(),
                    gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(crossAxisCount: puzzle.width, mainAxisSpacing: 4, crossAxisSpacing: 4),
                    itemCount: puzzle.width * puzzle.height,
                    itemBuilder: (context, index) {
                      final row = index ~/ puzzle.width;
                      final col = index % puzzle.width;
                      final cell = LaserCell(row, col);
                      final mirror = session.mirrors[cell];
                      final source = puzzle.source == cell;
                      final target = puzzle.target == cell;
                      final inPath = trace.path.contains(cell);
                      return Container(
                        decoration: BoxDecoration(
                          color: target
                              ? (trace.reachedTarget ? const Color(0xFFB9E8C7) : Theme.of(context).colorScheme.tertiaryContainer)
                              : source
                                  ? Theme.of(context).colorScheme.secondaryContainer
                                  : inPath
                                      ? Theme.of(context).colorScheme.primaryContainer
                                      : Theme.of(context).colorScheme.surfaceContainerHighest,
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: Theme.of(context).colorScheme.outlineVariant),
                        ),
                        child: Center(
                          child: mirror != null
                              ? Text(mirror == LaserMirror.slash ? '／' : '＼', style: Theme.of(context).textTheme.headlineLarge)
                              : source
                                  ? const Icon(Icons.bolt, size: 32)
                                  : target
                                      ? const Icon(Icons.flag, size: 30)
                                      : inPath
                                          ? const Icon(Icons.circle, size: 11)
                                          : null,
                        ),
                      );
                    },
                  ),
                ),
                const SizedBox(height: 16),
                FilledButton.icon(
                  onPressed: restoring || trace.reachedTarget ? null : rotateMirror,
                  icon: const Icon(Icons.rotate_right),
                  label: Text(gameText(context, 'دوّر المرآة', 'Rotate mirror')),
                ),
                const SizedBox(height: 12),
                Text(status.isEmpty ? gameText(context, 'وجّه الشعاع إلى الهدف بتدوير المرآة.', 'Rotate the mirror to direct the beam to the target.') : status, textAlign: TextAlign.center),
                const SizedBox(height: 12),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    OutlinedButton.icon(
                      onPressed: widget.stageNumber <= 1
                          ? null
                          : () => context.go(
                                '/games/laser_lab?stage=${widget.stageNumber - 1}',
                              ),
                      icon: const Icon(Icons.chevron_left),
                      label: Text(gameText(context, 'السابق', 'Previous')),
                    ),
                    FilledButton.icon(
                      onPressed: widget.stageNumber >= 500
                          ? null
                          : () => context.go(
                                '/games/laser_lab?stage=${widget.stageNumber + 1}',
                              ),
                      icon: const Icon(Icons.chevron_right),
                      label: Text(gameText(context, 'التالي', 'Next')),
                    ),
                  ],
                ),
                if (restoring)
                  const Padding(
                    padding: EdgeInsets.all(10),
                    child: CircularProgressIndicator(),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
