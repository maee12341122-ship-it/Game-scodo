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

    final coordinates = outcome.row != null && outcome.column != null
        ? ' الخلية: الصف ${outcome.row! + 1}، العمود ${outcome.column! + 1}.'
        : '';
    final message = switch (outcome.message) {
      'hint_next_cell' =>
        'الخلية التالية فارغة. الرقم المناسب هو ${outcome.value ?? 'غير محدد'}.',
      'hint_consider_cell' =>
        'راجع الخلية المحددة وافحص الأرقام المتاحة في صفها وعمودها ومربعها.',
      'nonogram_reveal_cell' => outcome.value == 1
          ? 'هذه الخلية يجب أن تكون ممتلئة وفق نمط الصورة.'
          : 'اترك هذه الخلية فارغة؛ لا تنتمي إلى شكل الصورة.',
      'nonogram_consider_cell' =>
        'قارن تلميحات الصف والعمود لتعرف هل الخلية ممتلئة أم فارغة.',
      'consider_kakuro_cross_sum' =>
        'استخدم مجموعي التقاطع، وتأكد من عدم تكرار الرقم داخل كل مجموعة.',
      'consider_latin_row_column_and_inequality' =>
        'راجع الأرقام غير المستخدمة في الصف والعمود، ثم طبّق علامة أصغر من بين الخليتين.',
      'consider_rectangle_area' =>
        'ارسم مستطيلاً يحتوي هذا الرقم، ويكون عدد خلاياه مساوياً للمساحة ${outcome.value ?? 'المطلوبة'}.',
      'consider_ship_length' =>
        'ابدأ بالسفينة التي يبلغ طولها ${outcome.value ?? 'غير معروف'} خلايا، واترك خلية فاصلة حول السفن الأخرى.',
      'consider_visible_buildings_from_edges' =>
        'قارن ارتفاعات المباني من حافة اللوحة، وابدأ بالصف أو العمود ذي التلميح الأكثر تقييداً.',
      'consider_mirror_orientation' =>
        'افحص المرآة على مسار الشعاع. جرّب اتجاه الانعكاس الذي يوجّه الضوء نحو الهدف.',
      'consider_shape_and_open_area' =>
        'اختر قطعة تناسب حدود المساحة المفتوحة، ثم دوّرها قبل تثبيتها.',
      'consider_unmatched_card' => outcome.row == null
          ? 'اختر بطاقة لم تجد زوجها بعد.'
          : 'راجع البطاقة رقم ${outcome.row! + 1} وحاول تذكّر موضع الزوج المطابق.',
      'sokoban_no_solution_found' =>
        'لم يتمكن محلّل المسار من إيجاد حل من الوضع الحالي.',
      'rush_hour_no_solution_found' =>
        'لم يتمكن محلّل الحركة من إيجاد مسار إلى المخرج من الوضع الحالي.',
      _ => 'استخدم قيود اللغز لتحديد الخطوة المنطقية التالية.',
    };
    return message + coordinates;
  }

  String _describeUnavailable(String reason) => switch (reason) {
        'sokoban_hint_requires_search_solver' =>
          'تلميح المسار لهذه المرحلة يحتاج إلى محلّل بحث لم يكتمل بعد.',
        'sokoban_no_solution_found' =>
          'لم يتمكن محلّل المسار من إيجاد حل من الوضع الحالي.',
        'rush_hour_no_solution_found' =>
          'لم يتمكن محلّل الحركة من إيجاد مسار إلى المخرج من الوضع الحالي.',
        'no_hint_available' => 'لا يوجد تلميح مناسب للحالة الحالية.',
        'kakuro_no_candidate' =>
          'لا توجد قيمة تحقق مجموعات التقاطع؛ راجع المدخلات السابقة.',
        'futoshiki_no_candidate' =>
          'لا توجد قيمة تحقق الصف والعمود وعلامات المتباينة في الوضع الحالي.',
        'skyscrapers_no_candidate' =>
          'لا يوجد ارتفاع يحقق قيود الصف والعمود وتلميحات الحواف في الوضع الحالي.',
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
