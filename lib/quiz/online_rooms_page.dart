import 'dart:async';
import 'dart:math' as math;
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
                      'الغرف والدعوات والتزامن ومحرك الجولات جاهزة تقنيًا. لا يمكن بدء مباراة حتى يُنشر عدد كافٍ من الأسئلة المعتمدة؛ بعدها يوزّع الخادم الأسئلة عشوائيًا دون تكرار داخل المباراة.',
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
  Timer? _fallbackTimer;
  Timer? _roundDeadlineTimer;
  Timer? _countdownTimer;
  int _secondsRemaining = 60;
  int _expiryRetrySeconds = 10;
  RealtimeChannel? _roomChannel;
  bool _loading = true;
  bool _refreshing = false;
  bool _starting = false;
  bool _submitting = false;
  bool _leaving = false;
  Map<String, dynamic>? _room;
  List<Map<String, dynamic>> _members = [];
  Map<String, dynamic>? _currentQuestion;
  Map<String, dynamic>? _myAnswer;
  List<Map<String, dynamic>> _teamScores = [];
  int _answeredCount = 0;
  int _totalPlayers = 0;
  int _totalRounds = 0;
  int _roundCount = 10;
  String? _error;
  String? _actionMessage;
  bool _actionError = false;
  DateTime? _questionStartedAt;
  Map<String, dynamic>? _lastFeedback;
  int? _lastFeedbackRound;

  @override
  void initState() {
    super.initState();
    _subscribeToRoom();
    unawaited(_refresh());
    _fallbackTimer = Timer.periodic(
      const Duration(seconds: 20),
      (_) => unawaited(_refresh()),
    );
  }

  void _subscribeToRoom() {
    final client = Supabase.instance.client;
    _roomChannel = client
        .channel('maydan-match-' + widget.roomId)
        .onPostgresChanges(
          event: PostgresChangeEvent.all,
          schema: 'public',
          table: 'quiz_rooms',
          filter: PostgresChangeFilter(
            type: PostgresChangeFilterType.eq,
            column: 'room_id',
            value: widget.roomId,
          ),
          callback: (_) => unawaited(_refresh()),
        )
        .onPostgresChanges(
          event: PostgresChangeEvent.all,
          schema: 'public',
          table: 'quiz_room_members',
          filter: PostgresChangeFilter(
            type: PostgresChangeFilterType.eq,
            column: 'room_id',
            value: widget.roomId,
          ),
          callback: (_) => unawaited(_refresh()),
        )
        .subscribe();
  }

  @override
  void dispose() {
    _fallbackTimer?.cancel();
    _roundDeadlineTimer?.cancel();
    _countdownTimer?.cancel();
    final channel = _roomChannel;
    if (channel != null) {
      unawaited(Supabase.instance.client.removeChannel(channel));
    }
    super.dispose();
  }

  Map<String, dynamic>? _asMap(Object? value) {
    if (value is Map<String, dynamic>) return value;
    if (value is Map) {
      return value.map((key, item) => MapEntry(key.toString(), item));
    }
    return null;
  }

  List<Map<String, dynamic>> _asMapList(Object? value) {
    if (value is! List) return <Map<String, dynamic>>[];
    return value.map(_asMap).whereType<Map<String, dynamic>>().toList();
  }

  Future<void> _refresh() async {
    if (!widget.cloudReady || _refreshing || !mounted) return;
    var scheduleExpiry = false;
    _refreshing = true;
    try {
      final state = await Supabase.instance.client.rpc<Map<String, dynamic>>(
        'get_quiz_room_state',
        params: {'p_room_id': widget.roomId},
      );
      if (!mounted) return;
      final nextRoom = _asMap(state['room']);
      final nextQuestion = _asMap(state['current_question']);
      final oldQuestionId = _currentQuestion?['question_id'];
      final newQuestionId = nextQuestion?['question_id'];
      if (oldQuestionId != newQuestionId) {
        _roundDeadlineTimer?.cancel();
        _countdownTimer?.cancel();
        _questionStartedAt = nextQuestion == null
            ? null
            : DateTime.tryParse(nextQuestion['activated_at']?.toString() ?? '') ??
                DateTime.now();
        _secondsRemaining = _questionStartedAt == null
            ? 0
            : math.max(
                0,
                60 - DateTime.now().difference(_questionStartedAt!).inSeconds,
              );
        if (_questionStartedAt != null) {
          final roundStartedAt = _questionStartedAt!;
          _countdownTimer = Timer.periodic(const Duration(seconds: 1), (timer) {
            if (!mounted) {
              timer.cancel();
              return;
            }
            final remaining = math.max(
              0,
              60 - DateTime.now().difference(roundStartedAt).inSeconds,
            );
            setState(() => _secondsRemaining = remaining);
            if (remaining == 0) timer.cancel();
          });
        }
        _lastFeedback = null;
        _lastFeedbackRound = null;
        scheduleExpiry = nextQuestion != null;
      }
      setState(() {
        _room = nextRoom;
        _members = _asMapList(state['members']);
        _currentQuestion = nextQuestion;
        _myAnswer = _asMap(state['my_answer']);
        _teamScores = _asMapList(state['team_scores']);
        _answeredCount = (state['answered_count'] as num?)?.toInt() ?? 0;
        _totalPlayers = (state['total_players'] as num?)?.toInt() ?? 0;
        _totalRounds = (state['total_rounds'] as num?)?.toInt() ?? 0;
        _error = null;
        _loading = false;
      });
    } on PostgrestException catch (error) {
      if (!mounted) return;
      setState(() {
        _error = _friendlyRoomError(error.message);
        _loading = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _error = 'تعذر تحديث حالة الغرفة. تحقق من الاتصال وحاول مجددًا.';
        _loading = false;
      });
    } finally {
      _refreshing = false;
      if (scheduleExpiry) unawaited(_scheduleRoundExpiry());
    }
  }

  Future<void> _scheduleRoundExpiry() async {
    if (!widget.cloudReady || !mounted || _currentQuestion == null) return;
    _roundDeadlineTimer?.cancel();
    try {
      final result = await Supabase.instance.client.rpc<Map<String, dynamic>>(
        'expire_quiz_room_round',
        params: {'p_room_id': widget.roomId},
      );
      if (!mounted) return;
      _expiryRetrySeconds = 10;
      if (result['expired'] == true) {
        await _refresh();
        return;
      }
      final seconds = (result['seconds_remaining'] as num?)
              ?.toInt()
              .clamp(1, 60)
              .toInt() ??
          60;
      _roundDeadlineTimer = Timer(
        Duration(seconds: seconds),
        () => unawaited(_scheduleRoundExpiry()),
      );
    } catch (_) {
      final retryAfter = _expiryRetrySeconds;
      _expiryRetrySeconds = math.min(60, _expiryRetrySeconds * 2);
      _roundDeadlineTimer = Timer(
        Duration(seconds: retryAfter),
        () => unawaited(_scheduleRoundExpiry()),
      );
    }
  }

  String _friendlyRoomError(String message) {
    final value = message.toLowerCase();
    if (value.contains('not_room_member')) return 'هذا الحساب ليس عضوًا في الغرفة.';
    if (value.contains('room_unavailable')) return 'الغرفة غير موجودة أو لم تعد متاحة.';
    if (value.contains('permission') || value.contains('42501')) {
      return 'ليست لديك صلاحية الوصول إلى هذه الغرفة.';
    }
    return 'تعذر تحميل الغرفة. تحقق من اتصالك وصلاحيات حسابك.';
  }

  String _newIdempotencyKey() {
    final random = math.Random.secure();
    final bytes = List<int>.generate(16, (_) => random.nextInt(256));
    bytes[6] = (bytes[6] & 0x0f) | 0x40;
    bytes[8] = (bytes[8] & 0x3f) | 0x80;
    final hex = bytes.map((v) => v.toRadixString(16).padLeft(2, '0')).join();
    return hex.substring(0, 8) + '-' + hex.substring(8, 12) + '-' +
        hex.substring(12, 16) + '-' + hex.substring(16, 20) + '-' +
        hex.substring(20);
  }

  String _teamName(int teamNumber) {
    final key = teamNumber == 2 ? 'team_two_name' : 'team_one_name';
    final fallback = teamNumber == 2 ? 'الفريق الثاني' : 'الفريق الأول';
    return _room?[key] as String? ?? fallback;
  }

  Future<void> _renameTeams() async {
    final firstController = TextEditingController(text: _teamName(1));
    final secondController = TextEditingController(text: _teamName(2));
    final names = await showDialog<List<String>>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('أسماء الفريقين'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: firstController,
              maxLength: 24,
              textCapitalization: TextCapitalization.words,
              decoration: const InputDecoration(
                labelText: 'اسم الفريق الأول',
                prefixIcon: Icon(Icons.groups_rounded),
              ),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: secondController,
              maxLength: 24,
              textCapitalization: TextCapitalization.words,
              decoration: const InputDecoration(
                labelText: 'اسم الفريق الثاني',
                prefixIcon: Icon(Icons.groups_rounded),
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text('إلغاء'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(
              dialogContext,
              [firstController.text.trim(), secondController.text.trim()],
            ),
            child: const Text('حفظ الأسماء'),
          ),
        ],
      ),
    );
    firstController.dispose();
    secondController.dispose();
    if (names == null || !mounted) return;
    try {
      await Supabase.instance.client.rpc<Map<String, dynamic>>(
        'update_quiz_room_team_names',
        params: {
          'p_room_id': widget.roomId,
          'p_team_one_name': names[0],
          'p_team_two_name': names[1],
        },
      );
      await _refresh();
      if (mounted) _showActionMessage('تم تحديث اسمي الفريقين.', false);
    } on PostgrestException catch (error) {
      final value = error.message.toLowerCase();
      final message = value.contains('team_names_must_differ')
          ? 'اختر اسمين مختلفين للفريقين.'
          : value.contains('invalid_team_name')
              ? 'يجب أن يكون اسم كل فريق بين حرفين و24 حرفًا.'
              : value.contains('room_not_waiting')
                  ? 'لا يمكن تغيير أسماء الفرق بعد بدء المباراة.'
                  : value.contains('room_host_required')
                      ? 'تغيير أسماء الفرق متاح لمنشئ الغرفة فقط.'
                      : 'تعذر حفظ أسماء الفريقين. حاول مرة أخرى.';
      if (mounted) _showActionMessage(message, true);
    } catch (_) {
      if (mounted) _showActionMessage('تعذر حفظ أسماء الفريقين. تحقق من الاتصال.', true);
    }
  }

  Future<void> _startMatch() async {
    final user = Supabase.instance.client.auth.currentUser;
    if (user == null || _room?['host_user_id'] != user.id || _starting) return;
    setState(() {
      _starting = true;
      _actionMessage = null;
    });
    try {
      await Supabase.instance.client.rpc<Map<String, dynamic>>(
        'start_quiz_room',
        params: {'p_room_id': widget.roomId, 'p_round_count': _roundCount},
      );
      await _refresh();
      if (mounted) _showActionMessage('بدأت المسابقة. بالتوفيق للجميع!', false);
    } on PostgrestException catch (error) {
      if (mounted) _showActionMessage(_friendlyStartError(error.message), true);
    } catch (_) {
      if (mounted) _showActionMessage('تعذر بدء المسابقة. حاول مرة أخرى.', true);
    } finally {
      if (mounted) setState(() => _starting = false);
    }
  }

  String _friendlyStartError(String message) {
    final value = message.toLowerCase();
    if (value.contains('room_needs_two_players')) {
      return 'تحتاج الغرفة إلى لاعبين على الأقل لبدء المسابقة.';
    }
    if (value.contains('not_enough_published_questions')) {
      return 'لا يوجد عدد كافٍ من الأسئلة المنشورة بمفاتيح إجابة.';
    }
    if (value.contains('room_host_required')) return 'بدء المسابقة متاح لمنشئ الغرفة فقط.';
    if (value.contains('room_not_waiting')) return 'هذه الغرفة بدأت بالفعل.';
    return 'لم يتم بدء المسابقة. تحقق من حالة الغرفة والمحتوى المنشور.';
  }

  Future<void> _submitAnswer(String optionKey) async {
    if (_submitting || _myAnswer != null || _currentQuestion == null) return;
    final roundNumber = (_currentQuestion?['round_number'] as num?)?.toInt() ?? 0;
    final elapsed = _questionStartedAt == null
        ? 0
        : DateTime.now()
            .difference(_questionStartedAt!)
            .inMilliseconds
            .clamp(0, 120000)
            .toInt();
    setState(() {
      _submitting = true;
      _actionMessage = null;
    });
    try {
      final answer = await Supabase.instance.client.rpc<Map<String, dynamic>>(
        'submit_quiz_room_answer',
        params: {
          'p_room_id': widget.roomId,
          'p_option_key': optionKey,
          'p_elapsed_ms': elapsed,
          'p_idempotency_key': _newIdempotencyKey(),
        },
      );
      if (!mounted) return;
      _lastFeedback = answer;
      _lastFeedbackRound = roundNumber;
      await _refresh();
    } on PostgrestException catch (error) {
      if (mounted) _showActionMessage(_friendlyAnswerError(error.message), true);
      if (error.message.toLowerCase().contains('round_expired')) {
        unawaited(_scheduleRoundExpiry());
      }
    } catch (_) {
      if (mounted) {
        _showActionMessage('تعذر إرسال الإجابة. تحقق من الاتصال وحاول مجددًا.', true);
      }
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  String _friendlyAnswerError(String message) {
    final value = message.toLowerCase();
    if (value.contains('answer_already_submitted')) return 'تم تسجيل إجابتك في هذا السؤال بالفعل.';
    if (value.contains('room_not_in_progress')) return 'هذه المسابقة ليست في حالة لعب الآن.';
    if (value.contains('active_round_not_found')) return 'لم يعد هذا السؤال نشطًا. حدّث حالة الغرفة.';
    if (value.contains('round_expired')) return 'انتهى وقت الإجابة. جارٍ الانتقال إلى الجولة التالية.';
    if (value.contains('invalid_option_key')) return 'الخيار المحدد غير صالح.';
    return 'لم تُقبل الإجابة. حدّث الغرفة وحاول مجددًا.';
  }

  void _showActionMessage(String value, bool isError) {
    if (!mounted) return;
    setState(() {
      _actionMessage = value;
      _actionError = isError;
    });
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
      final message = error.message.toLowerCase().contains('room_not_waiting')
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

  int get _currentRoundNumber =>
      (_currentQuestion?['round_number'] as num?)?.toInt() ?? 0;

  Map<String, dynamic>? _currentUserAnswer() {
    if (_myAnswer != null) return _myAnswer;
    if (_lastFeedback != null && _lastFeedbackRound == _currentRoundNumber) {
      return _lastFeedback;
    }
    return null;
  }

  int _teamScore(int teamNumber) {
    for (final row in _teamScores) {
      if ((row['team_number'] as num?)?.toInt() == teamNumber) {
        return (row['score'] as num?)?.toInt() ?? 0;
      }
    }
    return 0;
  }

  String _winnerLabel() {
    final first = _teamScore(1);
    final second = _teamScore(2);
    if (first == second) return 'تعادل رائع!';
    final firstName = _room?['mode'] == 'duel' ? 'اللاعب الأول' : _teamName(1);
    final secondName = _room?['mode'] == 'duel' ? 'اللاعب الثاني' : _teamName(2);
    return first > second ? 'فاز ' + firstName + '!' : 'فاز ' + secondName + '!';
  }

  @override
  Widget build(BuildContext context) {
    final room = _room;
    final code = room?['room_code'] as String? ?? '------';
    final mode = room?['mode'] == 'duel' ? 'مواجهة ثنائية' : 'منافسة فرق';
    final status = room?['status'] as String? ?? 'waiting';
    final userId = Supabase.instance.client.auth.currentUser?.id;
    final isHost = userId != null && room?['host_user_id'] == userId;
    final answer = _currentUserAnswer();
    final waiting = status == 'waiting';
    final inProgress = status == 'in_progress';
    final completed = status == 'completed';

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
                      physics: const AlwaysScrollableScrollPhysics(),
                      padding: const EdgeInsets.fromLTRB(20, 12, 20, 28),
                      children: [
                        _inviteCard(code),
                        const SizedBox(height: 18),
                        Row(
                          children: [
                            Expanded(
                              child: Text(mode, style: Theme.of(context).textTheme.headlineMedium),
                            ),
                            _StatusPill(status: status),
                          ],
                        ),
                        const SizedBox(height: 5),
                        Text(
                          room?['title'] as String? ?? 'تحدّي الأصدقاء',
                          style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                                color: MaydanColors.muted,
                              ),
                        ),
                        if (_error != null) ...[
                          const SizedBox(height: 10),
                          _inlineMessage(_error!, true),
                        ],
                        if (_actionMessage != null) ...[
                          const SizedBox(height: 10),
                          _inlineMessage(_actionMessage!, _actionError),
                        ],
                        const SizedBox(height: 18),
                        _scoreBoard(),
                        const SizedBox(height: 18),
                        Row(
                          children: [
                            Expanded(
                              child: Text(
                                'المشاركون (' + _members.length.toString() + '/' + _totalPlayers.toString() + ')',
                                style: Theme.of(context).textTheme.titleLarge,
                              ),
                            ),
                            Text('تحديث مباشر', style: Theme.of(context).textTheme.bodySmall),
                          ],
                        ),
                        const SizedBox(height: 10),
                        ..._members.map(_memberTile),
                        const SizedBox(height: 18),
                        if (waiting) ...[
                          _waitingCard(),
                          const SizedBox(height: 12),
                          if (isHost && room?['mode'] != 'duel')
                            OutlinedButton.icon(
                              onPressed: _starting ? null : _renameTeams,
                              icon: const Icon(Icons.edit_rounded),
                              label: const Text('تسمية الفريقين'),
                            ),
                          if (isHost && room?['mode'] != 'duel')
                            const SizedBox(height: 10),
                          if (isHost) ...[
                            Align(
                              alignment: AlignmentDirectional.centerStart,
                              child: Text(
                                'عدد أسئلة المباراة',
                                style: Theme.of(context).textTheme.titleSmall,
                              ),
                            ),
                            const SizedBox(height: 8),
                            Wrap(
                              spacing: 8,
                              children: [5, 10, 15, 20].map((count) {
                                return ChoiceChip(
                                  label: Text('$count سؤال'),
                                  selected: _roundCount == count,
                                  onSelected: _starting
                                      ? null
                                      : (_) => setState(() => _roundCount = count),
                                );
                              }).toList(),
                            ),
                            const SizedBox(height: 12),
                            FilledButton.icon(
                              onPressed: _starting || _members.length < 2 ? null : _startMatch,
                              icon: _starting
                                  ? const SizedBox(
                                      width: 18,
                                      height: 18,
                                      child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                                    )
                                  : const Icon(Icons.play_arrow_rounded),
                              label: Text(_starting
                                  ? 'جارٍ تجهيز الأسئلة…'
                                  : 'ابدأ المسابقة · $_roundCount سؤال'),
                            ),
                          ] else
                            const Text(
                              'بانتظار منشئ الغرفة لبدء المسابقة.',
                              textAlign: TextAlign.center,
                              style: TextStyle(color: MaydanColors.muted, fontWeight: FontWeight.w700),
                            ),
                          const SizedBox(height: 12),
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
                        if (inProgress)
                          _currentQuestion == null
                              ? _inlineMessage('المسابقة بدأت، لكن لا يوجد سؤال نشط الآن. حدّث الغرفة.', true)
                              : _matchQuestionCard(answer),
                        if (completed) ...[
                          _completedCard(),
                          const SizedBox(height: 14),
                          FilledButton(
                            onPressed: () => context.go('/online'),
                            child: const Text('العودة إلى ساحة الغرف'),
                          ),
                        ],
                      ],
                    ),
                  ),
      ),
    );
  }

  Widget _inviteCard(String code) {
    return Container(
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
    );
  }

  Widget _scoreBoard() {
    return Row(
      children: [
        Expanded(
          child: _TeamScoreCard(
            title: _room?['mode'] == 'duel' ? 'اللاعب الأول' : _teamName(1),
            score: _teamScore(1),
            color: MaydanColors.blue,
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: _TeamScoreCard(
            title: _room?['mode'] == 'duel' ? 'اللاعب الثاني' : _teamName(2),
            score: _teamScore(2),
            color: MaydanColors.coral,
          ),
        ),
      ],
    );
  }

  Widget _waitingCard() {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: const Color(0xFFFFEAB2),
        borderRadius: BorderRadius.circular(17),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Icon(Icons.hourglass_top_rounded, color: MaydanColors.ink),
          const SizedBox(width: 9),
          Expanded(
            child: Text(
              _members.length >= 2
                  ? 'الغرفة جاهزة. يمكن لمنشئها بدء المسابقة الآن.'
                  : 'شارك رمز الدعوة وانتظر لاعبًا آخر.',
              style: const TextStyle(color: MaydanColors.ink, fontSize: 12, height: 1.5, fontWeight: FontWeight.w700),
            ),
          ),
        ],
      ),
    );
  }

  Widget _matchQuestionCard(Map<String, dynamic>? answer) {
    final question = _currentQuestion!;
    final options = _asMapList(question['options']);
    final round = (question['round_number'] as num?)?.toInt() ?? 0;
    final points = (question['points'] as num?)?.toInt() ?? 0;
    final alreadyAnswered = answer != null;
    return Container(
      padding: const EdgeInsets.all(17),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: MaydanColors.line),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text('السؤال $round من $_totalRounds', style: const TextStyle(color: MaydanColors.ink, fontWeight: FontWeight.w900)),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                decoration: BoxDecoration(
                  color: MaydanColors.yellow.withValues(alpha: 0.4),
                  borderRadius: BorderRadius.circular(30),
                ),
                child: Text('$points نقطة', style: const TextStyle(color: MaydanColors.ink, fontSize: 11, fontWeight: FontWeight.w900)),
              ),
            ],
          ),
          const SizedBox(height: 12),
          ClipRRect(
            borderRadius: BorderRadius.circular(20),
            child: LinearProgressIndicator(
              value: _totalPlayers == 0 ? 0 : _answeredCount / _totalPlayers,
              backgroundColor: MaydanColors.line,
              color: MaydanColors.mint,
              minHeight: 6,
            ),
          ),
          const SizedBox(height: 6),
          Row(
            children: [
              Expanded(
                child: Text(
                  'تمت الإجابة من $_answeredCount من $_totalPlayers لاعبين',
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              ),
              Text(
                '$_secondsRemaining ثانية',
                style: TextStyle(
                  color: _secondsRemaining <= 10
                      ? MaydanColors.coral
                      : MaydanColors.muted,
                  fontSize: 11,
                  fontWeight: FontWeight.w900,
                ),
              ),
            ],
          ),
          const SizedBox(height: 18),
          Text(
            question['question_ar'] as String? ?? '',
            style: Theme.of(context).textTheme.headlineMedium?.copyWith(fontSize: 23, height: 1.35),
          ),
          const SizedBox(height: 16),
          ...options.map((option) {
            final key = option['key']?.toString() ?? '';
            final label = option['label']?.toString() ?? '';
            final correctKey = answer?['correct_option_key']?.toString();
            final isCorrect = answer != null && correctKey == key;
            final isWrongSelected =
                answer != null && answer['selected_option_key'] == key && answer['is_correct'] == false;
            final background = isCorrect
                ? const Color(0xFFE3F5EE)
                : isWrongSelected
                    ? const Color(0xFFFFE9E3)
                    : MaydanColors.paper;
            final border = isCorrect
                ? MaydanColors.success
                : isWrongSelected
                    ? MaydanColors.coral
                    : MaydanColors.line;
            return Padding(
              padding: const EdgeInsets.only(bottom: 9),
              child: Material(
                color: background,
                borderRadius: BorderRadius.circular(15),
                child: InkWell(
                  onTap: alreadyAnswered || _submitting || label.isEmpty ? null : () => _submitAnswer(key),
                  borderRadius: BorderRadius.circular(15),
                  child: Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(15),
                      border: Border.all(color: border),
                    ),
                    child: Row(
                      children: [
                        Expanded(
                          child: Text(label, style: const TextStyle(color: MaydanColors.ink, fontWeight: FontWeight.w700)),
                        ),
                        if (isCorrect)
                          const Icon(Icons.check_circle_rounded, color: MaydanColors.success)
                        else if (isWrongSelected)
                          const Icon(Icons.cancel_rounded, color: MaydanColors.coral)
                        else if (_submitting && !alreadyAnswered)
                          const SizedBox(
                            width: 17,
                            height: 17,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          ),
                      ],
                    ),
                  ),
                ),
              ),
            );
          }),
          if (alreadyAnswered) ...[
            const SizedBox(height: 5),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(13),
              decoration: BoxDecoration(
                color: answer['is_correct'] == true ? const Color(0xFFE3F5EE) : const Color(0xFFFFF2DA),
                borderRadius: BorderRadius.circular(14),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    answer['is_correct'] == true
                        ? 'إجابة صحيحة · +' + (answer['points_earned'] ?? 0).toString() + ' نقطة'
                        : 'إجابة غير صحيحة',
                    style: const TextStyle(color: MaydanColors.ink, fontWeight: FontWeight.w900),
                  ),
                  if ((answer['explanation_ar'] as String? ?? '').isNotEmpty) ...[
                    const SizedBox(height: 5),
                    Text(
                      answer['explanation_ar'] as String,
                      style: const TextStyle(color: MaydanColors.inkSoft, fontSize: 12, height: 1.5),
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(height: 7),
            Text('بانتظار إجابات بقية اللاعبين للانتقال إلى السؤال التالي.', style: Theme.of(context).textTheme.bodySmall),
          ],
        ],
      ),
    );
  }

  Widget _completedCard() {
    final first = _teamScore(1);
    final second = _teamScore(2);
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(color: MaydanColors.ink, borderRadius: BorderRadius.circular(22)),
      child: Column(
        children: [
          const Icon(Icons.emoji_events_rounded, color: MaydanColors.yellow, size: 43),
          const SizedBox(height: 10),
          Text(_winnerLabel(), style: const TextStyle(color: Colors.white, fontSize: 23, fontWeight: FontWeight.w900)),
          const SizedBox(height: 9),
          Text(
            (_room?['mode'] == 'duel' ? 'اللاعب الأول' : _teamName(1)) + ': $first نقطة\n' +
                (_room?['mode'] == 'duel' ? 'اللاعب الثاني' : _teamName(2)) + ': $second نقطة',
            textAlign: TextAlign.center,
            style: const TextStyle(color: Color(0xFFD5DCE7), height: 1.7, fontWeight: FontWeight.w700),
          ),
        ],
      ),
    );
  }

  Widget _inlineMessage(String message, bool error) {
    return Container(
      padding: const EdgeInsets.all(13),
      decoration: BoxDecoration(
        color: error ? const Color(0xFFFFE9E3) : const Color(0xFFE3F5EE),
        borderRadius: BorderRadius.circular(14),
      ),
      child: Text(
        message,
        style: TextStyle(
          color: error ? MaydanColors.danger : MaydanColors.success,
          fontSize: 12,
          fontWeight: FontWeight.w700,
        ),
      ),
    );
  }

  Widget _memberTile(Map<String, dynamic> member) {
    final host = member['is_host'] == true;
    final teamNumber = member['team_number'] == 2 ? 2 : 1;
    final team = _room?['mode'] == 'duel'
        ? (teamNumber == 2 ? 'اللاعب الثاني' : 'اللاعب الأول')
        : _teamName(teamNumber);
    final score = (member['score'] as num?)?.toInt() ?? 0;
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
          Text(
            score.toString(),
            style: const TextStyle(color: MaydanColors.ink, fontWeight: FontWeight.w900, fontSize: 16),
          ),
        ],
      ),
    );
  }
}

class _TeamScoreCard extends StatelessWidget {
  const _TeamScoreCard({
    required this.title,
    required this.score,
    required this.color,
  });
  final String title;
  final int score;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(13),
      decoration: BoxDecoration(
        color: color,
        borderRadius: BorderRadius.circular(17),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title, style: const TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.w700)),
          const SizedBox(height: 4),
          Text(score.toString(), style: const TextStyle(color: Colors.white, fontSize: 25, fontWeight: FontWeight.w900)),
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
