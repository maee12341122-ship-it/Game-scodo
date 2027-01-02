import 'package:material_ui/material_ui.dart';
import 'package:go_router/go_router.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../core/maydan_cloud.dart';
import '../core/maydan_theme.dart';
import 'question_bank.dart';
import 'quiz_models.dart';

class QuizSetupPage extends StatefulWidget {
  const QuizSetupPage({required this.categoryId, super.key});
  final String categoryId;

  @override
  State<QuizSetupPage> createState() => _QuizSetupPageState();
}

class _QuizSetupPageState extends State<QuizSetupPage> {
  int _questionCount = 5;
  int _difficultyMode = 0;
  bool _offlineMode = true;

  bool get _hasSignedInCloud =>
      maydanCloudReady && Supabase.instance.client.auth.currentUser != null;

  bool get _serverMode => _hasSignedInCloud && !_offlineMode;

  @override
  Widget build(BuildContext context) {
    final category = QuizQuestionBank.categoryById(widget.categoryId);
    final difficultyMode = _serverMode ? 0 : _difficultyMode;
    final available = QuizQuestionBank.forTraining(
      category.id,
      difficultyMode: difficultyMode,
    ).length;
    final countOptions = <int>[5, 10, 15, 20]
        .where((value) => value <= available)
        .toList(growable: false);
    final visibleCountOptions = countOptions.isEmpty && available > 0
        ? <int>[available]
        : countOptions;
    final selectedCount = visibleCountOptions.contains(_questionCount)
        ? _questionCount
        : (visibleCountOptions.isEmpty ? 0 : visibleCountOptions.last);

    return Scaffold(
      appBar: AppBar(
        title: const Text('جهّز جولتك'),
        leading: IconButton(
          onPressed: () => context.pop(),
          icon: const Icon(Icons.arrow_forward_rounded),
        ),
      ),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
          children: [
            Container(
              padding: const EdgeInsets.all(21),
              decoration: BoxDecoration(
                color: MaydanColors.ink,
                borderRadius: BorderRadius.circular(26),
              ),
              child: Row(
                children: [
                  Container(
                    width: 62,
                    height: 62,
                    decoration: BoxDecoration(
                      color: category.color,
                      borderRadius: BorderRadius.circular(20),
                    ),
                    child: Icon(category.icon, color: Colors.white, size: 31),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          category.title,
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 23,
                            fontWeight: FontWeight.w900,
                          ),
                        ),
                        const SizedBox(height: 5),
                        const Text(
                          'اختر إيقاع الجولة، ثم أثبت معرفتك.',
                          style: TextStyle(
                            color: Color(0xFFD4DBE7),
                            fontSize: 12,
                            height: 1.45,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 23),
            if (_hasSignedInCloud) ...[
              Text(
                'طريقة اللعب الفردي',
                style: Theme.of(context).textTheme.titleLarge,
              ),
              const SizedBox(height: 10),
              Wrap(
                spacing: 9,
                runSpacing: 9,
                children: [
                  ChoiceChip(
                    avatar: const Icon(Icons.wifi_off_rounded, size: 18),
                    label: const Text('بدون إنترنت'),
                    selected: _offlineMode,
                    onSelected: (_) => setState(() => _offlineMode = true),
                  ),
                  ChoiceChip(
                    avatar: const Icon(Icons.cloud_outlined, size: 18),
                    label: const Text('متصل بالإنترنت'),
                    selected: !_offlineMode,
                    onSelected: (_) => setState(() => _offlineMode = false),
                  ),
                ],
              ),
              const SizedBox(height: 7),
              Text(
                _offlineMode
                    ? 'اللعب المحلي لا يرسل إجاباتك إلى الخادم، ويحفظ الجولة على هذا الجهاز.'
                    : 'الجولة المتصلة تُصحّح على الخادم وتتطلب اتصالًا وبنك أسئلة منشورًا.',
                style: Theme.of(context).textTheme.bodySmall,
              ),
              const SizedBox(height: 22),
            ],
            if (!_serverMode) ...[
              Text(
                'مستوى التحدي',
                style: Theme.of(context).textTheme.titleLarge,
              ),
              const SizedBox(height: 5),
              Text(
                'يتدرج بنك التدريب من الأسئلة التمهيدية إلى الأسئلة الأصعب.',
                style: Theme.of(context).textTheme.bodySmall,
              ),
              const SizedBox(height: 12),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  _DifficultyChip(
                    label: 'متنوع',
                    subtitle: 'كل المستويات',
                    selected: _difficultyMode == 0,
                    onTap: () => _setDifficulty(0),
                  ),
                  _DifficultyChip(
                    label: 'مبتدئ',
                    subtitle: 'تمهيدي وسهل',
                    selected: _difficultyMode == 1,
                    onTap: () => _setDifficulty(1),
                  ),
                  _DifficultyChip(
                    label: 'متقدم',
                    subtitle: 'متوسط وصعب',
                    selected: _difficultyMode == 2,
                    onTap: () => _setDifficulty(2),
                  ),
                  _DifficultyChip(
                    label: 'خبير',
                    subtitle: 'الأصعب',
                    selected: _difficultyMode == 3,
                    onTap: () => _setDifficulty(3),
                  ),
                ],
              ),
              const SizedBox(height: 24),
            ] else ...[
              Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: const Color(0xFFE5F2F1),
                  borderRadius: BorderRadius.circular(17),
                ),
                child: const Row(
                  children: [
                    Icon(Icons.verified_user_outlined, color: MaydanColors.success),
                    SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        'المسابقة المتصلة تستخدم مستوى الأسئلة المعتمد من الخادم لضمان عدالة المنافسة.',
                        style: TextStyle(
                          color: MaydanColors.ink,
                          fontSize: 12,
                          height: 1.5,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 22),
            ],
            Text(
              'عدد الأسئلة',
              style: Theme.of(context).textTheme.titleLarge,
            ),
            const SizedBox(height: 5),
            Text(
              'المتاح في هذا الاختيار: $available سؤالًا',
              style: Theme.of(context).textTheme.bodySmall,
            ),
            const SizedBox(height: 12),
            Row(
              children: visibleCountOptions.map((value) {
                final selected = selectedCount == value;
                return Expanded(
                  child: Padding(
                    padding: EdgeInsetsDirectional.only(
                      end: value == visibleCountOptions.last ? 0 : 9,
                    ),
                    child: InkWell(
                      borderRadius: BorderRadius.circular(16),
                      onTap: () => setState(() => _questionCount = value),
                      child: AnimatedContainer(
                        duration: const Duration(milliseconds: 160),
                        height: 66,
                        decoration: BoxDecoration(
                          color: selected ? MaydanColors.ink : Colors.white,
                          borderRadius: BorderRadius.circular(16),
                          border: Border.all(
                            color: selected ? MaydanColors.ink : MaydanColors.line,
                          ),
                        ),
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Text(
                              value.toString(),
                              style: TextStyle(
                                color: selected ? Colors.white : MaydanColors.ink,
                                fontSize: 22,
                                fontWeight: FontWeight.w900,
                              ),
                            ),
                            Text(
                              'سؤال',
                              style: TextStyle(
                                color: selected
                                    ? const Color(0xFFD4DBE7)
                                    : MaydanColors.muted,
                                fontSize: 10,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                );
              }).toList(),
            ),
            const SizedBox(height: 20),
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: category.color.withValues(alpha: 0.11),
                borderRadius: BorderRadius.circular(18),
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(Icons.bolt_rounded, color: category.darkColor, size: 25),
                  const SizedBox(width: 11),
                  const Expanded(
                    child: Text(
                      'كل إجابة صحيحة تضيف نقاطًا. الإجابة السريعة ترفع نتيجتك، وبعد الجولة ستراجع إجاباتك وتفسيراتها.',
                      style: TextStyle(
                        color: MaydanColors.ink,
                        fontSize: 12,
                        height: 1.55,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 24),
            SizedBox(
              width: double.infinity,
              child: FilledButton.icon(
                onPressed: available == 0 || selectedCount == 0
                    ? null
                    : () => context.push(
                          '/quiz/play',
                          extra: QuizRunConfig(
                            categoryId: category.id,
                            questionCount: selectedCount,
                            trainingDifficulty: difficultyMode,
                            offline: !_serverMode,
                          ),
                        ),
                icon: const Icon(Icons.play_arrow_rounded),
                label: Text(
                  'ابدأ جولة $selectedCount سؤال',
                ),
              ),
            ),
            const SizedBox(height: 9),
            Center(
              child: Text(
                _serverMode
                    ? 'النتيجة المتصلة تعتمد على تحقق الخادم'
                    : 'التدريب المحلي محفوظ على هذا الجهاز',
                style: Theme.of(context).textTheme.bodySmall,
              ),
            ),
          ],
        ),
      ),
    );
  }

  void _setDifficulty(int value) {
    setState(() {
      _difficultyMode = value;
      final available = QuizQuestionBank.forTraining(
        widget.categoryId,
        difficultyMode: value,
      ).length;
      final options = <int>[5, 10, 15]
          .where((count) => count <= available)
          .toList(growable: false);
      _questionCount = options.isEmpty
          ? available
          : options.lastWhere(
              (count) => count <= _questionCount,
              orElse: () => options.first,
            );
    });
  }
}

class _DifficultyChip extends StatelessWidget {
  const _DifficultyChip({
    required this.label,
    required this.subtitle,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final String subtitle;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: selected ? MaydanColors.ink : Colors.white,
      borderRadius: BorderRadius.circular(15),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(15),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(15),
            border: Border.all(
              color: selected ? MaydanColors.ink : MaydanColors.line,
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                label,
                style: TextStyle(
                  color: selected ? Colors.white : MaydanColors.ink,
                  fontSize: 12,
                  fontWeight: FontWeight.w900,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                subtitle,
                style: TextStyle(
                  color: selected
                      ? const Color(0xFFD4DBE7)
                      : MaydanColors.muted,
                  fontSize: 10,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
