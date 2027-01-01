import 'package:material_ui/material_ui.dart';
import '../core/maydan_theme.dart';

class LeaderboardPage extends StatelessWidget {
  const LeaderboardPage({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 22, 20, 28),
          children: [
            Text(
              'لوحة الصدارة',
              style: Theme.of(context).textTheme.displayMedium?.copyWith(fontSize: 31),
            ),
            const SizedBox(height: 6),
            Text(
              'منافسة عادلة بين لاعبي ميدان في كل أنحاء الوطن العربي.',
              style: Theme.of(context).textTheme.bodyMedium?.copyWith(color: MaydanColors.muted),
            ),
            const SizedBox(height: 24),
            Container(
              padding: const EdgeInsets.all(21),
              decoration: BoxDecoration(
                color: MaydanColors.ink,
                borderRadius: BorderRadius.circular(25),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Icon(Icons.public_rounded, color: MaydanColors.yellow, size: 30),
                  const SizedBox(height: 14),
                  const Text(
                    'الترتيب العربي',
                    style: TextStyle(color: Colors.white, fontSize: 23, fontWeight: FontWeight.w900),
                  ),
                  const SizedBox(height: 7),
                  const Text(
                    'سيظهر ترتيب اللاعبين بعد تفعيل الحسابات والمنافسات المتصلة بالخادم.',
                    style: TextStyle(color: Color(0xFFCFD5E1), height: 1.55),
                  ),
                  const SizedBox(height: 17),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: 0.1),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: const Text(
                      'لا توجد نتائج عالمية تجريبية معروضة',
                      style: TextStyle(color: MaydanColors.yellow, fontSize: 11, fontWeight: FontWeight.w800),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 22),
            Text('التصنيفات القادمة', style: Theme.of(context).textTheme.titleLarge),
            const SizedBox(height: 12),
            const _ComingRow(
              icon: Icons.calendar_view_week_rounded,
              title: 'ترتيب الأسبوع',
              subtitle: 'من جمع أكبر نقاط خلال الأسبوع؟',
              color: MaydanColors.coral,
            ),
            const _ComingRow(
              icon: Icons.flag_rounded,
              title: 'ترتيب الدول',
              subtitle: 'منافسة بين لاعبي الدول العربية.',
              color: MaydanColors.mint,
            ),
            const _ComingRow(
              icon: Icons.sports_score_rounded,
              title: 'ترتيب الفئات',
              subtitle: 'أفضل لاعبي الرياضة والثقافة والعلوم.',
              color: MaydanColors.blue,
            ),
          ],
        ),
      ),
    );
  }
}

class _ComingRow extends StatelessWidget {
  const _ComingRow({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.color,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(17),
        border: Border.all(color: MaydanColors.line),
      ),
      child: Row(
        children: [
          Container(
            width: 43,
            height: 43,
            decoration: BoxDecoration(
              color: color.withValues(alpha: 0.14),
              borderRadius: BorderRadius.circular(14),
            ),
            child: Icon(icon, color: color),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: Theme.of(context).textTheme.titleMedium),
                const SizedBox(height: 3),
                Text(subtitle, style: Theme.of(context).textTheme.bodySmall),
              ],
            ),
          ),
          const Icon(Icons.lock_outline_rounded, color: MaydanColors.muted, size: 18),
        ],
      ),
    );
  }
}
