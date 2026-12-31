import 'dart:async';

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:drift/drift.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../database/app_database.dart';

/// Device-first application preferences with optional RLS-protected theme sync.
class AppSettingsController extends ChangeNotifier {
  AppSettingsController(
    this._database, {
    SupabaseClient? supabase,
    Connectivity? connectivity,
  })  : _supabase = supabase,
        _connectivity = supabase == null ? null : (connectivity ?? Connectivity()) {
    if (_supabase != null) {
      _authSubscription = _supabase!.auth.onAuthStateChange.listen((_) {
        unawaited(_syncThemeToCloud());
      });
    }
    if (_connectivity != null) {
      _connectivitySubscription =
          _connectivity!.onConnectivityChanged.listen((_) {
        unawaited(_syncThemeToCloud());
      });
    }
  }

  final AppDatabase _database;
  final SupabaseClient? _supabase;
  final Connectivity? _connectivity;

  StreamSubscription<AuthState>? _authSubscription;
  StreamSubscription<List<ConnectivityResult>>? _connectivitySubscription;
  bool _syncing = false;
  bool _disposed = false;
  DateTime? _localThemeUpdatedAt;
  String? _localThemeOwnerId;

  ThemeMode _themeMode = ThemeMode.system;
  Locale _locale = const Locale('ar');
  double _textScale = 1.0;
  int _pendingSyncOperations = 0;
  String _cloudSyncStatus = 'محلي';

  ThemeMode get themeMode => _themeMode;
  Locale get locale => _locale;
  double get textScale => _textScale;
  int get pendingSyncOperations => _pendingSyncOperations;
  String get cloudSyncStatus => _cloudSyncStatus;

  Future<void> load() async {
    final rows = await _database.select(_database.localUserSettings).get();
    for (final row in rows) {
      switch (row.settingKey) {
        case 'theme_mode':
          _themeMode = _themeModeFromName(row.settingValue);
          _localThemeUpdatedAt = row.updatedAt;
          break;
        case 'theme_owner_id':
          _localThemeOwnerId = row.settingValue.isEmpty ? null : row.settingValue;
          break;
        case 'app_locale':
          final languageCode = row.settingValue.toLowerCase();
          if (languageCode == 'ar' || languageCode == 'en') {
            _locale = Locale(languageCode);
          }
          break;
        case 'text_scale':
          final parsed = double.tryParse(row.settingValue);
          if (parsed != null && parsed.isFinite) {
            _textScale = parsed.clamp(0.9, 1.3).toDouble();
          }
          break;
      }
    }
    await refreshPendingSyncCount();
    unawaited(_syncThemeToCloud());
    _notifySafely();
  }

  Future<void> setThemeMode(ThemeMode value) async {
    if (_themeMode == value) return;
    _themeMode = value;
    final now = DateTime.now().toUtc();
    _localThemeUpdatedAt = now;
    _localThemeOwnerId = _supabase?.auth.currentUser?.id;
    _notifySafely();
    await _saveLocal('theme_mode', value.name, now);
    await _saveLocal('theme_owner_id', _localThemeOwnerId ?? '', now);
    unawaited(_syncThemeToCloud());
  }

  Future<void> setTextScale(double value) async {
    final normalized = value.clamp(0.9, 1.3).toDouble();
    if ((_textScale - normalized).abs() < 0.001) return;
    _textScale = normalized;
    _notifySafely();
    await _saveLocal(
      'text_scale',
      normalized.toStringAsFixed(2),
      DateTime.now().toUtc(),
    );
  }

  Future<void> setLocale(Locale value) async {
    final languageCode = value.languageCode.toLowerCase();
    if (languageCode != 'ar' && languageCode != 'en') {
      throw ArgumentError.value(
        value,
        'value',
        'Only Arabic and English are supported.',
      );
    }
    final normalized = Locale(languageCode);
    if (_locale == normalized) return;
    _locale = normalized;
    _notifySafely();
    await _saveLocal(
      'app_locale',
      languageCode,
      DateTime.now().toUtc(),
    );
  }

