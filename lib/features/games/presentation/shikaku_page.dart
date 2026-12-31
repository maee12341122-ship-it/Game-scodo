import 'dart:async';
import 'dart:convert';
import 'package:material_ui/material_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:uuid/uuid.dart';
import '../../../core/bootstrap/app_bootstrap.dart';
import '../data/local_session_repository.dart';
import '../domain/shikaku_engine.dart';

class ShikakuPage extends StatefulWidget {
  const ShikakuPage({super.key});
  @override
  State<ShikakuPage> createState() => _ShikakuPageState();
}

class _ShikakuPageState extends State<ShikakuPage> with WidgetsBindingObserver {
  static const stageId = 'shikaku.rectangles.3x2.demo';
  late final ShikakuEngine engine;
  late final ShikakuPuzzle puzzle;
  late final LocalSessionRepository sessions;
  late final String? userId;
  late ShikakuSession session;
  late String sessionId;
  Offset? dragStart;
  Offset? dragEnd;
  bool restoring = true;
  String status = 'اسحب لرسم مستطيل يحتوي رقماً واحداً ومساحته تساوي الرقم.';

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    engine = ShikakuEngine();
    puzzle = ShikakuPuzzle(width: 3, height: 2, clues: const [
      ShikakuClue(cell: ShikakuCell(0, 1), area: 3),
      ShikakuClue(cell: ShikakuCell(1, 1), area: 3),
    ]);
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
        final rectangles = (data['rectangles'] as List).map((item) {
          final v = (item as List).cast<int>();
          if (v.length != 4) throw const FormatException('Bad rectangle');
          return ShikakuRectangle(top: v[0], left: v[1], height: v[2], width: v[3]);
        }).toList();
        session = engine.restoreSession(ShikakuSnapshot(puzzle: puzzle, rectangles: rectangles, moves: data['moves'] as int));
        sessionId = saved.sessionId;
      }
      setState(() { restoring = false; status = 'تم استعادة التقدم المحلي.'; });
    } catch (error, stack) {
      debugPrint('Shikaku restore failed: $error\n$stack');
      if (mounted) setState(() { restoring = false; status = 'بدأت مرحلة جديدة.'; });
    }
  }

  Future<void> persist() async {
    final s = engine.saveSession(session);
    await sessions.save(
      sessionId: sessionId, gameId: engine.gameId, stageId: stageId,
      state: engine.validate(session).isComplete ? 'completed' : 'in_progress',
      userId: userId, moveCount: s.moves,
      completionAnswer: s.rectangles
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
        }),
      snapshot: {
        'moves': s.moves,
        'rectangles': s.rectangles.map((r) => [r.top, r.left, r.height, r.width]).toList(),
      },
    );
  }

  void persistQuietly() {
    unawaited(persist().catchError((Object error, StackTrace stack) {
      debugPrint('Shikaku save failed: $error\n$stack');
      if (mounted) setState(() => status = 'تعذر حفظ التقدم محلياً.');
    }));
  }

  void finishDrag(Size size) {
    if (dragStart == null || dragEnd == null || restoring) return;
    final start = dragStart!;
    final end = dragEnd!;
    final startCol = (start.dx / (size.width / puzzle.width)).floor().clamp(0, puzzle.width - 1);
    final startRow = (start.dy / (size.height / puzzle.height)).floor().clamp(0, puzzle.height - 1);
    final endCol = (end.dx / (size.width / puzzle.width)).floor().clamp(0, puzzle.width - 1);
    final endRow = (end.dy / (size.height / puzzle.height)).floor().clamp(0, puzzle.height - 1);
    final top = startRow < endRow ? startRow : endRow;
    final left = startCol < endCol ? startCol : endCol;
    final height = (startRow - endRow).abs() + 1;
    final width = (startCol - endCol).abs() + 1;
    final result = engine.applyMove(session, ShikakuMove(top: top, left: left, height: height, width: width));
    final validation = engine.validate(session);
    setState(() {
      dragStart = null;
      dragEnd = null;
      status = result.accepted
          ? (validation.isComplete ? 'ممتاز! غطيت اللوحة كاملة.' : 'تم اعتماد المستطيل.')
          : 'المستطيل لا يطابق مساحة الرقم أو يتداخل مع مستطيل آخر.';
    });
    if (result.accepted) persistQuietly();
  }

  bool covered(int row, int col) => session.rectangles.any((r) => r.contains(ShikakuCell(row, col)));
  int? clueAt(int row, int col) {
    for (final clue in puzzle.clues) {
      if (clue.cell.row == row && clue.cell.column == col) return clue.area;
    }
    return null;
  }

  void restart() {
    setState(() {
      session = engine.createSession(puzzle);
      sessionId = const Uuid().v4();
      status = 'أعيدت المرحلة.';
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
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: const Text('Shikaku'),
      actions: [IconButton(onPressed: restoring ? null : restart, icon: const Icon(Icons.restart_alt))],
    ),
    body: Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 520),
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Text('المستطيلات: ' + session.rectangles.length.toString() + '/2'),
              const SizedBox(height: 16),
              AspectRatio(
                aspectRatio: 3 / 2,
                child: LayoutBuilder(builder: (context, constraints) {
                  final size = Size(constraints.maxWidth, constraints.maxHeight);
                  return GestureDetector(
                    onPanStart: (d) => setState(() { dragStart = d.localPosition; dragEnd = d.localPosition; }),
                    onPanUpdate: (d) => setState(() => dragEnd = d.localPosition),
                    onPanEnd: (_) => finishDrag(size),
                    child: GridView.builder(
                      physics: const NeverScrollableScrollPhysics(),
                      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(crossAxisCount: 3, mainAxisSpacing: 3, crossAxisSpacing: 3),
                      itemCount: 6,
                      itemBuilder: (context, index) {
                        final row = index ~/ 3;
                        final col = index % 3;
                        final clue = clueAt(row, col);
                        final filled = covered(row, col);
                        return Container(
                          decoration: BoxDecoration(
                            color: filled ? Theme.of(context).colorScheme.primaryContainer : Theme.of(context).colorScheme.surfaceContainerHighest,
                            borderRadius: BorderRadius.circular(10),
                            border: Border.all(color: Theme.of(context).colorScheme.outlineVariant),
                          ),
                          child: Center(child: clue == null ? (filled ? const Icon(Icons.check) : const Icon(Icons.crop_square_outlined)) : Text(clue.toString(), style: Theme.of(context).textTheme.headlineMedium?.copyWith(fontWeight: FontWeight.bold))),
                        );
                      },
                    ),
                  );
                }),
              ),
              const SizedBox(height: 14),
              Text(status, textAlign: TextAlign.center),
              if (restoring) const Padding(padding: EdgeInsets.all(10), child: CircularProgressIndicator()),
            ],
          ),
        ),
      ),
    ),
  );
}
