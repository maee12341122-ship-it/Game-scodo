import 'dart:async';
import 'dart:convert';
import 'package:material_ui/material_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:uuid/uuid.dart';
import '../../../core/bootstrap/app_bootstrap.dart';
import '../data/local_session_repository.dart';
import '../domain/tangram_engine.dart';

class TangramPage extends StatefulWidget {
  const TangramPage({super.key});
  @override
  State<TangramPage> createState() => _TangramPageState();
}

class _TangramPageState extends State<TangramPage> with WidgetsBindingObserver {
  static const stageId = 'tangram.square.four_triangles.demo';
  static const pieceIds = ['triangle_a', 'triangle_b', 'triangle_c', 'triangle_d'];
  late final TangramEngine engine;
  late final TangramPuzzle puzzle;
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
  String status = 'ركّب المثلثات الأربعة لتكوين مربع كامل.';

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    engine = TangramEngine();
    final triangle = [
      const TangramPoint(0, 0),
      const TangramPoint(2, 0),
      const TangramPoint(1, 1),
    ];
    puzzle = TangramPuzzle(
      target: const [
        TangramPoint(0, 0), TangramPoint(2, 0),
        TangramPoint(2, 2), TangramPoint(0, 2),
      ],
      pieces: [
        TangramPieceDefinition(id: pieceIds[0], vertices: triangle),
        TangramPieceDefinition(id: pieceIds[1], vertices: triangle),
        TangramPieceDefinition(id: pieceIds[2], vertices: triangle),
        TangramPieceDefinition(id: pieceIds[3], vertices: triangle),
      ],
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
      setState(() { restoring = false; status = engine.validate(session).isComplete ? 'تم استعادة الحل الكامل.' : 'تم استعادة التقدم المحلي.'; });
    } catch (error, stack) {
      debugPrint('Tangram restore failed: $error\n$stack');
      if (mounted) setState(() { restoring = false; status = 'بدأت مرحلة جديدة.'; });
    }
  }

  Future<void> persist() async {
    final s = engine.saveSession(session);
    await sessions.save(
      sessionId: sessionId, gameId: engine.gameId, stageId: stageId,
      state: engine.validate(session).isComplete ? 'completed' : 'in_progress',
      userId: userId, moveCount: s.moves,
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
      if (mounted) setState(() => status = 'تعذر حفظ التقدم محلياً.');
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
          ? (validation.isComplete ? 'رائع! اكتمل المربع.' : 'تم وضع القطعة.')
          : 'هذا الموضع خارج المربع أو يتداخل مع قطعة أخرى.';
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
    const colors = [Color(0xFF6478E9), Color(0xFF35A7A0), Color(0xFFE7A83E), Color(0xFFDA6F85)];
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

  void adjust(int dx, int dy) => setState(() { x += dx; y += dy; });
  String pieceLabel(String id) => String.fromCharCode(65 + pieceIds.indexOf(id));

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: const Text('Tangram · تدريب المثلثات'),
      actions: [IconButton(onPressed: restoring ? null : restart, icon: const Icon(Icons.restart_alt))],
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
                painter: _TangramPainter(polygons()),
                child: const SizedBox.expand(),
              ),
            ),
            const SizedBox(height: 14),
            Wrap(
              alignment: WrapAlignment.center,
              spacing: 6,
              children: pieceIds.map((id) => ChoiceChip(
                label: Text('قطعة ' + pieceLabel(id)),
                selected: selectedPiece == id,
                onSelected: (_) => selectPiece(id),
              )).toList(),
            ),
            const SizedBox(height: 12),
            Text('موضع القطعة ' + pieceLabel(selectedPiece) + '  ·  X=' + x.toString() + '  Y=' + y.toString(), textAlign: TextAlign.center),
            Row(mainAxisAlignment: MainAxisAlignment.center, children: [
              IconButton(onPressed: () => adjust(-1, 0), icon: const Icon(Icons.arrow_left)),
              IconButton(onPressed: () => adjust(1, 0), icon: const Icon(Icons.arrow_right)),
              IconButton(onPressed: () => adjust(0, -1), icon: const Icon(Icons.arrow_upward)),
              IconButton(onPressed: () => adjust(0, 1), icon: const Icon(Icons.arrow_downward)),
            ]),
            Row(mainAxisAlignment: MainAxisAlignment.center, children: [
              OutlinedButton.icon(onPressed: () => setState(() => turns = (turns + 1) % 4), icon: const Icon(Icons.rotate_right), label: const Text('تدوير')),
              const SizedBox(width: 8),
              OutlinedButton.icon(onPressed: () => setState(() => flipped = !flipped), icon: const Icon(Icons.flip), label: const Text('قلب')),
            ]),
            const SizedBox(height: 10),
            FilledButton(onPressed: restoring ? null : placePiece, child: const Text('وضع القطعة')),
            const SizedBox(height: 12),
            Text(status, textAlign: TextAlign.center),
            if (restoring) const Padding(padding: EdgeInsets.all(10), child: Center(child: CircularProgressIndicator())),
          ],
        ),
      ),
    ),
  );
}


class _TangramPainter extends CustomPainter {
  _TangramPainter(this.polygons);
  final List<({Color color, List<Offset> points})> polygons;

  @override
  void paint(Canvas canvas, Size size) {
    final scale = size.width / 2;
    canvas.save();
    canvas.scale(scale, scale);
    final target = Paint()..color = const Color(0xFFEAEFFB);
    canvas.drawRect(const Rect.fromLTWH(0, 0, 2, 2), target);
    final border = Paint()
      ..color = const Color(0xFF47516B)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 0.025;
    canvas.drawRect(const Rect.fromLTWH(0, 0, 2, 2), border);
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
