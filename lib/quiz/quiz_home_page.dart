import 'package:material_ui/material_ui.dart';
import 'package:go_router/go_router.dart';
import '../core/maydan_theme.dart';
import 'question_bank.dart';
import 'quiz_models.dart';

class QuizHomePage extends StatelessWidget {
  const QuizHomePage({super.key});

  @override
  Widget build(BuildContext context) {
    final width = MediaQuery.sizeOf(context).width;
    final columns = width >= 760 ? 4 : 2;
    return Scaffold(
      body: SafeArea(
        child: CustomScrollView(
          physics: const BouncingScrollPhysics(),
          slivers: [
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(20, 16, 20, 28),
              sliver: SliverList(
                delegate: SliverChildListDelegate([
                  _Header(onProfile: () => context.go('/profile')),
                  const SizedBox(height: 25),
                  const _Greeting(),
                  const SizedBox(height: 13),
                  const _CollectionStrip(),
                  const SizedBox(height: 18),
                  _FeaturedArena(
                    onTap: () => context.push(
                      '/quiz/play',
                      extra: const QuizRunConfig(
                        categoryId: 'mixed',
                        questionCount: 5,
                        dailyChallenge: true,
                      ),
                    ),
                  ),
                  const SizedBox(height: 29),
                  const _SectionHeading(
                    title: 'اختر ميدانك',
                    subtitle: 'كل جولة تفتح لك بابًا جديدًا',
                  ),
                  const SizedBox(height: 14),
                  GridView.builder(
                    shrinkWrap: true,
                    physics: const NeverScrollableScrollPhysics(),
                    itemCount: QuizQuestionBank.categories.length,
                    gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                      crossAxisCount: columns,
                      crossAxisSpacing: 12,
                      mainAxisSpacing: 12,
                      childAspectRatio: width >= 760 ? 1.25 : 1.35,
                    ),
                    itemBuilder: (context, index) {
                      final category = QuizQuestionBank.categories[index];
                      return _CategoryTile(
                        category: category,
                        onTap: () => context.push('/quiz/setup/' + category.id),
                      );
                    },
                  ),
                  const SizedBox(height: 28),
                  _PartyBanner(onTap: () => context.go('/arena')),
                  const SizedBox(height: 12),
                  _TournamentBanner(onTap: () => context.push('/tournaments')),
                  const SizedBox(height: 24),
                  const _DailyNote(),
                ]),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _CollectionStrip extends StatelessWidget {
  const _CollectionStrip();

  @override
  Widget build(BuildContext context) {
    final values = [
      (QuizQuestionBank.questions.length.toString(), 'سؤال تدريبي', Icons.quiz_rounded),
      (QuizQuestionBank.categories.length.toString(), 'ميادين', Icons.grid_view_rounded),
      ('5', 'مستويات', Icons.stacked_bar_chart_rounded),
    ];
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: MaydanColors.line),
      ),
      child: Row(
        children: [
          for (var index = 0; index < values.length; index++) ...[
            if (index > 0)
              Container(
                width: 1,
                height: 34,
                margin: const EdgeInsets.symmetric(horizontal: 10),
                color: MaydanColors.line,
              ),
            Expanded(
              child: Row(
                children: [
                  Icon(values[index].$3, color: MaydanColors.blue, size: 19),
                  const SizedBox(width: 7),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          values[index].$1,
                          style: const TextStyle(
                            color: MaydanColors.ink,
                            fontWeight: FontWeight.w900,
                            fontSize: 17,
                          ),
                        ),
                        Text(
                          values[index].$2,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            color: MaydanColors.muted,
                            fontSize: 9,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _Header extends StatelessWidget {
  const _Header({required this.onProfile});
  final VoidCallback onProfile;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Container(
          width: 44,
          height: 44,
          decoration: BoxDecoration(
            color: MaydanColors.ink,
            borderRadius: BorderRadius.circular(15),
          ),
          child: const Icon(Icons.bolt_rounded, color: MaydanColors.yellow, size: 27),
        ),
        const SizedBox(width: 11),
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'مِيدان',
              style: Theme.of(context).textTheme.titleLarge?.copyWith(
                    fontSize: 22,
                    letterSpacing: -0.4,
                  ),
            ),
            const Text(
              'منصة المسابقات العربية',
              style: TextStyle(
                color: MaydanColors.muted,
                fontSize: 11,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ),
        const Spacer(),
        IconButton.filledTonal(
          onPressed: onProfile,
          style: IconButton.styleFrom(
            backgroundColor: Colors.white,
            foregroundColor: MaydanColors.ink,
            fixedSize: const Size(46, 46),
          ),
          icon: const Icon(Icons.person_outline_rounded),
        ),
      ],
    );
  }
}

class _Greeting extends StatelessWidget {
  const _Greeting();

  @override
  Widget build(BuildContext context) {
    final hour = DateTime.now().hour;
    final greeting = hour < 12
        ? 'صباح المعرفة'
        : hour < 18
            ? 'مساء التحدّي'
            : 'مساء المعرفة';
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          greeting,
          style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                color: MaydanColors.coral,
                fontWeight: FontWeight.w800,
              ),
        ),
        const SizedBox(height: 5),
        Text(
          'جاهز تختبر\nمعلوماتك؟',
          style: Theme.of(context).textTheme.displayMedium?.copyWith(
                fontSize: 35,
                height: 1.12,
              ),
        ),
        const SizedBox(height: 7),
        Text(
          'اختر موضوعك، واجمع النقاط، وخلك في الصدارة.',
          style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                color: MaydanColors.muted,
              ),
        ),
      ],
    );
  }
}

class _FeaturedArena extends StatelessWidget {
  const _FeaturedArena({required this.onTap});
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: MaydanColors.ink,
      borderRadius: BorderRadius.circular(28),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: SizedBox(
          height: 190,
          child: Stack(
            children: [
              Positioned.fill(child: CustomPaint(painter: _ArenaPatternPainter())),
              Positioned(
                left: -15,
                top: -35,
                child: Container(
                  width: 145,
                  height: 145,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    border: Border.all(color: Colors.white.withValues(alpha: 0.09), width: 1.5),
                  ),
                ),
              ),
              Positioned(
                left: 18,
                bottom: 18,
                child: Transform.rotate(
                  angle: -0.11,
                  child: Container(
                    width: 76,
                    height: 76,
                    decoration: BoxDecoration(
                      color: MaydanColors.yellow,
                      borderRadius: BorderRadius.circular(23),
                    ),
                    child: const Icon(Icons.emoji_events_rounded, color: MaydanColors.ink, size: 39),
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(22, 21, 22, 19),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                      decoration: BoxDecoration(
                        color: MaydanColors.coral,
                        borderRadius: BorderRadius.circular(30),
                      ),
                      child: const Text(
                        'تحدي اليوم',
                        style: TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.w800),
                      ),
                    ),
                    const Spacer(),
                    const Text(
                      'من كل الميادين…\nتنافس مع الجميع',
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: 23,
                        height: 1.25,
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        const Text(
                          '5 أسئلة موحدة للجميع',
                          style: TextStyle(color: Color(0xFFD2D8E4), fontSize: 12, fontWeight: FontWeight.w600),
                        ),
                        const SizedBox(width: 12),
                        Container(
                          width: 5,
                          height: 5,
                          decoration: const BoxDecoration(color: MaydanColors.yellow, shape: BoxShape.circle),
                        ),
                        const SizedBox(width: 12),
                        const Text(
                          'ابدأ الآن',
                          style: TextStyle(color: MaydanColors.yellow, fontSize: 12, fontWeight: FontWeight.w800),
                        ),
                        const SizedBox(width: 5),
                        const Icon(Icons.arrow_back_rounded, color: MaydanColors.yellow, size: 16),
                      ],
                    ),
                  ],
                ),
              ),
              Positioned(
                right: 21,
                top: 27,
                child: Column(
                  children: [
                    Text(
                      '05',
                      style: TextStyle(
                        color: Colors.white.withValues(alpha: 0.16),
                        fontSize: 66,
                        height: 0.95,
                        fontWeight: FontWeight.w900,
                        letterSpacing: -5,
                      ),
                    ),
                    const Text(
                      'سؤال',
                      style: TextStyle(color: Color(0xFFBFC8D9), fontSize: 11, fontWeight: FontWeight.w700),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _SectionHeading extends StatelessWidget {
  const _SectionHeading({required this.title, required this.subtitle});
  final String title;
  final String subtitle;

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(title, style: Theme.of(context).textTheme.headlineMedium),
              const SizedBox(height: 3),
              Text(subtitle, style: Theme.of(context).textTheme.bodySmall),
            ],
          ),
        ),
        const Icon(Icons.grid_view_rounded, color: MaydanColors.muted, size: 20),
      ],
    );
  }
}

class _CategoryTile extends StatelessWidget {
  const _CategoryTile({required this.category, required this.onTap});
  final QuizCategory category;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: category.color,
      borderRadius: BorderRadius.circular(22),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Stack(
          children: [
            Positioned(
              left: -17,
              bottom: -24,
              child: Container(
                width: 94,
                height: 94,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  border: Border.all(color: Colors.white.withValues(alpha: 0.18), width: 15),
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.all(15),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    width: 39,
                    height: 39,
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: 0.22),
                      borderRadius: BorderRadius.circular(13),
                    ),
                    child: Icon(category.icon, color: Colors.white, size: 22),
                  ),
                  const Spacer(),
                  Text(
                    category.title,
                    style: const TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.w900),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    category.subtitle,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: Colors.white.withValues(alpha: 0.85),
                      fontSize: 10,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
              ),
            ),
            Positioned(
              left: 12,
              top: 12,
              child: Icon(
                Icons.north_west_rounded,
                size: 16,
                color: Colors.white.withValues(alpha: 0.7),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _PartyBanner extends StatelessWidget {
  const _PartyBanner({required this.onTap});
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: MaydanColors.yellow,
      borderRadius: BorderRadius.circular(23),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(17),
          child: Row(
            children: [
              Container(
                width: 50,
                height: 50,
                decoration: BoxDecoration(
                  color: MaydanColors.ink,
                  borderRadius: BorderRadius.circular(17),
                ),
                child: const Icon(Icons.groups_rounded, color: Colors.white, size: 27),
              ),
              const SizedBox(width: 13),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'جمّع أصحابك',
                      style: Theme.of(context).textTheme.titleLarge?.copyWith(fontSize: 17),
                    ),
                    const SizedBox(height: 3),
                    const Text(
                      'لوحة تحدّي لفريقين على جهاز واحد',
                      style: TextStyle(color: MaydanColors.inkSoft, fontSize: 11, fontWeight: FontWeight.w600),
                    ),
                  ],
                ),
              ),
              const Icon(Icons.arrow_back_rounded, color: MaydanColors.ink, size: 21),
            ],
          ),
        ),
      ),
    );
  }
}

