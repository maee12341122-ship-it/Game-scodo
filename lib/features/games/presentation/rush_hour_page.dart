import 'dart:async';
import 'dart:convert';
import 'package:material_ui/material_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:uuid/uuid.dart';
import 'package:go_router/go_router.dart';
import '../../../core/bootstrap/app_bootstrap.dart';
import '../data/local_session_repository.dart';
import '../domain/rush_hour_engine.dart';
import '../domain/engine_contract.dart';
import 'game_hint_action.dart';
import 'game_text.dart';
import '../content/rush_hour_stage_generator.dart';

class RushHourPage extends StatefulWidget {
  const RushHourPage({super.key, this.stageNumber = 1});
  final int stageNumber;
  @override
  State<RushHourPage> createState() => _RushHourPageState();
}

class _RushHourPageState extends State<RushHourPage> with WidgetsBindingObserver {
  late final String stageId;
  late final RushHourEngine engine;
  late final RushHourPuzzle puzzle;
  late final LocalSessionRepository sessions;
  late final String? userId;
  late RushHourSession session;
  late String sessionId;
  String selectedVehicle = 'red';
  bool restoring = true;
  String status = '';

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    engine = RushHourEngine();
    final generatedStage = RushHourStageGenerator()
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
        final positions = (data['vehicles'] as Map<String, dynamic>);
        final vehicles = <String, RushHourVehicle>{};
        for (final template in puzzle.vehicles) {
          final pos = (positions[template.id] as List).cast<int>();
          vehicles[template.id] = RushHourVehicle(
            id: template.id, length: template.length, axis: template.axis,
            row: pos[0], column: pos[1],
          );
        }
        session = engine.restoreSession(RushHourSnapshot(puzzle: puzzle, vehicles: vehicles, moves: data['moves'] as int));
        sessionId = saved.sessionId;
      }
      setState(() { restoring = false; status = gameText(context, 'تم استعادة وضع السيارات.', 'The car positions were restored.'); });
    } catch (error, stack) {
      debugPrint('Rush Hour restore failed: $error\n$stack');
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
      completionAnswer: <String, Object?>{
        'finalVehicles': <String, List<int>>{
          'red': <int>[
            s.vehicles['red']!.row,
            s.vehicles['red']!.column,
          ],
        },
      },
      snapshot: {
        'moves': s.moves,
        'vehicles': {for (final e in s.vehicles.entries) e.key: [e.value.row, e.value.column]},
      },
    );
  }

  void persistQuietly() {
    unawaited(persist().catchError((Object error, StackTrace stack) {
      debugPrint('Rush Hour save failed: $error\n$stack');
      if (mounted) setState(() => status = gameText(context, gameText(context, 'تعذر حفظ التقدم محلياً.', 'Could not save progress on this device.'), 'Could not save progress on this device.'));
    }));
  }

  HintOutcome _generateHint(HintLevel level) {
    final outcome = engine.generateHint(session, level);
    if (outcome.available && outcome.row != null && outcome.column != null) {
      for (final vehicle in session.vehicles.values) {
        if (vehicle.row == outcome.row && vehicle.column == outcome.column) {
          if (selectedVehicle != vehicle.id) {
            setState(() => selectedVehicle = vehicle.id);
          }
          break;
        }
      }
    }
    return outcome;
  }

  void move(int distance) {
    if (restoring || session.isComplete) return;
    final result = engine.applyMove(session, RushHourMove(selectedVehicle, distance));
    setState(() {
      status = result.accepted
          ? (session.isComplete ? gameText(context, 'أحسنت! خرجت السيارة الحمراء.', 'Well done! The red car escaped.') : gameText(context, 'تم تحريك السيارة.', 'Car moved.'))
          : gameText(context, 'المسار مسدود أو الحركة خارج اللوحة.', 'The path is blocked or the move is outside the board.');
    });
    if (result.accepted) persistQuietly();
  }

  void restart() {
    setState(() {
      session = engine.createSession(puzzle);
      sessionId = const Uuid().v4();
      selectedVehicle = 'red';
      status = gameText(context, gameText(context, gameText(context, 'أعيدت المرحلة.', 'Stage reset.'), 'Stage reset.'), 'Stage reset.');
    });
    persistQuietly();
  }

  String? vehicleAt(int row, int col) {
    for (final v in session.vehicles.values) {
      final endRow = v.row + (v.axis == VehicleAxis.vertical ? v.length : 1);
      final endCol = v.column + (v.axis == VehicleAxis.horizontal ? v.length : 1);
      if (row >= v.row && row < endRow && col >= v.column && col < endCol) return v.id;
    }
    return null;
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
    final vehicle = session.vehicles[selectedVehicle]!;
    final horizontal = vehicle.axis == VehicleAxis.horizontal;
    return Scaffold(
      appBar: AppBar(
        title: Text('Rush Hour · ${widget.stageNumber}/500'),
        actions: [
          GameHintAction(onGenerate: _generateHint, enabled: !restoring),
          IconButton(onPressed: restoring ? null : restart, icon: const Icon(Icons.restart_alt))],
      ),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 520),
          child: Padding(
            padding: const EdgeInsets.all(20),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Text(gameText(context, 'الحركات: ', 'Moves: ') + session.moves.toString()),
                const SizedBox(height: 16),
                AspectRatio(
                  aspectRatio: 1,
                  child: GridView.builder(
                    physics: const NeverScrollableScrollPhysics(),
                    gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(crossAxisCount: puzzle.size, mainAxisSpacing: 3, crossAxisSpacing: 3),
                    itemCount: puzzle.size * puzzle.size,
                    itemBuilder: (context, index) {
                      final row = index ~/ puzzle.size;
                      final col = index % puzzle.size;
                      final vehicleId = vehicleAt(row, col);
                      final isSelected = vehicleId != null && vehicleId == selectedVehicle;
                      final color = vehicleId == null
                          ? Theme.of(context).colorScheme.surfaceContainerHighest
                          : vehicleId == 'red'
                              ? const Color(0xFFE85D5D)
                              : const Color(0xFF4D8DE0);
                      return InkWell(
                        onTap: vehicleId == null ? null : () => setState(() => selectedVehicle = vehicleId),
                        child: Container(
                          decoration: BoxDecoration(
                            color: color,
                            borderRadius: BorderRadius.circular(8),
                            border: Border.all(color: isSelected ? Theme.of(context).colorScheme.primary : Theme.of(context).colorScheme.outlineVariant, width: isSelected ? 3 : 1),
                          ),
                          child: Center(child: vehicleId == null ? null : Icon(vehicleId == 'red' ? Icons.directions_car : Icons.airport_shuttle, color: Colors.white)),
                        ),
                      );
                    },
                  ),
                ),
                const SizedBox(height: 14),
                Text(gameText(context, 'المركبة المحددة: ', 'Selected vehicle: ') + (selectedVehicle == 'red' ? gameText(context, 'الحمراء', 'Red') : gameText(context, 'الزرقاء', 'Blue'))),
                const SizedBox(height: 8),
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    IconButton.filledTonal(onPressed: restoring || !horizontal ? null : () => move(-1), icon: Icon(horizontal ? Icons.keyboard_arrow_left : Icons.keyboard_arrow_up)),
                    const SizedBox(width: 10),
                    IconButton.filledTonal(onPressed: restoring ? null : () => move(1), icon: Icon(horizontal ? Icons.keyboard_arrow_right : Icons.keyboard_arrow_down)),
                  ],
                ),
                Text(status.isEmpty ? gameText(context, 'حرّك السيارة الزرقاء إلى أسفل، ثم أخرج السيارة الحمراء إلى اليمين.', 'Move the blue car down, then drive the red car out to the right.') : status, textAlign: TextAlign.center),
                const SizedBox(height: 12),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    OutlinedButton.icon(
                      onPressed: widget.stageNumber <= 1
                          ? null
                          : () => context.go(
                                '/games/rush_hour?stage=${widget.stageNumber - 1}',
                              ),
                      icon: Icon(Icons.chevron_left),
                      label: Text(gameText(context, 'السابق', 'Previous')),
                    ),
                    FilledButton.icon(
                      onPressed: widget.stageNumber >= 500
                          ? null
                          : () => context.go(
                                '/games/rush_hour?stage=${widget.stageNumber + 1}',
                              ),
                      icon: Icon(Icons.chevron_right),
                      label: Text(gameText(context, 'التالي', 'Next')),
                    ),
                  ],
                ),
                if (restoring) const Padding(padding: EdgeInsets.all(10), child: CircularProgressIndicator()),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
