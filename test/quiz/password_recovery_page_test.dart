import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:maydan_quiz/quiz/password_recovery_page.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('rejects a password shorter than eight characters', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(home: PasswordRecoveryPage()),
    );

    await tester.enterText(find.byType(TextField).at(0), 'short');
    await tester.enterText(find.byType(TextField).at(1), 'short');
    await tester.tap(find.text('حفظ كلمة المرور الجديدة'));
    await tester.pumpAndSettle();

    expect(find.text('كلمة المرور يجب ألا تقل عن 8 أحرف.'), findsOneWidget);
  });

  testWidgets('rejects mismatched password confirmation', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(home: PasswordRecoveryPage()),
    );

    await tester.enterText(find.byType(TextField).at(0), 'valid-pass-123');
    await tester.enterText(find.byType(TextField).at(1), 'different-pass-123');
    await tester.tap(find.text('حفظ كلمة المرور الجديدة'));
    await tester.pumpAndSettle();

    expect(find.text('كلمتا المرور غير متطابقتين.'), findsOneWidget);
  });
}
