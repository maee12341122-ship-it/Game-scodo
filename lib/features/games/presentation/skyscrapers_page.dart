import 'dart:async';
import 'dart:convert';
import 'package:material_ui/material_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:uuid/uuid.dart';
import '../../../core/bootstrap/app_bootstrap.dart';
import '../data/local_session_repository.dart';
import '../domain/skyscrapers_engine.dart';

class SkyscrapersPage extends StatefulWidget {
  const SkyscrapersPage({super.key});
  @override
  State<SkyscrapersPage> createState() => _SkyscrapersPageState();
}

class _SkyscrapersPageState extends State<SkyscrapersPage> with WidgetsBindingObserver {
  static const stageId = 'skyscrapers.standard.4x4.demo';
  late final SkyscrapersEngine engine;
  late final SkyscrapersPuzzle puzzle;
  late final LocalSessionRepository sessions;
  late final String? userId;
  late SkyscrapersSession session;
  late String sessionId;
  int? selectedRow;
  int? selectedColumn;
  bool restoring = true;
  String status = 'املأ اللوحة من 1 إلى 4، مع مراعاة أعداد المباني الظاهرة من كل جهة.';

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    engine = SkyscrapersEngine();
    puzzle = SkyscrapersPuzzle(
      size: 4,
      givens: const [
        [1, 2, 0, 4],
        [3, 0, 1, 2],
        [2, 1, 4, 0],
        [0, 3, 2, 1],
      ],
      top: const [3, 2, 2, 1],
      bottom: const [1, 2, 2, 3],
      left: const [4, 2, 2, 1],
      right: const [1, 2, 2, 4],
    );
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
        final board = (data['board'] as List).map((row) => (row as List).cast<int>()).toList();
        session = engine.restoreSession(SkyscrapersSnapshot(
          puzzle: puzzle, board: board,
          moves: data['moves'] as int,
          errors: data['errors'] as int,
        ));
        sessionId = saved.sessionId;
      }
      setState(() { restoring = false; status = 'تم استعادة التقدم المحلي.'; });
    } catch (error, stack) {
      debugPrint('Skyscrapers restore failed: $error\n$stack');
      if (mounted) setState(() { restoring = false; status = 'بدأت مرحلة جديدة.'; });
    }
  }

  Future<void> persist() async {
    final s = engine.saveSession(session);
    await sessions.save(
      sessionId: sessionId, gameId: engine.gameId, stageId: stageId,
      state: engine.validate(session).isComplete ? 'completed' : 'in_progress',
      userId: userId, moveCount: s.moves, errorCount: s.errors,
      completionAnswer: const <List<int>>[
        <int>[1, 2, 3, 4], <int>[3, 4, 1, 2],
        <int>[2, 1, 4, 3], <int>[4, 3, 2, 1],
      ],
      snapshot: {'board': s.board, 'moves': s.moves, 'errors': s.errors},
    );
  }

  void persistQuietly() {
    unawaited(persist().catchError((Object error, StackTrace stack) {
      debugPrint('Skyscrapers save failed: $error\n$stack');
      if (mounted) setState(() => status = 'تعذر حفظ التقدم محلياً.');
    }));
  }

  void enter(int value) {
    if (restoring || selectedRow == null || selectedColumn == null) {
      setState(() => status = 'اختر خلية غير ثابتة أولاً.');
      return;
    }
    final result = engine.applyMove(session, SkyscrapersMove(selectedRow!, selectedColumn!, value));
    final validation = engine.validate(session);
    setState(() {
      status = result.accepted
          ? (validation.isComplete ? 'ممتاز! اكتشفت ترتيب المباني الصحيح.' : 'تم حفظ الحركة.')
          : 'الرقم يسبب تعارضاً في الصف أو العمود أو في أرقام الرؤية.';
    });
    persistQuietly();
  }

  void restart() {
    setState(() {
      session = engine.createSession(puzzle);
      sessionId = const Uuid().v4();
      selectedRow = null;
      selectedColumn = null;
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
      title: const Text('Skyscrapers 4×4'),
      actions: [IconButton(onPressed: restoring ? null : restart, icon: const Icon(Icons.restart_alt))],
    ),
    body: Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 520),
        child: Padding(
          padding: const EdgeInsets.all(18),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Row(mainAxisAlignment: MainAxisAlignment.center, children: puzzle.top.map((n) => SizedBox(width: 52, child: Center(child: Text(n.toString(), style: Theme.of(context).textTheme.titleMedium)))).toList()),
              const SizedBox(height: 4),
              for (var row = 0; row < 4; row++)
                Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                  SizedBox(width: 32, child: Center(child: Text(puzzle.left[row].toString()))),
                  for (var col = 0; col < 4; col++)
                    Padding(
                      padding: const EdgeInsets.all(2),
                      child: SizedBox(
                        width: 48, height: 48,
                        child: InkWell(
                          onTap: puzzle.givens[row][col] != 0 ? null : () => setState(() { selectedRow = row; selectedColumn = col; }),
                          child: Container(
                            decoration: BoxDecoration(
                              color: selectedRow == row && selectedColumn == col
                                  ? Theme.of(context).colorScheme.primaryContainer
                                  : Theme.of(context).colorScheme.surfaceContainerHighest,
                              borderRadius: BorderRadius.circular(8),
                              border: Border.all(color: Theme.of(context).colorScheme.outlineVariant),
                            ),
                            child: Center(child: Text(session.board[row][col] == 0 ? '' : session.board[row][col].toString(), style: Theme.of(context).textTheme.titleLarge?.copyWith(fontWeight: puzzle.givens[row][col] != 0 ? FontWeight.bold : FontWeight.normal))),
                          ),
                        ),
                      ),
                    ),
                  SizedBox(width: 32, child: Center(child: Text(puzzle.right[row].toString()))),
                ]),
              const SizedBox(height: 4),
              Row(mainAxisAlignment: MainAxisAlignment.center, children: puzzle.bottom.map((n) => SizedBox(width: 52, child: Center(child: Text(n.toString(), style: Theme.of(context).textTheme.titleMedium)))).toList()),
              const SizedBox(height: 16),
              Wrap(
                alignment: WrapAlignment.center,
                spacing: 7,
                children: List.generate(4, (index) => FilledButton.tonal(onPressed: () => enter(index + 1), child: Text((index + 1).toString()))),
              ),
              const SizedBox(height: 12),
              Text(status, textAlign: TextAlign.center),
              if (restoring) const Padding(padding: EdgeInsets.all(10), child: CircularProgressIndicator()),
            ],
          ),
        ),
      ),
    ),
  );
}
