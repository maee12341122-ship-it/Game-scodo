import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mind_orbit/core/database/app_database.dart';
import 'package:mind_orbit/core/settings/app_settings_controller.dart';
import 'package:mind_orbit/main.dart';

void main() {
  testWidgets('renders the MIND ORBIT game library', (tester) async {
    final database = AppDatabase(executor: NativeDatabase.memory());
    final settings = AppSettingsController(database);
    await settings.load();
    addTearDown(() async {
      settings.dispose();
      await database.close();
    });

    await tester.pumpWidget(MindOrbitApp(settings: settings));
    await tester.pumpAndSettle();

    expect(find.text('MIND ORBIT'), findsOneWidget);
    expect(find.text('سودوكو'), findsOneWidget);
  });
}
