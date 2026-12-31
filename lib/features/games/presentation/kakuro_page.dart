import 'dart:async';
import 'dart:convert';
import 'package:material_ui/material_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:uuid/uuid.dart';
import 'package:go_router/go_router.dart';
import '../../../core/bootstrap/app_bootstrap.dart';
import '../data/local_session_repository.dart';
import '../domain/kakuro_engine.dart';
import 'game_hint_action.dart';
import '../content/kakuro_stage_generator.dart';

class KakuroPage extends StatefulWidget {
  const KakuroPage({super.key, this.stageNumber = 1});
  final int stageNumber;
  @override
  State<KakuroPage> createState() => _KakuroPageState();
}

class _KakuroPageState extends State<KakuroPage> with WidgetsBindingObserver {
  late final String stageId;
  late final KakuroEngine engine;
  late final KakuroPuzzle puzzle;
  late final LocalSessionRepository sessions;
  late final String? userId;
  late KakuroSession session;
  late String sessionId;
  int? selectedRow;
  int? selectedColumn;
  bool restoring = true;
  String status = 'كل صف وعمود له مجموع محدد، ولا يتكرر رقم داخل المجموعة.';

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    engine = KakuroEngine();
    final generatedStage = KakuroStageGenerator()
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
        final board = (data['board'] as List).map((row) => (row as List).cast<int>()).toList();
        session = engine.restoreSession(KakuroSnapshot(
          puzzle: puzzle,
          board: board,
          moves: data['moves'] as int,
          errors: data['errors'] as int,
        ));
        sessionId = saved.sessionId;
      }
      setState(() { restoring = false; status = 'تم استعادة تقدمك المحلي.'; });
    } catch (error, stack) {
      debugPrint('Kakuro restore failed: $error\n$stack');
      if (mounted) setState(() { restoring = false; status = 'بدأت جلسة جديدة.'; });
    }
  }

  Future<void> persist() async {
    final snapshot = engine.saveSession(session);
    await sessions.save(
      sessionId: sessionId, gameId: engine.gameId, stageId: stageId,
      state: engine.validate(session).isComplete ? 'completed' : 'in_progress',
      userId: userId,
      stageNumber: widget.stageNumber,
      contentVersion: 2, moveCount: snapshot.moves, errorCount: snapshot.errors,
      completionAnswer: snapshot.board,
      snapshot: {'board': snapshot.board, 'moves': snapshot.moves, 'errors': snapshot.errors},
    );
  }

  void persistQuietly() {
    unawaited(persist().catchError((Object error, StackTrace stack) {
      debugPrint('Kakuro save failed: $error\n$stack');
      if (mounted) setState(() => status = 'تعذر حفظ التقدم محلياً.');
    }));
  }

  void enter(int value) {
    if (restoring || selectedRow == null || selectedColumn == null) {
      setState(() => status = 'اختر خلية أولاً.');
      return;
    }
    final result = engine.applyMove(session, KakuroMove(selectedRow!, selectedColumn!, value));
    final validation = engine.validate(session);
    setState(() {
      status = result.accepted
          ? (validation.isComplete ? 'ممتاز! تحققت جميع المجاميع.' : 'تم حفظ الحركة.')
          : 'الرقم يخالف مجموع الصف أو العمود أو يكرر رقماً.';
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

  int sumFor(KakuroRunDirection direction, int row, int col) {
    final runs = puzzle.runs.where((run) => run.direction == direction && run.cells.any((cell) => cell.row == row && cell.column == col));
    return runs.isEmpty ? 0 : runs.first.target;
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
      title: Text('Kakuro 2×2 · ${widget.stageNumber}/500'),
      actions: [
          GameHintAction(onGenerate: (level) => engine.generateHint(session, level), enabled: !restoring),IconButton(onPressed: restoring ? null : restart, icon: const Icon(Icons.restart_alt))],
    ),
    body: Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 440),
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Row(mainAxisAlignment: MainAxisAlignment.spaceEvenly, children: [
                Text('الحركات: ' + session.moves.toString()),
                Text('الأخطاء: ' + session.errors.toString()),
              ]),
              const SizedBox(height: 16),
              for (var row = 0; row < 2; row++)
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    for (var col = 0; col < 2; col++)
                      Padding(
                        padding: const EdgeInsets.all(5),
                        child: InkWell(
                          borderRadius: BorderRadius.circular(14),
                          onTap: () => setState(() { selectedRow = row; selectedColumn = col; }),
                          child: Container(
                            width: 112,
                            height: 100,
                            decoration: BoxDecoration(
                              color: selectedRow == row && selectedColumn == col
                                  ? Theme.of(context).colorScheme.primaryContainer
                                  : Theme.of(context).colorScheme.surfaceContainerHighest,
                              borderRadius: BorderRadius.circular(14),
                              border: Border.all(color: Theme.of(context).colorScheme.outlineVariant, width: 2),
                            ),
                            child: Stack(children: [
                              Positioned(top: 4, left: 7, child: Text('↓' + sumFor(KakuroRunDirection.down, row, col).toString(), style: Theme.of(context).textTheme.labelSmall)),
                              Positioned(bottom: 4, right: 7, child: Text('→' + sumFor(KakuroRunDirection.across, row, col).toString(), style: Theme.of(context).textTheme.labelSmall)),
                              Center(child: Text(session.board[row][col] == 0 ? '·' : session.board[row][col].toString(), style: Theme.of(context).textTheme.headlineMedium)),
                            ]),
                          ),
                        ),
                      ),
                  ],
                ),
              const SizedBox(height: 20),
              Wrap(
                alignment: WrapAlignment.center,
                spacing: 8,
                children: List.generate(9, (index) => SizedBox(width: 44, child: FilledButton.tonal(onPressed: () => enter(index + 1), child: Text((index + 1).toString())))),
              ),
              TextButton(onPressed: () => enter(0), child: const Text('مسح الخلية')),
              const SizedBox(height: 10),
              Text(status, textAlign: TextAlign.center),
              const SizedBox(height: 12),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  OutlinedButton.icon(
                    onPressed: widget.stageNumber <= 1
                        ? null
                        : () => context.go(
                              '/games/kakuro?stage=${widget.stageNumber - 1}',
                            ),
                    icon: const Icon(Icons.chevron_left),
                    label: const Text('السابق'),
                  ),
                  FilledButton.icon(
                    onPressed: widget.stageNumber >= 500
                        ? null
                        : () => context.go(
                              '/games/kakuro?stage=${widget.stageNumber + 1}',
                            ),
                    icon: const Icon(Icons.chevron_right),
                    label: const Text('التالي'),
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
