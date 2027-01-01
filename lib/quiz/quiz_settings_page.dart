import 'package:material_ui/material_ui.dart';
import 'package:go_router/go_router.dart';

import '../core/maydan_theme.dart';

class QuizSettingsPage extends StatelessWidget {
  const QuizSettingsPage({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('الإعدادات')),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(20),
          children: [
            Text(
              'كل شيء واضح وبسيط',
              style: Theme.of(context).textTheme.headlineLarge,
            ),
            const SizedBox(height: 7),
            Text(
              'إعدادات ميدان الأساسية في مكان واحد.',
              style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                    color: MaydanColors.muted,
                  ),
            ),
            const SizedBox(height: 20),
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: const Icon(Icons.person_outline_rounded),
              title: const Text('الحساب'),
              subtitle: const Text('تسجيل الدخول أو إنشاء حساب'),
              trailing: const Icon(Icons.chevron_left_rounded),
              onTap: () => context.push('/account'),
            ),
            const Divider(height: 24),
            const ListTile(
              contentPadding: EdgeInsets.zero,
              leading: Icon(Icons.privacy_tip_outlined),
              title: Text('الخصوصية'),
              subtitle: Text('نتائج الضيف محلية، وبيانات الحساب لا تظهر إلا وفق صلاحياتها.'),
            ),
            const ListTile(
              contentPadding: EdgeInsets.zero,
              leading: Icon(Icons.menu_book_outlined),
              title: Text('جودة الأسئلة'),
              subtitle: Text('تتم مراجعة الأسئلة ومصادرها قبل اعتمادها للمسابقات العامة.'),
            ),
            const ListTile(
              contentPadding: EdgeInsets.zero,
              leading: Icon(Icons.info_outline_rounded),
              title: Text('عن ميدان'),
              subtitle: Text('منصة مسابقات عربية — الإصدار التأسيسي.'),
            ),
            const SizedBox(height: 18),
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