class _DailyNote extends StatelessWidget {
  const _DailyNote();

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        const Icon(Icons.lightbulb_outline_rounded, color: MaydanColors.coral, size: 19),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            'المعرفة تكبر بالمشاركة. خذ جولة اليوم وارجع بكرة بسؤال جديد.',
            style: Theme.of(context).textTheme.bodySmall?.copyWith(fontWeight: FontWeight.w600),
          ),
        ),
      ],
    );
  }
}

class _ArenaPatternPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final ring = Paint()
      ..color = Colors.white.withValues(alpha: 0.055)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.2;
    for (var i = 0; i < 4; i++) {
      final rect = Rect.fromCircle(
        center: Offset(size.width - 55, 38),
        radius: 28.0 + i * 24,
      );
      canvas.drawArc(rect, 0.2, 3.6, false, ring);
    }
    final dots = Paint()..color = MaydanColors.coral.withValues(alpha: 0.7);
    for (var row = 0; row < 3; row++) {
      for (var col = 0; col < 5; col++) {
        canvas.drawCircle(
          Offset(size.width - 28 - col * 13, size.height - 25 - row * 13),
          2.1,
          dots,
        );
      }
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
class _TournamentBanner extends StatelessWidget {
  const _TournamentBanner({required this.onTap});
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: const Color(0xFFE8EAF8),
      borderRadius: BorderRadius.circular(22),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(17, 15, 17, 15),
          child: Row(
            children: [
              Container(
                width: 47,
                height: 47,
                decoration: BoxDecoration(
                  color: MaydanColors.lilac,
                  borderRadius: BorderRadius.circular(15),
                ),
                child: const Icon(
                  Icons.emoji_events_rounded,
                  color: Colors.white,
                  size: 25,
                ),
              ),
              const SizedBox(width: 12),
              const Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'البطولات',
                      style: TextStyle(
                        color: MaydanColors.ink,
                        fontSize: 15,
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                    SizedBox(height: 3),
                    Text(
                      'سجّل ونافس على مركزك بين اللاعبين',
                      style: TextStyle(
                        color: MaydanColors.muted,
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
              ),
              const Icon(Icons.arrow_back_rounded, color: MaydanColors.ink),
            ],
          ),
        ),
      ),
    );
  }
}
