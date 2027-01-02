import 'package:material_ui/material_ui.dart';
import 'package:go_router/go_router.dart';
import '../core/maydan_theme.dart';
import 'question_bank.dart';
import 'quiz_models.dart';
import 'quiz_local_store.dart';

class QuizResultPage extends StatelessWidget {
  const QuizResultPage({required this.result, super.key});
  final QuizRunSummary result;

  static String _difficultyLabel(int value) => switch (value) {
        1 => 'تمهيدي',
        2 => 'سهل',
        3 => 'متوسط',
        4 => 'صعب',
        _ => 'خبير',
      };

  @override
  Widget build(BuildContext context) {
    final category = QuizQuestionBank.categoryById(result.categoryId);
    final runTitle = result.isTournament
        ? 'بطولة مِيدان'
        : result.isDailyChallenge
            ? result.serverVerified
                ? 'تحدي اليوم الرسمي'
                : 'تدريب يومي محلي'
            : category.title;
    final perfect = result.accuracy == 100;
    return Scaffold(
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 28, 20, 24),
          children: [
            Align(
              alignment: AlignmentDirectional.centerStart,
              child: TextButton.icon(
                onPressed: () => context.go(
                  result.isTournament ? '/tournaments' : '/',
                ),
                icon: const Icon(Icons.arrow_forward_rounded),
                label: Text(result.isTournament ? 'البطولات' : 'الرئيسية'),
              ),
            ),
            const SizedBox(height: 16),
            Container(
              width: 92,
              height: 92,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: perfect ? MaydanColors.yellow : category.color,
                borderRadius: BorderRadius.circular(30),
              ),
              child: Icon(
                perfect ? Icons.workspace_premium_rounded : Icons.emoji_events_rounded,
                size: 47,
                color: MaydanColors.ink,
              ),
            ),
            const SizedBox(height: 23),
            Text(
              perfect ? 'يا سلام! جولة كاملة' : 'جولة طيبة!',
              style: Theme.of(context).textTheme.displayMedium?.copyWith(fontSize: 34),
            ),
            const SizedBox(height: 7),
            Text(
              'أنهيت ' + runTitle + '. استمر، وكل جولة تزيد خبرتك.',
              style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                    color: MaydanColors.muted,
                  ),
            ),
            const SizedBox(height: 24),
            Container(
              padding: const EdgeInsets.all(22),
              decoration: BoxDecoration(
                color: MaydanColors.ink,
                borderRadius: BorderRadius.circular(26),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text('مجموع نقاطك', style: TextStyle(color: Color(0xFFC8D0DF), fontWeight: FontWeight.w700)),
                  const SizedBox(height: 4),
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      Text(
                        result.score.toString(),
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 48,
                          height: 1,
                          fontWeight: FontWeight.w900,
                          letterSpacing: -1.4,
                        ),
                      ),
                      const Padding(
                        padding: EdgeInsets.only(bottom: 5, right: 8),
                        child: Text('نقطة', style: TextStyle(color: MaydanColors.yellow, fontWeight: FontWeight.w800)),
                      ),
                    ],
                  ),
                  const SizedBox(height: 19),
                  Row(
                    children: [
                      _ResultMetric(
                        value: result.correctCount.toString() + '/' + result.totalCount.toString(),
                        label: 'إجابات صحيحة',
                      ),
                      const SizedBox(width: 22),
                      _ResultMetric(value: result.accuracy.toString() + '%', label: 'الدقة'),
                      const SizedBox(width: 22),
                      _ResultMetric(value: result.elapsedSeconds.toString() + 's', label: 'الوقت'),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(height: 15),
            Container(
              padding: const EdgeInsets.all(17),
              decoration: BoxDecoration(
                color: const Color(0xFFFFEAB2),
                borderRadius: BorderRadius.circular(20),
              ),
              child: Row(
                children: [
                  const Icon(Icons.bolt_rounded, color: MaydanColors.ink, size: 28),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      result.serverVerified
                          ? 'تم اعتماد ' + result.xpEarned.toString() + ' نقطة خبرة في حسابك على الخادم'
                          : '+' + result.xpEarned.toString() + ' نقطة خبرة أُضيفت إلى ملفك على هذا الجهاز',
                      style: const TextStyle(color: MaydanColors.ink, fontWeight: FontWeight.w800),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 24),
            FutureBuilder(
              future: appLocalStore.loadUnlockedBadges(),
              builder: (context, snapshot) {
                final badges = snapshot.data ?? const [];
                if (badges.isEmpty) return const SizedBox.shrink();
                return Padding(
                  padding: const EdgeInsets.only(bottom: 20),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'شارات التدريب التي حصلت عليها',
                        style: Theme.of(context).textTheme.titleLarge,
                      ),
                      const SizedBox(height: 10),
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: badges.map((badge) => Chip(
                          avatar: Text(badge.icon),
                          label: Text(badge.title),
                          backgroundColor: MaydanColors.yellow.withValues(alpha: 0.25),
                          side: BorderSide(color: MaydanColors.line),
                        )).toList(growable: false),
                      ),
                    ],
                  ),
                );
              },
            ),
            Text('مراجعة إجاباتك', style: Theme.of(context).textTheme.titleLarge),
            const SizedBox(height: 11),
            ...result.answers.asMap().entries.map((entry) {
              final index = entry.key;
              final item = entry.value;
              return Container(
                margin: const EdgeInsets.only(bottom: 9),
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(17),
                  border: Border.all(color: MaydanColors.line),
                ),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Icon(
                      item.isCorrect ? Icons.check_circle_rounded : Icons.info_rounded,
                      color: item.isCorrect ? MaydanColors.success : MaydanColors.coral,
                      size: 21,
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('سؤال ' + (index + 1).toString(), style: Theme.of(context).textTheme.bodySmall),
                          const SizedBox(height: 3),
                          Text(item.question.prompt, style: Theme.of(context).textTheme.titleMedium),
                          const SizedBox(height: 5),
                          Text(item.question.explanation, style: Theme.of(context).textTheme.bodySmall),
                          const SizedBox(height: 5),
                          Text(
                            'المصدر: ' + item.question.sourceLabel,
                            style: const TextStyle(
                              color: MaydanColors.muted,
                              fontSize: 10,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          Text(
                            'مستوى الصعوبة: ' + _difficultyLabel(item.question.difficulty),
                            style: const TextStyle(
                              color: MaydanColors.blue,
                              fontSize: 10,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ],
                      ),
                    ),
                    Text(
                      item.isCorrect ? '+' + item.points.toString() : '0',
                      style: TextStyle(
                        fontWeight: FontWeight.w900,
                        color: item.isCorrect ? MaydanColors.success : MaydanColors.muted,
                      ),
                    ),
                  ],
                ),
              );
            }),
            const SizedBox(height: 12),
            FilledButton.icon(
              onPressed: () => context.push('/quiz/setup/' + category.id),
              icon: const Icon(Icons.replay_rounded),
              label: const Text('جولة جديدة'),
            ),
            const SizedBox(height: 9),
            OutlinedButton(
              onPressed: () => context.go('/'),
              child: const Text('العودة للرئيسية'),
            ),
          ],
        ),
      ),
    );
  }
}

class _ResultMetric extends StatelessWidget {
  const _ResultMetric({required this.value, required this.label});
  final String value;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            value,
            style: const TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.w900),
          ),
          const SizedBox(height: 3),
          Text(
            label,
            style: const TextStyle(color: Color(0xFFC8D0DF), fontSize: 10, fontWeight: FontWeight.w600),
          ),
        ],
      ),
    );
  }
}
