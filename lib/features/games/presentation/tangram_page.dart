import 'dart:async';
import 'dart:convert';
import 'package:material_ui/material_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:uuid/uuid.dart';
import 'package:go_router/go_router.dart';
import '../../../core/bootstrap/app_bootstrap.dart';
import '../data/local_session_repository.dart';
import '../domain/tangram_engine.dart';
import 'game_hint_action.dart';
import 'game_text.dart';
import '../content/tangram_stage_generator.dart';

class TangramPage extends StatefulWidget {
  const TangramPage({super.key, this.stageNumber = 1});
  final int stageNumber;
  @override
  State<TangramPage> createState() => _TangramPageState();
}

class _TangramPageState extends State<TangramPage> with WidgetsBindingObserver {
  late final String stageId;
  static const pieceIds = TangramStageGenerator.pieceIds;
  late final TangramEngine engine;
  late TangramPuzzle puzzle;
  late final LocalSessionRepository sessions;
  late final String? userId;
  late TangramSession session;
  late String sessionId;
  String selectedPiece = pieceIds.first;
  int x = 0;
  int y = 0;
  int turns = 0;
  bool flipped = false;
  bool restoring = true;
  String status = '';

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    engine = TangramEngine();
    final generatedStage = TangramStageGenerator()
        .generatePack(count: widget.stageNumber)
        .last;
    puzzle = generatedStage.puzzle;
    stageId = generatedStage.stageId;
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
        final placements = <String, TangramPlacement>{};
        for (final entry in (data['placements'] as Map<String, dynamic>).entries) {
          final v = (entry.value as List).cast<int>();
          placements[entry.key] = TangramPlacement(x: v[0], y: v[1], turns: v[2], flipped: v[3] == 1);
        }
        session = engine.restoreSession(TangramSnapshot(
          puzzle: puzzle, placements: placements, moves: data['moves'] as int,
        ));
        sessionId = saved.sessionId;
      }
      setState(() { restoring = false; status = engine.validate(session).isComplete ? gameText(context, 'تم استعادة الحل الكامل.', 'The completed solution was restored.') : 'تم استعادة التقدم المحلي.'; });
    } catch (error, stack) {
      debugPrint('Tangram restore failed: $error\n$stack');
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
        'placements': <String, List<Object>>{
          for (final entry in s.placements.entries)
            entry.key: <Object>[
              entry.value.x,
              entry.value.y,
              entry.value.turns,
              entry.value.flipped,
            ],
        },
      },
      snapshot: {
        'moves': s.moves,
        'placements': {
          for (final e in s.placements.entries)
            e.key: [e.value.x, e.value.y, e.value.turns, e.value.flipped ? 1 : 0],
        },
      },
    );
  }

  void persistQuietly() {
    unawaited(persist().catchError((Object error, StackTrace stack) {
      debugPrint('Tangram save failed: $error\n$stack');
      if (mounted) setState(() => status = gameText(context, gameText(context, 'تعذر حفظ التقدم محلياً.', 'Could not save progress on this device.'), 'Could not save progress on this device.'));
    }));
  }

  void placePiece() {
    if (restoring) return;
    final result = engine.applyMove(session, TangramMove(
      pieceId: selectedPiece, x: x, y: y, turns: turns, flipped: flipped,
    ));
    final validation = engine.validate(session);
    setState(() {
      status = result.accepted
          ? (validation.isComplete ? gameText(context, 'رائع! اكتمل المربع.', 'Great! The square is complete.') : gameText(context, 'تم وضع القطعة.', 'Piece placed.'))
          : gameText(context, 'هذا الموضع خارج المربع أو يتداخل مع قطعة أخرى.', 'This position is outside the square or overlaps another piece.');
    });
    if (result.accepted) persistQuietly();
  }

  void selectPiece(String id) {
    final existing = session.placements[id];
    setState(() {
      selectedPiece = id;
      x = existing?.x ?? 0;
      y = existing?.y ?? 0;
      turns = existing?.turns ?? 0;
      flipped = existing?.flipped ?? false;
    });
  }

  List<({Color color, List<Offset> points})> polygons() {
    const colors = [Color(0xFF6478E9), Color(0xFF35A7A0), Color(0xFFE7A83E), Color(0xFFDA6F85), Color(0xFF54A6D8), Color(0xFF9A6BC6), Color(0xFFD48B43)];
    final items = <({Color color, List<Offset> points})>[];
    var i = 0;
    for (final entry in session.placements.entries) {
      final definition = puzzle.pieces.firstWhere((p) => p.id == entry.key);
      final placement = entry.value;
      final points = definition.vertices.map((v) {
        var px = v.x.toDouble();
        var py = v.y.toDouble();
        if (placement.flipped) px = -px;
        for (var r = 0; r < placement.turns; r++) {
          final old = px;
          px = -py;
          py = old;
        }
        return Offset(px + placement.x, py + placement.y);
      }).toList();
      items.add((color: colors[i % colors.length], points: points));
      i++;
    }
    return items;
  }

  void restart() {
    setState(() {
      session = engine.createSession(puzzle);
      sessionId = const Uuid().v4();
      selectedPiece = pieceIds.first;
      x = 0; y = 0; turns = 0; flipped = false;
      status = gameText(context, gameText(context, gameText(context, 'أعيدت المرحلة.', 'Stage reset.'), 'Stage reset.'), 'Stage reset.');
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

  void adjust(int dx, int dy) => setState(() { x += dx; y += dy; });
  String pieceLabel(String id) => switch (id) {
    'large_a' => gameText(context, 'مثلث كبير ١', 'Large triangle 1'),
    'large_b' => gameText(context, 'مثلث كبير ٢', 'Large triangle 2'),
    'medium' => gameText(context, 'مثلث متوسط', 'Medium triangle'),
    'small_a' => gameText(context, 'مثلث صغير ١', 'Small triangle 1'),
    'small_b' => gameText(context, 'مثلث صغير ٢', 'Small triangle 2'),
    'square' => gameText(context, 'مربع', 'Square'),
    'parallelogram' => gameText(context, 'متوازي أضلاع', 'Parallelogram'),
    _ => id,
  };

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: Text(gameText(context, 'Tangram · ${widget.stageNumber}/500 · 7 قطع', 'Tangram · ${widget.stageNumber}/500 · 7 pieces')),
      actions: [
          GameHintAction(onGenerate: (level) => engine.generateHint(session, level), enabled: !restoring),IconButton(onPressed: restoring ? null : restart, icon: const Icon(Icons.restart_alt))],
    ),
    body: Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 520),
        child: ListView(
          padding: const EdgeInsets.all(18),
          shrinkWrap: true,
          children: [
            AspectRatio(
              aspectRatio: 1,
              child: CustomPaint(
                painter: _TangramPainter(polygons(), puzzle.target),
                child: const SizedBox.expand(),
              ),
            ),
            const SizedBox(height: 14),
            Wrap(
              alignment: WrapAlignment.center,
              spacing: 6,
              children: pieceIds.map((id) => ChoiceChip(
                label: Text(gameText(context, 'قطعة ', 'Piece ') + pieceLabel(id)),
                selected: selectedPiece == id,
                onSelected: (_) => selectPiece(id),
              )).toList(),
            ),
            const SizedBox(height: 12),
            Card(
              child: Padding(
                padding: const EdgeInsets.all(10),
                child: Row(
                  children: [
                    SizedBox(
                      width: 72,
                      height: 72,
                      child: CustomPaint(
                        painter: _TangramPiecePreview(
                          puzzle.pieces.firstWhere(
                            (piece) => piece.id == selectedPiece,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            pieceLabel(selectedPiece),
                            style: Theme.of(context).textTheme.titleMedium,
                          ),
                          Text(
                            gameText(context, 'الموضوع: ', 'Placed: ') + session.placements.length.toString() +
                                gameText(context, ' من 7', ' of 7'),
                            style: Theme.of(context).textTheme.bodySmall,
                          ),
                          Text(
                            gameText(context, 'الموضع X=', 'Position X=') + x.toString() + ' · Y=' + y.toString(),
                            style: Theme.of(context).textTheme.bodySmall,
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
            Row(mainAxisAlignment: MainAxisAlignment.center, children: [
              IconButton(onPressed: () => adjust(-1, 0), icon: const Icon(Icons.arrow_left)),
              IconButton(onPressed: () => adjust(1, 0), icon: const Icon(Icons.arrow_right)),
              IconButton(onPressed: () => adjust(0, -1), icon: const Icon(Icons.arrow_upward)),
              IconButton(onPressed: () => adjust(0, 1), icon: const Icon(Icons.arrow_downward)),
            ]),
            Row(mainAxisAlignment: MainAxisAlignment.center, children: [
              OutlinedButton.icon(onPressed: () => setState(() => turns = (turns + 1) % 4), icon: const Icon(Icons.rotate_right), label: Text(gameText(context, 'تدوير', 'Rotate'))),
              const SizedBox(width: 8),
              OutlinedButton.icon(onPressed: () => setState(() => flipped = !flipped), icon: const Icon(Icons.flip), label: Text(gameText(context, 'قلب', 'Flip'))),
            ]),
            const SizedBox(height: 10),
            FilledButton(onPressed: restoring ? null : placePiece, child: Text(gameText(context, 'وضع القطعة', 'Place piece'))),
            const SizedBox(height: 12),
            Text(status.isEmpty ? gameText(context, 'استخدم القطع السبع لتغطية الشكل دون فراغات أو تداخل.', 'Use all seven pieces to cover the shape without gaps or overlaps.') : status, textAlign: TextAlign.center),
            const SizedBox(height: 12),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                OutlinedButton.icon(
                  onPressed: widget.stageNumber <= 1
                      ? null
                      : () => context.go(
                            '/games/tangram?stage=${widget.stageNumber - 1}',
                          ),
                  icon: const Icon(Icons.chevron_left),
                  label: Text(gameText(context, 'السابق', 'Previous')),
                ),
                FilledButton.icon(
                  onPressed: widget.stageNumber >= 500
                      ? null
                      : () => context.go(
                            '/games/tangram?stage=${widget.stageNumber + 1}',
                          ),
                  icon: const Icon(Icons.chevron_right),
                  label: Text(gameText(context, 'التالي', 'Next')),
                ),
              ],
            ),
            if (restoring) const Padding(padding: EdgeInsets.all(10), child: Center(child: CircularProgressIndicator())),
          ],
        ),
      ),
    ),
  );
}


class _TangramPainter extends CustomPainter {
  _TangramPainter(this.polygons, this.target);
  final List<({Color color, List<Offset> points})> polygons;
  final List<TangramPoint> target;

  @override
  void paint(Canvas canvas, Size size) {
    const boardSize = TangramStageGenerator.boardSize;
    final scale = size.width / boardSize;
    canvas.save();
    canvas.scale(scale, scale);
    final targetPath = Path()
      ..moveTo(target.first.x.toDouble(), target.first.y.toDouble());
    for (final point in target.skip(1)) {
      targetPath.lineTo(point.x.toDouble(), point.y.toDouble());
    }
    targetPath.close();
    canvas.drawPath(
      targetPath,
      Paint()..color = const Color(0xFFEAEFFB),
    );
    final border = Paint()
      ..color = const Color(0xFF47516B)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 0.04;
    canvas.drawPath(targetPath, border);
    for (final poly in polygons) {
      if (poly.points.length < 3) continue;
      final path = Path()..moveTo(poly.points.first.dx, poly.points.first.dy);
      for (final point in poly.points.skip(1)) {
        path.lineTo(point.dx, point.dy);
      }
      path.close();
      canvas.drawPath(path, Paint()..color = poly.color);
      canvas.drawPath(path, border);
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _TangramPainter oldDelegate) => true;
}


class _TangramPiecePreview extends CustomPainter {
  const _TangramPiecePreview(this.piece);

  final TangramPieceDefinition piece;

  @override
  void paint(Canvas canvas, Size size) {
    final minX = piece.vertices.map((point) => point.x).reduce((a, b) => a < b ? a : b);
    final maxX = piece.vertices.map((point) => point.x).reduce((a, b) => a > b ? a : b);
    final minY = piece.vertices.map((point) => point.y).reduce((a, b) => a < b ? a : b);
    final maxY = piece.vertices.map((point) => point.y).reduce((a, b) => a > b ? a : b);
    final width = (maxX - minX).toDouble();
    final height = (maxY - minY).toDouble();
    if (width <= 0 || height <= 0) return;

    final scale = (size.width * 0.78 / width)
        .clamp(1.0, size.height * 0.78 / height)
        .toDouble();
    final dx = (size.width - width * scale) / 2;
    final dy = (size.height - height * scale) / 2;
    final path = Path();
    for (var index = 0; index < piece.vertices.length; index++) {
      final point = piece.vertices[index];
      final position = Offset(
        dx + (point.x - minX) * scale,
        dy + (point.y - minY) * scale,
      );
      if (index == 0) {
        path.moveTo(position.dx, position.dy);
      } else {
        path.lineTo(position.dx, position.dy);
      }
    }
    path.close();
    canvas.drawPath(path, Paint()..color = const Color(0xFF6478E9));
    canvas.drawPath(
      path,
      Paint()
        ..color = const Color(0xFF39435D)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.5,
    );
  }

  @override
  bool shouldRepaint(covariant _TangramPiecePreview oldDelegate) =>
      oldDelegate.piece.id != piece.id ||
      oldDelegate.piece.vertices != piece.vertices;
}
