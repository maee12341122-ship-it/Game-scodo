import 'package:material_ui/material_ui.dart';
import 'package:go_router/go_router.dart';
import '../core/maydan_theme.dart';
import 'quiz_local_store.dart';
import 'quiz_models.dart';

class ProfilePage extends StatefulWidget {
  const ProfilePage({super.key});

  @override
  State<ProfilePage> createState() => _ProfilePageState();
}

class _ProfilePageState extends State<ProfilePage> {
  late Future<PlayerStats> _statsFuture;

  @override
  void initState() {
    super.initState();
    _statsFuture = appLocalStore.loadStats();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: FutureBuilder<PlayerStats>(
          future: _statsFuture,
          builder: (context, snapshot) {
            final stats = snapshot.data ?? const PlayerStats();
            return ListView(
              padding: const EdgeInsets.fromLTRB(20, 22, 20, 28),
              children: [
                Text(
                  'ملف اللاعب',
                  style: Theme.of(context).textTheme.displayMedium?.copyWith(fontSize: 31),
                ),
                const SizedBox(height: 19),
                Container(
                  padding: const EdgeInsets.all(20),
                  decoration: BoxDecoration(
                    color: MaydanColors.ink,
                    borderRadius: BorderRadius.circular(25),
                  ),
                  child: Row(
                    children: [
                      Container(
                        width: 61,
                        height: 61,
                        decoration: BoxDecoration(
                          color: MaydanColors.yellow,
                          borderRadius: BorderRadius.circular(20),
                        ),
                        child: const Icon(Icons.person_rounded, color: MaydanColors.ink, size: 34),
                      ),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              stats.displayName,
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 19,
                                fontWeight: FontWeight.w900,
                              ),
                            ),
                            const SizedBox(height: 4),
                            const Text(
                              'ضيف ميدان · حفظ محلي على هذا الجهاز',
                              style: TextStyle(color: Color(0xFFCAD2E0), fontSize: 11),
                            ),
                          ],
                        ),
                      ),
                      IconButton(
                        onPressed: () => _editName(stats.displayName),
                        color: Colors.white,
                        icon: const Icon(Icons.edit_outlined),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 19),
                Row(
                  children: [
                    Expanded(
                      child: _StatCard(
                        value: stats.totalQuizzes.toString(),
                        label: 'مسابقة',
                        color: MaydanColors.blue,
                        icon: Icons.quiz_rounded,
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: _StatCard(
                        value: stats.totalXp.toString(),
                        label: 'نقطة خبرة',
                        color: MaydanColors.coral,
                        icon: Icons.bolt_rounded,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(
                      child: _StatCard(
                        value: stats.accuracy.toString() + '%',
                        label: 'دقة الإجابة',
                        color: MaydanColors.mint,
                        icon: Icons.track_changes_rounded,
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: _StatCard(
                        value: stats.bestScore.toString(),
                        label: 'أفضل نتيجة',
                        color: MaydanColors.lilac,
                        icon: Icons.emoji_events_rounded,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 22),
                Text('حسابك ومزامنتك', style: Theme.of(context).textTheme.titleLarge),
                const SizedBox(height: 9),
                Container(
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: const Color(0xFFE5F2F1),
                    borderRadius: BorderRadius.circular(18),
                  ),
                  child: const Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Icon(Icons.cloud_sync_outlined, color: MaydanColors.success),
                      SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          'أنت تلعب الآن كضيف. ربط الحساب والمزامنة بين الأجهزة سيُفعّلان مع خدمات الحسابات في المرحلة التالية.',
                          style: TextStyle(
                            color: MaydanColors.ink,
                            height: 1.5,
                            fontWeight: FontWeight.w600,
                            fontSize: 12,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 23),
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: const Icon(Icons.login_rounded),
                  title: const Text('تسجيل الدخول'),
                  subtitle: const Text('احفظ نتائجك وشارك من أكثر من جهاز'),
                  trailing: const Icon(Icons.chevron_left_rounded),
                  onTap: () => context.push('/account'),
                ),
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: const Icon(Icons.fact_check_outlined),
                  title: const Text('إدارة المحتوى'),
                  subtitle: const Text('لوحة مراجعة وإدارة بنك الأسئلة'),
                  trailing: const Icon(Icons.chevron_left_rounded),
                  onTap: () => context.push('/admin'),
                ),
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: const Icon(Icons.settings_outlined),
                  title: const Text('الإعدادات'),
                  subtitle: const Text('خيارات التطبيق والخصوصية'),
                  trailing: const Icon(Icons.chevron_left_rounded),
                  onTap: () => context.push('/settings'),
                ),
                const SizedBox(height: 23),
                Text('حول ميدان', style: Theme.of(context).textTheme.titleLarge),
                const SizedBox(height: 10),
                const ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: Icon(Icons.auto_awesome_outlined),
                  title: Text('منصة مسابقات عربية'),
                  subtitle: Text('الإصدار التأسيسي 1.0.0'),
                ),
                const ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: Icon(Icons.privacy_tip_outlined),
                  title: Text('الخصوصية والبيانات'),
                  subtitle: Text('نتائج الضيف محفوظة محليًا على الجهاز.'),
                ),
              ],
            );
          },
        ),
      ),
    );
  }

  Future<void> _editName(String current) async {
    final controller = TextEditingController(text: current);
    final name = await showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('اسم اللاعب'),
        content: TextField(
          controller: controller,
          maxLength: 24,
          decoration: const InputDecoration(hintText: 'اكتب اسمك'),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('إلغاء'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, controller.text.trim()),
            child: const Text('حفظ'),
          ),
        ],
      ),
    );
    controller.dispose();
    if (name == null || name.isEmpty) return;
    await appLocalStore.saveDisplayName(name);
    if (!mounted) return;
    setState(() => _statsFuture = appLocalStore.loadStats());
  }
}

class _StatCard extends StatelessWidget {
  const _StatCard({
    required this.value,
    required this.label,
    required this.color,
    required this.icon,
  });

  final String value;
  final String label;
  final Color color;
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(15),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(19),
        border: Border.all(color: MaydanColors.line),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, color: color, size: 21),
          const SizedBox(height: 12),
          Text(value, style: Theme.of(context).textTheme.headlineMedium),
          const SizedBox(height: 2),
          Text(label, style: Theme.of(context).textTheme.bodySmall),
        ],
      ),
    );
  }
}
