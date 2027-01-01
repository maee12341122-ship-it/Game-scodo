import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:maydan_quiz/main.dart';
import 'package:maydan_quiz/quiz/quiz_local_store.dart';
import 'package:maydan_quiz/quiz/party_board_page.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('renders the Maydan quiz home without legacy puzzle games', (tester) async {
    SharedPreferences.setMockInitialValues({});
    final preferences = await SharedPreferences.getInstance();
    appLocalStore = QuizLocalStore(preferences);

    await tester.pumpWidget(const MaydanApp());
    await tester.pumpAndSettle();

    expect(find.text('مِيدان'), findsOneWidget);
    expect(find.text('160'), findsOneWidget);
    expect(find.text('سؤال تدريبي'), findsOneWidget);
    final homeScroll = find.byType(Scrollable).first;
    await tester.scrollUntilVisible(
      find.text('اختر ميدانك'),
      260,
      scrollable: homeScroll,
    );
    await tester.pumpAndSettle();
    expect(find.text('اختر ميدانك'), findsOneWidget);
    await tester.scrollUntilVisible(
      find.text('رياضة'),
      240,
      scrollable: homeScroll,
    );
    await tester.pumpAndSettle();
    expect(find.text('رياضة'), findsOneWidget);
    expect(find.text('ثقافة عامة'), findsOneWidget);
    expect(find.text('سؤال تدريبي'), findsOneWidget);
    expect(find.text('سودوكو'), findsNothing);
    expect(find.text('كلمات متقاطعة'), findsNothing);
  });
  testWidgets('lets both party teams customize their names', (tester) async {
    await tester.pumpWidget(const MaterialApp(home: PartyBoardPage()));
    await tester.pumpAndSettle();

    final renameButton = find.byTooltip('تغيير اسم الفريق').first;
    await tester.ensureVisible(renameButton);
    await tester.tap(renameButton);
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextFormField), 'الصقور');
    await tester.tap(find.text('حفظ الاسم'));
    await tester.pumpAndSettle();

    expect(find.text('الصقور'), findsOneWidget);
    expect(find.text('الفريق الثاني'), findsOneWidget);
  });
}

