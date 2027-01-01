import 'package:material_ui/material_ui.dart';
import 'package:go_router/go_router.dart';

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

  @override
  Widget build(BuildContext context) {
    final category = QuizQuestionBank.categoryById(widget.categoryId);
    final available = QuizQuestionBank.byCategory(category.id).length;
    final maxQuestions = available.clamp(1, 5).toInt();

    return Scaffold(
      appBar: AppBar(
        title: const Text('استعد للجولة'),
        leading: IconButton(
          onPressed: () => context.pop(),
          icon: const Icon(Icons.arrow_forward_rounded),
        ),
      ),
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 64,
                height: 64,
                decoration: BoxDecoration(
                  color: category.color,
                  borderRadius: BorderRadius.circular(21),
                ),
                child: Icon(category.icon, color: Colors.white, size: 32),
              ),
              const SizedBox(height: 18),
              Text(category.title, style: Theme.of(context).textTheme.displayMedium),
              const SizedBox(height: 7),
              Text(
                'جولة خفيفة من الأسئلة المختارة في هذا المجال.',
                style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                      color: MaydanColors.muted,
                    ),
              ),
              const SizedBox(height: 28),
              Text('كم سؤالًا تريد؟', style: Theme.of(context).textTheme.titleLarge),
              const SizedBox(height: 13),
              Row(
                children: List.generate(maxQuestions, (index) {
                  final value = index + 1;
                  return Expanded(
                    child: Padding(
                      padding: EdgeInsetsDirectional.only(
                        end: index == maxQuestions - 1 ? 0 : 8,
                      ),
                      child: InkWell(
                        borderRadius: BorderRadius.circular(14),
                        onTap: () => setState(() => _questionCount = value),
                        child: AnimatedContainer(
                          duration: const Duration(milliseconds: 170),
                          height: 55,
                          alignment: Alignment.center,
                          decoration: BoxDecoration(
                            color: _questionCount == value
                                ? MaydanColors.ink
                                : Colors.white,
                            borderRadius: BorderRadius.circular(14),
                            border: Border.all(
                              color: _questionCount == value
                                  ? MaydanColors.ink
                                  : MaydanColors.line,
                            ),
                          ),
                          child: Text(
                            value.toString(),
                            style: TextStyle(
                              fontSize: 17,
                              fontWeight: FontWeight.w900,
                              color: _questionCount == value
                                  ? Colors.white
                                  : MaydanColors.ink,
                            ),
                          ),
                        ),
                      ),
                    ),
                  );
                }),
              ),
              const SizedBox(height: 24),
              Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: category.color.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(19),
                ),
                child: Row(
                  children: [
                    Icon(category.icon, color: category.darkColor, size: 24),
                    const SizedBox(width: 11),
                    Expanded(
                      child: Text(
                        'لكل إجابة صحيحة نقاط، ومع السرعة تكسب نقاطًا إضافية.',
                        style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                              fontWeight: FontWeight.w700,
                            ),
                      ),
                    ),
                  ],
                ),
              ),
              const Spacer(),
              SizedBox(
                width: double.infinity,
                child: FilledButton.icon(
                  onPressed: available == 0
                      ? null
                      : () => context.push(
                            '/quiz/play',
                            extra: QuizRunConfig(
                              categoryId: category.id,
                              questionCount: _questionCount,
                            ),
                          ),
                  icon: const Icon(Icons.play_arrow_rounded),
                  label: const Text('ابدأ المسابقة'),
                ),
              ),
              const SizedBox(height: 8),
              Center(
                child: Text(
                  'تستغرق الجولة نحو دقيقتين',
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
