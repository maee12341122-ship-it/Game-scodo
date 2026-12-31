import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../domain/engine_contract.dart';

/// A common hint entry point for all games.
///
/// In release builds hints remain unavailable until a trusted rewarded-ad
/// provider and server-side credit verification are configured. The mock
/// gateway below is deliberately compiled into debug/test flows only.
class GameHintAction extends StatefulWidget {
  const GameHintAction({
    required this.onGenerate,
    this.enabled = true,
    super.key,
  });

  final HintOutcome Function(HintLevel level) onGenerate;
  final bool enabled;

  @override
  State<GameHintAction> createState() => _GameHintActionState();
}

class _GameHintActionState extends State<GameHintAction> {
  int _debugHintCredits = 0;

  Future<void> _requestHint() async {
    if (!widget.enabled) return;

    if (!kDebugMode) {
      _showMessage('التلميحات ستتوفر بعد تفعيل خدمة الإعلانات.');
      return;
    }

    final level = await _chooseHintLevel();
    if (level == null || !mounted) return;

    if (_debugHintCredits < 1) {
      final completed = await DebugRewardedAdGateway().show(context);
      if (!completed || !mounted) return;
      setState(() => _debugHintCredits += 1);
    }

    // Debug-only credit is granted only after the mock reward is completed,
    // then consumed immediately. It is never persisted or sent to Supabase.
    if (_debugHintCredits < 1) return;
    setState(() => _debugHintCredits -= 1);

    final outcome = widget.onGenerate(level);
    _showMessage(
      outcome.available
          ? _describeOutcome(outcome)
          : _describeUnavailable(outcome.message),
    );
  }

  Future<HintLevel?> _chooseHintLevel() {
    return showDialog<HintLevel>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('اختر نوع التلميح'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: HintLevel.values
              .map(
                (level) => ListTile(
                  leading: const Icon(Icons.lightbulb_outline),
                  title: Text(_levelLabel(level)),
                  onTap: () => Navigator.of(dialogContext).pop(level),
                ),
              )
              .toList(),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: const Text('إلغاء'),
          ),
        ],
      ),
    );
  }

  String _levelLabel(HintLevel level) => switch (level) {
        HintLevel.direction => 'توجيه',
        HintLevel.strategy => 'استراتيجية',
        HintLevel.elimination => 'استبعاد احتمالات',
        HintLevel.nextStep => 'الخطوة التالية',
        HintLevel.reveal => 'كشف جزء من الحل',
      };

  String _describeOutcome(HintOutcome outcome) {
    if (outcome.detail != null && outcome.detail!.trim().isNotEmpty) {
      return outcome.detail!;
    }
    final base = switch (outcome.message) {
      'hint_next_cell' => 'ركّز على الخلية التالية التي تسمح بها قيود اللغز.',
      'hint_consider_cell' => 'راجع الخلية المحددة وافحص الاحتمالات المتاحة لها.',
      'consider_unmatched_card' => 'راجع بطاقة لم تجد زوجها بعد.',
      'consider_ship_length' => outcome.value == null
          ? 'ابدأ بالتفكير في السفن التي لم توضع بعد.'
          : 'فكّر في موضع مناسب لسفينة طولها ${outcome.value}.',
      'consider_mirror_orientation' => 'افحص المرآة المحددة واتجاه انعكاس الضوء.',
      'consider_shape_and_open_area' => 'قارن شكل القطعة بالمساحة المفتوحة التي يمكن أن تناسبها.',
      _ => 'استخدم قيود اللغز لتحديد الخطوة المنطقية التالية.',
    };

    final coordinates = outcome.row != null && outcome.column != null
        ? ' الصف ${outcome.row! + 1}، العمود ${outcome.column! + 1}.'
        : '';
    final value = outcome.value != null &&
            outcome.message != 'consider_ship_length'
        ? ' القيمة المقترحة: ${outcome.value}.'
        : '';
    return '$base$coordinates$value';
  }

  String _describeUnavailable(String reason) => switch (reason) {
        'sokoban_hint_requires_search_solver' =>
          'تلميح المسار لهذه المرحلة يحتاج إلى محلّل بحث لم يكتمل بعد.',
        'path_hint_not_available' =>
          'لا يتوفر تلميح للمسار في هذه المرحلة حالياً.',
        'no_hint_available' => 'لا يوجد تلميح مناسب للحالة الحالية.',
        _ => 'لا يتوفر تلميح مناسب الآن.',
      };

  void _showMessage(String message) {
    if (!mounted) return;
    ScaffoldMessenger.maybeOf(context)
      ?..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  @override
  Widget build(BuildContext context) {
    return IconButton(
      tooltip: 'تلميح',
      onPressed: widget.enabled ? _requestHint : null,
      icon: const Icon(Icons.lightbulb_outline),
    );
  }
}

/// Mock rewarded-ad gateway. This class refuses to run outside debug mode.
class DebugRewardedAdGateway {
  Future<bool> show(BuildContext context) async {
    if (!kDebugMode) return false;
    return await showDialog<bool>(
          context: context,
          builder: (dialogContext) => AlertDialog(
            title: const Text('محاكاة إعلان مكافأة'),
            content: const Text(
              'هذا اختبار داخلي فقط. لن يتم عرض إعلان حقيقي أو منح رصيد إنتاجي.',
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(dialogContext).pop(false),
                child: const Text('إلغاء'),
              ),
              FilledButton(
                onPressed: () => Navigator.of(dialogContext).pop(true),
                child: const Text('محاكاة اكتمال الإعلان'),
              ),
            ],
          ),
        ) ??
        false;
  }
}
