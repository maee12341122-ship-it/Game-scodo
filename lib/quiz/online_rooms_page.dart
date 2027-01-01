import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../core/maydan_theme.dart';

class OnlineRoomsPage extends StatefulWidget {
  const OnlineRoomsPage({required this.cloudReady, super.key});
  final bool cloudReady;
  @override
  State<OnlineRoomsPage> createState() => _OnlineRoomsPageState();
}

class _OnlineRoomsPageState extends State<OnlineRoomsPage> {
  final _code = TextEditingController();
  bool _busy = false;
  String? _message;
  bool _isError = false;

  bool get _signedIn =>
      widget.cloudReady && Supabase.instance.client.auth.currentUser != null;

  @override
  void dispose() {
    _code.dispose();
    super.dispose();
  }

  bool _ready() {
    if (!widget.cloudReady) {
      setState(() {
        _message = 'خدمة الحسابات غير مهيأة بعد. تابع اللعب الفردي محليًا.';
        _isError = true;
      });
      return false;
    }
    if (Supabase.instance.client.auth.currentUser == null) {
      setState(() {
        _message = 'تحتاج إلى تسجيل الدخول لإنشاء غرفة أو الانضمام إليها.';
        _isError = true;
      });
      return false;
    }
    return true;
  }

  Future<void> _create(String mode) async {
    if (!_ready() || _busy) return;
    setState(() { _busy = true; _message = null; });
    try {
      final result = await Supabase.instance.client.rpc<Map<String, dynamic>>(
        'create_quiz_room',
        params: {
          'p_mode': mode,
          'p_title': mode == 'duel' ? 'تحدّي ثنائي' : 'تحدّي الأصدقاء',
        },
      );
      final roomId = result['room_id'] as String?;
      if (roomId == null) throw const FormatException('room_id_missing');
      if (mounted) unawaited(context.push('/online/room/' + roomId));
    } on PostgrestException catch (error) {
      _show(_friendly(error.message), true);
    } catch (_) {
      _show('تعذر إنشاء الغرفة. حاول مرة أخرى.', true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _join() async {
    if (!_ready() || _busy) return;
    final value = _code.text.trim().toUpperCase();
    if (!RegExp(r'^[A-Z0-9]{6}$').hasMatch(value)) {
      _show('اكتب رمز الغرفة المكوّن من 6 أحرف أو أرقام.', true);
      return;
    }
    setState(() { _busy = true; _message = null; });
    try {
      final result = await Supabase.instance.client.rpc<Map<String, dynamic>>(
        'join_quiz_room',
        params: {'p_room_code': value},
      );
      final roomId = result['room_id'] as String?;
      if (roomId == null) throw const FormatException('room_id_missing');
      if (mounted) context.push('/online/room/' + roomId);
    } on PostgrestException catch (error) {
      _show(_friendly(error.message), true);
    } catch (_) {
      _show('تعذر الانضمام. تحقق من الرمز والاتصال.', true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  String _friendly(String message) {
    final text = message.toLowerCase();
    if (text.contains('room_unavailable')) return 'الغرفة غير متاحة أو انتهت.';
    if (text.contains('room_full')) return 'اكتمل عدد المشاركين في هذه الغرفة.';
    if (text.contains('authentication_required')) return 'انتهت جلستك. سجّل الدخول مجددًا.';
    return 'لم تكتمل العملية. تحقق من الرمز والاتصال.';
  }

  void _show(String message, bool error) {
    if (!mounted) return;
    setState(() { _message = message; _isError = error; });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('المنافسة عن بُعد'),
        leading: IconButton(
          onPressed: () => context.pop(),
          icon: const Icon(Icons.arrow_forward_rounded),
        ),
      ),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 28),
          children: [
            Container(
              padding: const EdgeInsets.all(20),
              decoration: BoxDecoration(
                color: MaydanColors.ink,
                borderRadius: BorderRadius.circular(25),
              ),
              child: const Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(Icons.public_rounded, color: MaydanColors.yellow, size: 36),
                  SizedBox(height: 17),
                  Text(
                    'خلّ التحدّي\nيجمعكم من أي مكان',
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 27,
                      height: 1.2,
                      fontWeight: FontWeight.w900,
                    ),
                  ),
                  SizedBox(height: 8),
                  Text(
                    'أنشئ غرفة وشارك رمزها مع أصحابك، أو انضم إلى غرفة موجودة.',
                    style: TextStyle(color: Color(0xFFD5DCE7), height: 1.5, fontSize: 13),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 23),
            Text('أنشئ غرفة جديدة', style: Theme.of(context).textTheme.headlineMedium),
            const SizedBox(height: 11),
            _RoomModeCard(
              icon: Icons.sports_martial_arts_rounded,
              color: MaydanColors.coral,
              title: 'مواجهة ثنائية',
              subtitle: 'أنت وصديقك — لاعبان فقط',
              onTap: _busy ? null : () => _create('duel'),
            ),
            const SizedBox(height: 10),
            _RoomModeCard(
              icon: Icons.groups_rounded,
              color: MaydanColors.blue,
              title: 'منافسة الفرق',
              subtitle: 'حتى 12 لاعبًا موزعين على فريقين',
              onTap: _busy ? null : () => _create('teams'),
            ),
            const SizedBox(height: 26),
            Text('عندك رمز دعوة؟', style: Theme.of(context).textTheme.headlineMedium),
            const SizedBox(height: 9),
            Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _code,
                    maxLength: 6,
                    textCapitalization: TextCapitalization.characters,
                    textDirection: TextDirection.ltr,
                    textAlign: TextAlign.center,
                    style: const TextStyle(fontWeight: FontWeight.w900, letterSpacing: 5, fontSize: 19),
                    decoration: const InputDecoration(counterText: '', hintText: 'ABC123'),
                    onChanged: (value) {
                      final normalized = value.toUpperCase().replaceAll(RegExp(r'[^A-Z0-9]'), '');
                      if (normalized != value) {
                        _code.value = TextEditingValue(
                          text: normalized,
                          selection: TextSelection.collapsed(offset: normalized.length),
                        );
                      }
                    },
                    onSubmitted: (_) => _join(),
                  ),
                ),
                const SizedBox(width: 9),
                SizedBox(
                  height: 54,
                  child: FilledButton(
                    onPressed: _busy ? null : _join,
                    child: const Text('انضم'),
                  ),
                ),
              ],
            ),
            if (_message != null) ...[
              const SizedBox(height: 14),
              Container(
                padding: const EdgeInsets.all(13),
                decoration: BoxDecoration(
                  color: _isError ? const Color(0xFFFFE9E3) : const Color(0xFFE3F5EE),
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Text(
                  _message!,
                  style: TextStyle(
                    color: _isError ? MaydanColors.danger : MaydanColors.success,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ],
            if (_busy) ...[
              const SizedBox(height: 16),
              const Center(child: CircularProgressIndicator()),
            ],
            if (!_signedIn) ...[
              const SizedBox(height: 8),
              OutlinedButton.icon(
                onPressed: () => unawaited(context.push('/account')),
                icon: const Icon(Icons.login_rounded),
                label: const Text('تسجيل الدخول أو إنشاء حساب'),
              ),
            ],
            const SizedBox(height: 18),
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: const Color(0xFFFFEAB2),
                borderRadius: BorderRadius.circular(16),
              ),
              child: const Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(Icons.info_outline_rounded, color: MaydanColors.ink),
                  SizedBox(width: 9),
                  Expanded(
                    child: Text(
                      'إنشاء الغرف والانضمام إليها وقائمة المشاركين هي المرحلة الحالية. بدء جولات الأسئلة المتزامنة سيُفعّل بعد اكتمال محرك المباراة المتصلة.',
                      style: TextStyle(color: MaydanColors.ink, fontSize: 11, height: 1.45, fontWeight: FontWeight.w600),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class OnlineRoomPage extends StatefulWidget {
  const OnlineRoomPage({required this.roomId, required this.cloudReady, super.key});
  final String roomId;
  final bool cloudReady;
  @override
  State<OnlineRoomPage> createState() => _OnlineRoomPageState();
}

class _OnlineRoomPageState extends State<OnlineRoomPage> {
  Timer? _timer;
  bool _loading = true;
  bool _leaving = false;
  bool _refreshing = false;
  Map<String, dynamic>? _room;
  List<Map<String, dynamic>> _members = [];
  String? _error;

  @override
  void initState() {
    super.initState();
    unawaited(_refresh());
    _timer = Timer.periodic(const Duration(seconds: 5), (_) => unawaited(_refresh()));
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  Future<void> _refresh() async {
    if (!widget.cloudReady || _refreshing) return;
    _refreshing = true;
    try {
      final client = Supabase.instance.client;
      final room = await client
          .from('quiz_rooms')
          .select('room_id,room_code,title,mode,status,max_players,host_user_id')
          .eq('room_id', widget.roomId)
          .maybeSingle();
      if (room == null) {
        if (!mounted) return;
        setState(() {
          _room = null;
          _members = [];
          _error = 'الغرفة غير موجودة أو لم تعد متاحة لحسابك.';
          _loading = false;
        });
        _timer?.cancel();
        return;
      }
      final members = await client
          .from('quiz_room_members')
          .select('user_id,display_name,team_number,is_host,joined_at')
          .eq('room_id', widget.roomId)
          .order('joined_at');
      if (!mounted) return;
      setState(() {
        _room = Map<String, dynamic>.from(room);
        _members = List<Map<String, dynamic>>.from(members);
        _error = null;
        _loading = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _error = 'انقطع الاتصال بالغرفة. سنحاول التحديث مجددًا.';
        _loading = false;
      });
    } finally {
      _refreshing = false;
    }
  }

  Future<void> _copyCode() async {
    final code = _room?['room_code'] as String?;
    if (code == null) return;
    await Clipboard.setData(ClipboardData(text: code));
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('تم نسخ رمز الدعوة.')),
    );
  }

  Future<void> _leave() async {
    if (_leaving) return;
    setState(() => _leaving = true);
    try {
      await Supabase.instance.client.rpc<Map<String, dynamic>>(
        'leave_quiz_room',
        params: {'p_room_id': widget.roomId},
      );
      if (mounted) context.go('/online');
    } on PostgrestException catch (error) {
      if (!mounted) return;
      final text = error.message.toLowerCase();
      final message = text.contains('room_not_waiting')
          ? 'لا يمكن مغادرة الغرفة بعد بدء المباراة.'
          : 'لم تنجح مغادرة الغرفة.';
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('تعذر مغادرة الغرفة. حاول مجددًا.')),
        );
      }
    } finally {
      if (mounted) setState(() => _leaving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final room = _room;
    final code = room?['room_code'] as String? ?? '------';
    final mode = room?['mode'] == 'duel' ? 'مواجهة ثنائية' : 'منافسة فرق';
    final status = room?['status'] as String? ?? 'waiting';
    return Scaffold(
      appBar: AppBar(
        title: const Text('غرفة التحدّي'),
        leading: IconButton(
          onPressed: () => context.go('/online'),
          icon: const Icon(Icons.arrow_forward_rounded),
        ),
        actions: [
          IconButton(onPressed: _refresh, icon: const Icon(Icons.refresh_rounded)),
        ],
      ),
      body: SafeArea(
        child: _loading
            ? const Center(child: CircularProgressIndicator())
            : _error != null && room == null
                ? _RoomError(message: _error!, onBack: () => context.go('/online'))
                : RefreshIndicator(
                    onRefresh: _refresh,
                    child: ListView(
                      padding: const EdgeInsets.fromLTRB(20, 12, 20, 28),
                      children: [
                        Container(
                          padding: const EdgeInsets.all(21),
                          decoration: BoxDecoration(
                            color: MaydanColors.ink,
                            borderRadius: BorderRadius.circular(24),
                          ),
                          child: Column(
                            children: [
                              const Text('رمز الدعوة', style: TextStyle(color: Color(0xFFD5DCE7), fontWeight: FontWeight.w700)),
                              const SizedBox(height: 8),
                              Text(
                                code,
                                style: const TextStyle(
                                  color: MaydanColors.yellow,
                                  fontSize: 37,
                                  fontWeight: FontWeight.w900,
                                  letterSpacing: 8,
                                ),
                              ),
                              const SizedBox(height: 14),
                              OutlinedButton.icon(
                                onPressed: _copyCode,
                                style: OutlinedButton.styleFrom(
                                  foregroundColor: Colors.white,
                                  side: BorderSide(color: Colors.white.withValues(alpha: 0.35)),
                                ),
                                icon: const Icon(Icons.copy_rounded, size: 17),
                                label: const Text('نسخ الرمز ومشاركته'),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 20),
                        Row(
                          children: [
                            Expanded(child: Text(mode, style: Theme.of(context).textTheme.headlineMedium)),
                            _StatusPill(status: status),
                          ],
                        ),
                        const SizedBox(height: 6),
                        Text(
                          room?['title'] as String? ?? 'تحدّي الأصدقاء',
                          style: Theme.of(context).textTheme.bodyMedium?.copyWith(color: MaydanColors.muted),
                        ),
                        const SizedBox(height: 21),
                        Row(
                          children: [
                            Expanded(
                              child: Text(
                                'المشاركون (' + _members.length.toString() + '/' + (room?['max_players'] ?? 0).toString() + ')',
                                style: Theme.of(context).textTheme.titleLarge,
                              ),
                            ),
                            Text('تحديث كل 5 ثوانٍ', style: Theme.of(context).textTheme.bodySmall),
                          ],
                        ),
                        const SizedBox(height: 11),
                        ..._members.map(_memberTile),
                        const SizedBox(height: 19),
                        Container(
                          padding: const EdgeInsets.all(15),
                          decoration: BoxDecoration(
                            color: const Color(0xFFE8F3F1),
                            borderRadius: BorderRadius.circular(17),
                          ),
                          child: const Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Icon(Icons.hourglass_top_rounded, color: MaydanColors.success),
                              SizedBox(width: 9),
                              Expanded(
                                child: Text(
                                  'الغرفة جاهزة لاستقبال اللاعبين. سيظهر بدء الجولة هنا بعد اكتمال مزامنة الأسئلة والإجابات بين الأجهزة.',
                                  style: TextStyle(color: MaydanColors.ink, fontSize: 12, height: 1.5, fontWeight: FontWeight.w600),
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 15),
                        OutlinedButton.icon(
                          onPressed: _leaving ? null : _leave,
                          icon: const Icon(Icons.logout_rounded),
                          label: Text(_leaving ? 'جارٍ المغادرة…' : 'مغادرة الغرفة'),
                          style: OutlinedButton.styleFrom(
                            foregroundColor: MaydanColors.danger,
                            side: const BorderSide(color: Color(0xFFE8BDB7)),
                          ),
                        ),
                      ],
                    ),
                  ),
      ),
    );
  }

  Widget _memberTile(Map<String, dynamic> member) {
    final host = member['is_host'] == true;
    final team = member['team_number'] == 2 ? 'الفريق الثاني' : 'الفريق الأول';
    return Container(
      margin: const EdgeInsets.only(bottom: 9),
      padding: const EdgeInsets.all(13),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: MaydanColors.line),
      ),
      child: Row(
        children: [
          Container(
            width: 41,
            height: 41,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: host ? MaydanColors.yellow : MaydanColors.blue.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(14),
            ),
            child: Icon(host ? Icons.workspace_premium_rounded : Icons.person_rounded, color: MaydanColors.ink),
          ),
          const SizedBox(width: 11),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(member['display_name'] as String? ?? 'لاعب ميدان', style: const TextStyle(fontWeight: FontWeight.w800)),
                const SizedBox(height: 3),
                Text(
                  (host ? 'منشئ الغرفة · ' : '') + team,
                  style: const TextStyle(color: MaydanColors.muted, fontSize: 11),
                ),
              ],
            ),
          ),
          const Icon(Icons.circle, color: MaydanColors.success, size: 9),
          const SizedBox(width: 5),
          const Text('عضو', style: TextStyle(color: MaydanColors.success, fontSize: 11, fontWeight: FontWeight.w700)),
        ],
      ),
    );
  }
}

class _RoomModeCard extends StatelessWidget {
  const _RoomModeCard({
    required this.icon,
    required this.color,
    required this.title,
    required this.subtitle,
    required this.onTap,
  });
  final IconData icon;
  final Color color;
  final String title;
  final String subtitle;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.white,
      borderRadius: BorderRadius.circular(18),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(18),
        child: Container(
          padding: const EdgeInsets.all(15),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: MaydanColors.line),
          ),
          child: Row(
            children: [
              Container(
                width: 45,
                height: 45,
                decoration: BoxDecoration(color: color.withValues(alpha: 0.13), borderRadius: BorderRadius.circular(14)),
                child: Icon(icon, color: color, size: 24),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(title, style: const TextStyle(fontWeight: FontWeight.w900)),
                    const SizedBox(height: 3),
                    Text(subtitle, style: const TextStyle(color: MaydanColors.muted, fontSize: 11)),
                  ],
                ),
              ),
              const Icon(Icons.arrow_back_ios_new_rounded, size: 16, color: MaydanColors.muted),
            ],
          ),
        ),
      ),
    );
  }
}

class _StatusPill extends StatelessWidget {
  const _StatusPill({required this.status});
  final String status;
  @override
  Widget build(BuildContext context) {
    final active = status == 'in_progress';
    final label = active ? 'مباراة جارية' : status == 'completed' ? 'انتهت' : 'بانتظار اللاعبين';
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: active ? const Color(0xFFE3F5EE) : const Color(0xFFFFEAB2),
        borderRadius: BorderRadius.circular(30),
      ),
      child: Text(
        label,
        style: TextStyle(color: active ? MaydanColors.success : MaydanColors.ink, fontSize: 10, fontWeight: FontWeight.w800),
      ),
    );
  }
}

class _RoomError extends StatelessWidget {
  const _RoomError({required this.message, required this.onBack});
  final String message;
  final VoidCallback onBack;
  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.meeting_room_outlined, color: MaydanColors.muted, size: 38),
            const SizedBox(height: 12),
            Text(message, textAlign: TextAlign.center),
            const SizedBox(height: 12),
            FilledButton(onPressed: onBack, child: const Text('العودة إلى الغرف')),
          ],
        ),
      ),
    );
  }
}
