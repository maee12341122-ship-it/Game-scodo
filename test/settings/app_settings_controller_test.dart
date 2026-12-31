import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mind_orbit/core/database/app_database.dart';
import 'package:mind_orbit/core/settings/app_settings_controller.dart';

void main() {
  late AppDatabase database;

  setUp(() {
    database = AppDatabase(executor: NativeDatabase.memory());
  });

  tearDown(() async {
    await database.close();
  });

  test('loads and persists theme and accessibility text scale locally', () async {
    final settings = AppSettingsController(database);
    await settings.load();

    expect(settings.themeMode, ThemeMode.system);
    expect(settings.textScale, 1.0);

    await settings.setThemeMode(ThemeMode.dark);
    await settings.setTextScale(1.2);

    final restored = AppSettingsController(database);
    await restored.load();

    expect(restored.themeMode, ThemeMode.dark);
    expect(restored.textScale, 1.2);

    settings.dispose();
    restored.dispose();
  });

  test('clamps text scale to the accessible supported range', () async {
    final settings = AppSettingsController(database);
    await settings.load();

    await settings.setTextScale(3.0);
    expect(settings.textScale, 1.3);

    await settings.setTextScale(0.1);
    expect(settings.textScale, 0.9);

    settings.dispose();
  });

  test('persists the selected app language locally', () async {
    final settings = AppSettingsController(database);
    await settings.load();

    expect(settings.locale, const Locale('ar'));
    await settings.setLocale(const Locale('en'));

    final restored = AppSettingsController(database);
    await restored.load();

    expect(restored.locale, const Locale('en'));

    settings.dispose();
    restored.dispose();
  });

  test('rejects unsupported app languages', () async {
    final settings = AppSettingsController(database);
    await settings.load();

    await expectLater(
      settings.setLocale(const Locale('fr')),
      throwsArgumentError,
    );
    expect(settings.locale, const Locale('ar'));

    settings.dispose();
  });
}
