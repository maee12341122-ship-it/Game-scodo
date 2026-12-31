import 'dart:async';
import 'dart:convert';
import 'package:material_ui/material_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:uuid/uuid.dart';
import 'package:go_router/go_router.dart';
import '../../../core/bootstrap/app_bootstrap.dart';
import '../data/local_session_repository.dart';
import '../domain/battleships_engine.dart';
import 'game_hint_action.dart';
import 'game_text.dart';
import '../content/battleships_stage_generator.dart';

class BattleshipsPage extends StatefulWidget {
  const BattleshipsPage({super.key, this.stageNumber = 1});

  final int stageNumber;
  @override
  State<BattleshipsPage> createState() => _BattleshipsPageState();
}

class _BattleshipsPageState extends State<BattleshipsPage> with WidgetsBindingObserver {
  late final String stageId;
  late final BattleshipsEngine engine;
  late final BattleshipsPuzzle puzzle;
  late final LocalSessionRepository sessions;
  late final String? userId;
  late BattleshipsSession session;
  late String sessionId;
  int selectedRow = 0;
  int selectedColumn = 0;
  bool horizontal = true;
  bool restoring = true;
  String status = '';

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    engine = BattleshipsEngine();
    final generatedStage = BattleshipsStageGenerator()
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
        final entries = (data['placements'] as List).map((item) {
          final v = (item as List).cast<int>();
          if (v.length != 4) throw const FormatException('Bad ship placement');
          return BattleshipsPlacement(shipIndex: v[0], start: BattleshipsCell(v[1], v[2]), horizontal: v[3] == 1);
        }).toList();
        final placements = <int, BattleshipsPlacement>{for (final p in entries) p.shipIndex: p};
        session = engine.restoreSession(BattleshipsSnapshot(puzzle: puzzle, placements: placements, moves: data['moves'] as int));
        sessionId = saved.sessionId;
      }
      setState(() { restoring = false; status = gameText(context, 'تم استعادة التقدم المحلي.', 'Your local progress was restored.'); });
    } catch (error, stack) {
      debugPrint('Battleships restore failed: $error\n$stack');
      if (mounted) setState(() { restoring = false; status = gameText(context, 'بدأت مرحلة جديدة.', 'A new stage was started.'); });
    }
  }

  Future<void> persist() async {
    final s = engine.saveSession(session);
    await sessions.save(
      sessionId: sessionId, gameId: engine.gameId, stageId: stageId,
      state: engine.validate(session).isComplete ? 'completed' : 'in_progress',
      userId: userId,
      stageNumber: widget.stageNumber,
      contentVersion: 2, moveCount: s.moves,
      completionAnswer: s.placements.values
          .map((placement) => <String, Object>{
                'shipIndex': placement.shipIndex,
                'row': placement.start.row,
                'column': placement.start.column,
                'horizontal': placement.horizontal,
              })
          .toList()
        ..sort((a, b) =>
            (a['shipIndex'] as int).compareTo(b['shipIndex'] as int)),
      snapshot: {
        'moves': s.moves,
        'placements': s.placements.values.map((p) => [p.shipIndex, p.start.row, p.start.column, p.horizontal ? 1 : 0]).toList(),
      },
    );
  }

  void persistQuietly() {
    unawaited(persist().catchError((Object error, StackTrace stack) {
      debugPrint('Battleships save failed: $error\n$stack');
      if (mounted) setState(() => status = gameText(context, gameText(context, 'تعذر حفظ التقدم محلياً.', 'Could not save progress on this device.'), 'Could not save progress on this device.'));
    }));
  }

  void placeShip() {
    if (restoring) return;
    final result = engine.applyMove(session, BattleshipsMove(
      shipIndex: 0, row: selectedRow, column: selectedColumn, horizontal: horizontal,
    ));
    final validation = engine.validate(session);
    setState(() {
      status = result.accepted
          ? (validation.isComplete ? gameText(context, 'ممتاز! طابقت كل أعداد الصفوف والأعمدة.', 'Great! All row and column totals match.') : gameText(context, 'تم وضع السفينة.', 'Ship placed.'))
          : gameText(context, 'الموقع غير صالح أو يلامس سفينة أخرى.', 'That position is invalid or touches another ship.');
    });
    if (result.accepted) persistQuietly();
  }

  void restart() {
    setState(() {
      session = engine.createSession(puzzle);
      sessionId = const Uuid().v4();
      selectedRow = 0;
      selectedColumn = 0;
      status = gameText(context, gameText(context, 'أعيدت المرحلة.', 'Stage reset.'), 'Stage reset.');
    });
    persistQuietly();
  }

  bool occupied(int row, int col) {
    for (final p in session.placements.values) {
      if (p.cells(puzzle.fleet[p.shipIndex]).contains(BattleshipsCell(row, col))) return true;
    }
    return false;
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
      title: Text('Battleships · ${widget.stageNumber}/500'),
      actions: [
          GameHintAction(onGenerate: (level) => engine.generateHint(session, level), enabled: !restoring),IconButton(onPressed: restoring ? null : restart, icon: const Icon(Icons.restart_alt))],
    ),
    body: Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 480),
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Text(gameText(context, 'أعداد الصفوف: ', 'Row totals: ') + puzzle.rowCounts.join(' · ')),
              const SizedBox(height: 4),
              Text(gameText(context, 'أعداد الأعمدة: ', 'Column totals: ') + puzzle.columnCounts.join(' · ')),
              const SizedBox(height: 16),
              AspectRatio(
                aspectRatio: 1,
                child: GridView.builder(
                  physics: const NeverScrollableScrollPhysics(),
                  gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(crossAxisCount: puzzle.width, mainAxisSpacing: 3, crossAxisSpacing: 3),
                  itemCount: puzzle.width * puzzle.height,
                  itemBuilder: (context, index) {
                    final row = index ~/ puzzle.width;
                    final col = index % puzzle.width;
                    final selected = selectedRow == row && selectedColumn == col;
                    return InkWell(
                      onTap: () => setState(() { selectedRow = row; selectedColumn = col; }),
                      child: Container(
                        decoration: BoxDecoration(
                          color: occupied(row, col) ? Theme.of(context).colorScheme.primaryContainer : selected ? Theme.of(context).colorScheme.secondaryContainer : Theme.of(context).colorScheme.surfaceContainerHighest,
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(color: Theme.of(context).colorScheme.outlineVariant),
                        ),
                        child: Center(child: occupied(row, col) ? const Icon(Icons.directions_boat) : selected ? const Icon(Icons.add) : null),
                      ),
                    );
                  },
                ),
              ),
              const SizedBox(height: 12),
              SegmentedButton<bool>(
                segments: const [
                  ButtonSegment(value: true, label: Text(gameText(context, 'أفقي', 'Horizontal'))),
                  ButtonSegment(value: false, label: Text(gameText(context, 'عمودي', 'Vertical'))),
                ],
                selected: {horizontal},
                onSelectionChanged: (v) => setState(() => horizontal = v.first),
              ),
              const SizedBox(height: 10),
              FilledButton(onPressed: restoring || session.placements.isNotEmpty ? null : placeShip, child: Text(gameText(context, 'ضع السفينة بطول 2', 'Place the length-2 ship'))),
              const SizedBox(height: 12),
              Text(status.isEmpty ? gameText(context, 'ضع السفينة بطول خانتين وفق أعداد الصفوف والأعمدة.', 'Place the two-cell ship using the row and column totals.') : status, textAlign: TextAlign.center),
              const SizedBox(height: 12),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  OutlinedButton.icon(
                    onPressed: widget.stageNumber <= 1
                        ? null
                        : () => context.go(
                              '/games/battleships?stage=${widget.stageNumber - 1}',
                            ),
                    icon: const Icon(Icons.chevron_left),
                    label: Text(gameText(context, 'السابق', 'Previous')),
                  ),
                  FilledButton.icon(
                    onPressed: widget.stageNumber >= 500
                        ? null
                        : () => context.go(
                              '/games/battleships?stage=${widget.stageNumber + 1}',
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
