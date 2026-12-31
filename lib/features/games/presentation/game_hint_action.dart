import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../domain/engine_contract.dart';
import 'game_text.dart';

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
      _showMessage(gameText(context, 'التلميحات ستتوفر بعد تفعيل خدمة الإعلانات.', 'Hints will be available after an ad service is enabled.'));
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
        title: Text(gameText(context, 'اختر نوع التلميح', 'Choose a hint type')),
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
            child: Text(gameText(context, 'إلغاء', 'Cancel')),
          ),
        ],
      ),
    );
  }

  String _levelLabel(HintLevel level) => switch (level) {
        HintLevel.direction => gameText(context, 'توجيه', 'Direction'),
        HintLevel.strategy => gameText(context, 'استراتيجية', 'Strategy'),
        HintLevel.elimination => gameText(context, 'استبعاد احتمالات', 'Eliminate possibilities'),
        HintLevel.nextStep => gameText(context, 'الخطوة التالية', 'Next step'),
        HintLevel.reveal => gameText(context, 'كشف جزء من الحل', 'Reveal part of the solution'),
      };

  String _describeOutcome(HintOutcome outcome) {
    if (outcome.detail != null && outcome.detail!.trim().isNotEmpty) {
      return outcome.detail!;
    }

    final coordinates = outcome.row != null && outcome.column != null
        ? gameText(context, ' الخلية: الصف ${outcome.row! + 1}، العمود ${outcome.column! + 1}.', ' Cell: row ${outcome.row! + 1}, column ${outcome.column! + 1}.')
        : '';
    final message = switch (outcome.message) {
      'hint_next_cell' =>
        gameText(context, 'الخلية التالية فارغة. الرقم المناسب هو ${outcome.value ?? 'غير محدد'}.', 'The next cell is empty. The suitable number is ${outcome.value ?? 'unknown'}.'),
      'hint_consider_cell' =>
        gameText(context, 'راجع الخلية المحددة وافحص الأرقام المتاحة في صفها وعمودها ومربعها.', 'Review the selected cell and check the available numbers in its row, column, and box.'),
      'nonogram_reveal_cell' => outcome.value == 1
          ? gameText(context, 'هذه الخلية يجب أن تكون ممتلئة وفق نمط الصورة.', 'This cell must be filled according to the picture pattern.')
          : gameText(context, 'اترك هذه الخلية فارغة؛ لا تنتمي إلى شكل الصورة.', 'Leave this cell empty; it is not part of the picture.'),
      'nonogram_consider_cell' =>
        gameText(context, 'قارن تلميحات الصف والعمود لتعرف هل الخلية ممتلئة أم فارغة.', 'Compare the row and column clues to determine whether this cell should be filled or empty.'),
      'consider_kakuro_cross_sum' =>
        gameText(context, 'استخدم مجموعي التقاطع، وتأكد من عدم تكرار الرقم داخل كل مجموعة.', 'Use both crossing sums and make sure the number is not repeated within either group.'),
      'consider_latin_row_column_and_inequality' =>
        gameText(context, 'راجع الأرقام غير المستخدمة في الصف والعمود، ثم طبّق علامة أصغر من بين الخليتين.', 'Check the unused numbers in the row and column, then apply the less-than sign between the two cells.'),
      'consider_rectangle_area' =>
        gameText(context, 'ارسم مستطيلاً يحتوي هذا الرقم، ويكون عدد خلاياه مساوياً للمساحة ${outcome.value ?? 'المطلوبة'}.', 'Draw a rectangle containing this number with a cell count equal to the required area ${outcome.value ?? 'required'}.'),
      'consider_ship_length' =>
        gameText(context, 'ابدأ بالسفينة التي يبلغ طولها ${outcome.value ?? 'غير معروف'} خلايا، واترك خلية فاصلة حول السفن الأخرى.', 'Start with the ${outcome.value ?? 'unknown-length'}-cell ship, leaving a one-cell gap around other ships.'),
      'consider_visible_buildings_from_edges' =>
        gameText(context, 'قارن ارتفاعات المباني من حافة اللوحة، وابدأ بالصف أو العمود ذي التلميح الأكثر تقييداً.', 'Compare building heights from the board edge, starting with the row or column that has the most restrictive clue.'),
      'consider_mirror_orientation' =>
        gameText(context, 'افحص المرآة على مسار الشعاع. جرّب اتجاه الانعكاس الذي يوجّه الضوء نحو الهدف.', 'Check the mirror along the beam path. Try the reflection direction that sends the light toward the target.'),
      'consider_shape_and_open_area' =>
        gameText(context, 'اختر قطعة تناسب حدود المساحة المفتوحة، ثم دوّرها قبل تثبيتها.', 'Choose a piece that fits the open area, then rotate it before placing it.'),
      'consider_unmatched_card' => outcome.row == null
          ? gameText(context, 'اختر بطاقة لم تجد زوجها بعد.', 'Choose a card whose pair has not been found yet.')
          : gameText(context, 'راجع البطاقة رقم ${outcome.row! + 1} وحاول تذكّر موضع الزوج المطابق.', 'Review card ${outcome.row! + 1} and try to remember where its match is.'),
      'sokoban_no_solution_found' =>
        gameText(context, 'لم يتمكن محلّل المسار من إيجاد حل من الوضع الحالي.', 'The path solver could not find a solution from the current position.'),
      'rush_hour_no_solution_found' =>
        gameText(context, 'لم يتمكن محلّل الحركة من إيجاد مسار إلى المخرج من الوضع الحالي.', 'The move solver could not find a path to the exit from the current position.'),
      _ => gameText(context, 'استخدم قيود اللغز لتحديد الخطوة المنطقية التالية.', 'Use the puzzle constraints to determine the next logical step.'),
    };
    return message + coordinates;
  }

  String _describeUnavailable(String reason) => switch (reason) {
        'sokoban_hint_requires_search_solver' =>
          gameText(context, 'تلميح المسار لهذه المرحلة يحتاج إلى محلّل بحث لم يكتمل بعد.', 'The path hint for this stage needs a search solver that is not yet complete.'),
        'sokoban_no_solution_found' =>
          gameText(context, 'لم يتمكن محلّل المسار من إيجاد حل من الوضع الحالي.', 'The path solver could not find a solution from the current position.'),
        'rush_hour_no_solution_found' =>
          gameText(context, 'لم يتمكن محلّل الحركة من إيجاد مسار إلى المخرج من الوضع الحالي.', 'The move solver could not find a path to the exit from the current position.'),
        'no_hint_available' => gameText(context, 'لا يوجد تلميح مناسب للحالة الحالية.', 'No suitable hint is available for the current state.'),
        'kakuro_no_candidate' =>
          gameText(context, 'لا توجد قيمة تحقق مجموعات التقاطع؛ راجع المدخلات السابقة.', 'No value satisfies the intersecting sums. Review your previous entries.'),
        'futoshiki_no_candidate' =>
          gameText(context, 'لا توجد قيمة تحقق الصف والعمود وعلامات المتباينة في الوضع الحالي.', 'No value satisfies the row, column, and inequality signs in the current state.'),
        'skyscrapers_no_candidate' =>
          gameText(context, 'لا يوجد ارتفاع يحقق قيود الصف والعمود وتلميحات الحواف في الوضع الحالي.', 'No height satisfies the row, column, and edge clues in the current state.'),
        _ => gameText(context, 'لا يتوفر تلميح مناسب الآن.', 'No suitable hint is available right now.'),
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
      tooltip: gameText(context, 'تلميح', 'Hint'),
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
            title: Text(gameText(context, 'محاكاة إعلان مكافأة', 'Rewarded ad simulation')),
            content: const Text(
              gameText(context, 'هذا اختبار داخلي فقط. لن يتم عرض إعلان حقيقي أو منح رصيد إنتاجي.', 'This is an internal test only. No real ad will be shown and no production credits will be granted.'),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(dialogContext).pop(false),
                child: Text(gameText(context, 'إلغاء', 'Cancel')),
              ),
              FilledButton(
                onPressed: () => Navigator.of(dialogContext).pop(true),
                child: Text(gameText(context, 'محاكاة اكتمال الإعلان', 'Simulate ad completion')),
              ),
            ],
          ),
        ) ??
        false;
  }
}
