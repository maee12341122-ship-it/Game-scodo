import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mind_orbit/features/games/domain/engine_contract.dart';
import 'package:mind_orbit/features/games/presentation/game_hint_action.dart';

void main() {
  testWidgets('debug mock reward gates hint generation', (tester) async {
    var generated = 0;
    await tester.pumpWidget(
      MaterialApp(
        locale: const Locale('ar'),
        supportedLocales: const <Locale>[Locale('ar'), Locale('en')],
        localizationsDelegates: GlobalMaterialLocalizations.delegates,
        home: Scaffold(
          appBar: AppBar(
            actions: [
              GameHintAction(
                onGenerate: (level) {
                  generated += 1;
                  expect(level, HintLevel.direction);
                  return const HintOutcome(
                    available: true,
                    message: 'hint_consider_cell',
                    row: 0,
                    column: 1,
                  );
                },
              ),
            ],
          ),
        ),
      ),
    );

    await tester.tap(find.byTooltip('تلميح'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('توجيه'));
    await tester.pumpAndSettle();
    expect(generated, 0);

    await tester.tap(find.text('محاكاة اكتمال الإعلان'));
    await tester.pumpAndSettle();
    expect(generated, 1);
    expect(find.textContaining('الصف 1، العمود 2'), findsOneWidget);
  });

  testWidgets('cancelling debug mock reward does not grant a hint',
      (tester) async {
    var generated = 0;
    await tester.pumpWidget(
      MaterialApp(
        locale: const Locale('ar'),
        supportedLocales: const <Locale>[Locale('ar'), Locale('en')],
        localizationsDelegates: GlobalMaterialLocalizations.delegates,
        home: Scaffold(
          appBar: AppBar(
            actions: [
              GameHintAction(
                onGenerate: (_) {
                  generated += 1;
                  return const HintOutcome(
                    available: true,
                    message: 'hint_consider_cell',
                  );
                },
              ),
            ],
          ),
        ),
      ),
    );

    await tester.tap(find.byTooltip('تلميح'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('توجيه'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('إلغاء').last);
    await tester.pumpAndSettle();
    expect(generated, 0);
  });
}
