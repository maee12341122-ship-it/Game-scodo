import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mind_orbit/features/games/presentation/game_text.dart';

void main() {
  testWidgets('game text follows the active Arabic or English locale', (
    tester,
  ) async {
    Future<void> pumpLocale(Locale locale) {
      return tester.pumpWidget(
        MaterialApp(
          locale: locale,
          supportedLocales: const <Locale>[
            Locale('ar'),
            Locale('en'),
          ],
          localizationsDelegates: GlobalMaterialLocalizations.delegates,
          home: Builder(
            builder: (context) => Scaffold(
              body: Text(gameText(context, 'مرحبا', 'Hello')),
            ),
          ),
        ),
      );
    }

    await pumpLocale(const Locale('ar'));
    expect(find.text('مرحبا'), findsOneWidget);

    await pumpLocale(const Locale('en'));
    expect(find.text('Hello'), findsOneWidget);
  });
}
