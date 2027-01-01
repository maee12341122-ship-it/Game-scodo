import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:maydan_quiz/main.dart';
import 'package:maydan_quiz/quiz/quiz_local_store.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('renders the Maydan quiz home without legacy puzzle games', (tester) async {
    SharedPreferences.setMockInitialValues({});
    final preferences = await SharedPreferences.getInstance();
    appLocalStore = QuizLocalStore(preferences);

    await tester.pumpWidget(const MaydanApp());
    await tester.pumpAndSettle();

    expect(find.text('مِيدان'), findsOneWidget);
    expect(find.text('اختر ميدانك'), findsOneWidget);
    expect(find.text('رياضة'), findsOneWidget);
    expect(find.text('ثقافة عامة'), findsOneWidget);
    expect(find.text('سودوكو'), findsNothing);
    expect(find.text('كلمات متقاطعة'), findsNothing);
  });
}