  Future<void> refreshPendingSyncCount() async {
    final rows = await (_database.select(_database.syncOutbox)
          ..where((row) => row.syncStatus.isIn(
                const <String>['pending', 'syncing', 'failed'],
              )))
        .get();
    _pendingSyncOperations = rows.length;
    _notifySafely();
  }

  Future<void> _saveLocal(
    String key,
    String value,
    DateTime updatedAt,
  ) async {
    await _database.into(_database.localUserSettings).insertOnConflictUpdate(
          LocalUserSettingsCompanion.insert(
            settingKey: key,
            settingValue: value,
            updatedAt: updatedAt,
          ),
        );
  }

  ThemeMode _themeModeFromName(String value) => switch (value) {
        'light' => ThemeMode.light,
        'dark' => ThemeMode.dark,
        _ => ThemeMode.system,
      };

  Future<void> _syncThemeToCloud() async {
    final client = _supabase;
    if (_disposed || client == null || _syncing) return;
    final userId = client.auth.currentUser?.id;
    if (userId == null) {
      _cloudSyncStatus = 'محلي — سجّل الدخول لمزامنة الإعدادات';
      _notifySafely();
      return;
    }

    _syncing = true;
    try {
      final connectivity = _connectivity;
      if (connectivity != null) {
        final available = await connectivity.checkConnectivity();
        if (available.isEmpty ||
            available.every((item) => item == ConnectivityResult.none)) {
          _cloudSyncStatus = 'محفوظ على الجهاز — بانتظار الإنترنت';
          return;
        }
      }

      final remote = await client
          .from('user_settings')
          .select('theme_mode, updated_at')
          .eq('user_id', userId)
          .maybeSingle();

      if (remote == null) {
        await client.from('user_settings').insert(<String, Object?>{
          'user_id': userId,
          'theme_mode': _themeMode.name,
        });
        _localThemeOwnerId = userId;
        _localThemeUpdatedAt = DateTime.now().toUtc();
        await _saveLocal('theme_owner_id', userId, _localThemeUpdatedAt!);
        _cloudSyncStatus = 'تمت مزامنة الإعدادات';
        return;
      }

      final remoteTheme = _themeModeFromName(
        remote['theme_mode']?.toString() ?? 'system',
      );
      final remoteUpdatedAt = DateTime.tryParse(
            remote['updated_at']?.toString() ?? '',
          )?.toUtc() ??
          DateTime.fromMillisecondsSinceEpoch(0, isUtc: true);
      final localUpdatedAt = _localThemeUpdatedAt;

      final sameAccount = _localThemeOwnerId == userId;
      if (sameAccount &&
          localUpdatedAt != null &&
          localUpdatedAt.isAfter(remoteUpdatedAt)) {
        await client.from('user_settings').update(<String, Object?>{
          'theme_mode': _themeMode.name,
          'updated_at': localUpdatedAt.toIso8601String(),
        }).eq('user_id', userId);
        _localThemeOwnerId = userId;
        await _saveLocal('theme_owner_id', userId, localUpdatedAt);
      } else {
        _themeMode = remoteTheme;
        _localThemeOwnerId = userId;
        _localThemeUpdatedAt = remoteUpdatedAt;
        await _saveLocal(
          'theme_mode',
          remoteTheme.name,
          remoteUpdatedAt,
        );
        await _saveLocal('theme_owner_id', userId, remoteUpdatedAt);
        _notifySafely();
      }
      _cloudSyncStatus = 'تمت مزامنة الإعدادات';
    } catch (error, stackTrace) {
      _cloudSyncStatus = 'محفوظ على الجهاز — تعذرت المزامنة';
      debugPrint('MIND ORBIT settings sync deferred: $error\n$stackTrace');
    } finally {
      _syncing = false;
      _notifySafely();
    }
  }

  void _notifySafely() {
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    unawaited(_authSubscription?.cancel());
    unawaited(_connectivitySubscription?.cancel());
    super.dispose();
  }
}
