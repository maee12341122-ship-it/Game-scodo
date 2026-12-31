import 'dart:async';
import 'dart:convert';
import 'package:material_ui/material_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:uuid/uuid.dart';
import '../../../core/bootstrap/app_bootstrap.dart';
import '../data/local_session_repository.dart';
import '../domain/futoshiki_engine.dart';

class FutoshikiPage extends StatefulWidget {
  const FutoshikiPage({super.key});
  @override
  State<FutoshikiPage> createState() => _FutoshikiPageState();
}

class _FutoshikiPageState extends State<FutoshikiPage>
    with WidgetsBindingObserver {
  static const stageId = 'futoshiki.classic.4x4.demo';
  late final FutoshikiEngine engine;
  late final FutoshikiPuzzle puzzle;
  late final LocalSessionRepository sessions;
  late final String? userId;
  late FutoshikiSession session;
  late String sessionId;
  int? selectedRow;
  int? selectedColumn;
  bool restoring = true;
  String status = 'أكمل الصفوف والأعمدة مع احترام إشارات الأصغر والأكبر.';

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    engine = FutoshikiEngine();
    puzzle = FutoshikiPuzzle(
      size: 4,
      givens: const [
        [1, 0, 3, 4],
        [3, 4, 0, 2],
        [2, 1, 4, 0],
        [4, 3, 2, 1],
      ],
      inequalities: const [
        FutoshikiInequality(smaller: FutoshikiCell(0, 1), larger: FutoshikiCell(0, 2)),
        FutoshikiInequality(smaller: FutoshikiCell(1, 2), larger: FutoshikiCell(1, 3)),
        FutoshikiInequality(smaller: FutoshikiCell(2, 1), larger: FutoshikiCell(2, 2)),
      ],
    );
    sessions = LocalSessionRepository(AppBootstrap.database);
    userId = AppBootstrap.isSupabaseInitialized
        ? Supabase.instance.client.auth.currentUser?.id
        : null;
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
        session = engine.restoreSession(FutoshikiSnapshot(
          puzzle: puzzle,
          board: board,
          moves: data['moves'] as int,
          errors: data['errors'] as int,
        ));
        sessionId = saved.sessionId;
      }
      setState(() { restoring = false; status = 'تم استعادة تقدمك المحلي.'; });
    } catch (error, stack) {
      debugPrint('Futoshiki restore failed: $error\n$stack');
      if (mounted) setState(() { restoring = false; status = 'بدأت جلسة جديدة.'; });
    }
  }

  Future<void> persist() async {
    final snapshot = engine.saveSession(session);
    await sessions.save(
      sessionId: sessionId,
      gameId: engine.gameId,
      stageId: stageId,
      state: engine.validate(session).isComplete ? 'completed' : 'in_progress',
      userId: userId,
      moveCount: snapshot.moves,
      errorCount: snapshot.errors,
      completionAnswer: const <List<int>>[
        <int>[1, 2, 3, 4], <int>[3, 4, 1, 2],
        <int>[2, 1, 4, 3], <int>[4, 3, 2, 1],
      ],
      snapshot: {'board': snapshot.board, 'moves': snapshot.moves, 'errors': snapshot.errors},
    );
  }

  void persistQuietly() {
    unawaited(persist().catchError((Object error, StackTrace stack) {
      debugPrint('Futoshiki save failed: $error\n$stack');
      if (mounted) setState(() => status = 'تعذر حفظ التقدم محلياً.');
    }));
  }

  void enter(int value) {
    if (restoring || selectedRow == null || selectedColumn == null) {
      setState(() => status = 'اختر خلية غير ثابتة أولاً.');
      return;
    }
    final result = engine.applyMove(session, FutoshikiMove(selectedRow!, selectedColumn!, value));
    final validation = engine.validate(session);
    setState(() {
      status = result.accepted
          ? (validation.isComplete ? 'ممتاز! حللت المرحلة.' : 'تم حفظ الحركة.')
          : 'الرقم يسبب تعارضاً في الصف أو العمود أو الإشارة.';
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

  String inequalityAt(int row, int column) {
    for (final rule in puzzle.inequalities) {
      if (rule.smaller.row == row && rule.smaller.column == column) return '<';
      if (rule.larger.row == row && rule.larger.column == column) return '>';
    }
    return '';
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.inactive || state == AppLifecycleState.paused || state == AppLifecycleState.detached) {
      persistQuietly();
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: const Text('Futoshiki 4×4'),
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
              const Text('الأرقام 1 إلى 4 دون تكرار في الصف أو العمود.'),
              const SizedBox(height: 12),
              AspectRatio(
                aspectRatio: 1,
                child: GridView.builder(
                  physics: const NeverScrollableScrollPhysics(),
                  gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                    crossAxisCount: 4, mainAxisSpacing: 3, crossAxisSpacing: 3,
                  ),
                  itemCount: 16,
                  itemBuilder: (context, index) {
                    final row = index ~/ 4;
                    final col = index % 4;
                    final fixed = puzzle.givens[row][col] != 0;
                    final selected = selectedRow == row && selectedColumn == col;
                    return InkWell(
                      onTap: fixed ? null : () => setState(() { selectedRow = row; selectedColumn = col; }),
                      child: Container(
                        decoration: BoxDecoration(
                          color: selected ? Theme.of(context).colorScheme.primaryContainer : Theme.of(context).colorScheme.surfaceContainerHighest,
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(color: selected ? Theme.of(context).colorScheme.primary : Theme.of(context).colorScheme.outlineVariant, width: selected ? 2 : 1),
                        ),
                        child: Stack(children: [
                          Center(child: Text(session.board[row][col] == 0 ? '' : session.board[row][col].toString(), style: Theme.of(context).textTheme.headlineMedium?.copyWith(fontWeight: fixed ? FontWeight.bold : FontWeight.w500))),
                          if (inequalityAt(row, col).isNotEmpty)
                            Positioned(top: 3, right: 5, child: Text(inequalityAt(row, col), style: Theme.of(context).textTheme.labelSmall)),
                        ]),
                      ),
                    );
                  },
                ),
              ),
              const SizedBox(height: 16),
              Wrap(
                alignment: WrapAlignment.center,
                spacing: 8,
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
