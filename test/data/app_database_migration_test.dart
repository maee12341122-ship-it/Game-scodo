import 'dart:io';

import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:mind_orbit/core/database/app_database.dart';

void main() {
  late Directory directory;
  late AppDatabase database;

  setUp(() async {
    directory = await Directory.systemTemp.createTemp('mind_orbit_migration_');
  });

  tearDown(() async {
    await database.close();
    await directory.delete(recursive: true);
  });

  Future<void> openLegacyDatabase({
    required int version,
    required bool includeSessions,
    required bool includeGuestProfile,
    required bool includePendingPurchases,
    required bool pendingPurchasesHaveOwner,
  }) async {
    final file = File('${directory.path}/mind_orbit.sqlite');
    database = AppDatabase(
      executor: NativeDatabase(
        file,
        setup: (db) {
          if (includeSessions) {
            db.execute('''
              CREATE TABLE local_game_sessions (
                session_id TEXT NOT NULL PRIMARY KEY,
                user_id TEXT,
                game_id TEXT NOT NULL,
                stage_id TEXT NOT NULL,
                session_state TEXT NOT NULL,
                snapshot_json TEXT NOT NULL,
                elapsed_seconds INTEGER NOT NULL DEFAULT 0,
                move_count INTEGER NOT NULL DEFAULT 0,
                error_count INTEGER NOT NULL DEFAULT 0,
                hint_count INTEGER NOT NULL DEFAULT 0,
                updated_at INTEGER NOT NULL
              )
            ''');
            db.execute('''
              INSERT INTO local_game_sessions (
                session_id,user_id,game_id,stage_id,session_state,
                snapshot_json,updated_at
              ) VALUES (
                'legacy-session','legacy-user','sudoku','sudoku.demo',
                'in_progress','{"board":[1,0,0,4]}',1700000000
              )
            ''');
            db.execute('''
              CREATE TABLE sync_outbox (
                operation_id TEXT NOT NULL PRIMARY KEY,
                entity_type TEXT NOT NULL,
                entity_id TEXT NOT NULL,
                operation_type TEXT NOT NULL,
                payload_json TEXT NOT NULL,
                sync_status TEXT NOT NULL DEFAULT 'pending',
                attempts INTEGER NOT NULL DEFAULT 0,
                created_at INTEGER NOT NULL
              )
            ''');
            db.execute('''
              INSERT INTO sync_outbox (
                operation_id,entity_type,entity_id,operation_type,
                payload_json,created_at
              ) VALUES (
                'legacy-operation','game_session','legacy-session',
                'sync_game_session','{}',1700000000
              )
            ''');
          }

          if (includeGuestProfile) {
            db.execute('''
              CREATE TABLE local_guest_profiles (
                guest_id TEXT NOT NULL PRIMARY KEY,
                display_name TEXT NOT NULL,
                selected_companion_id TEXT,
                player_level INTEGER NOT NULL DEFAULT 1,
                experience INTEGER NOT NULL DEFAULT 0,
                created_at INTEGER NOT NULL,
                updated_at INTEGER NOT NULL
              )
            ''');
            db.execute('''
              INSERT INTO local_guest_profiles (
                guest_id,display_name,player_level,experience,
                created_at,updated_at
              ) VALUES (
                'legacy-guest','ضيف',2,125,1700000000,1700000000
              )
            ''');
          }

          if (includePendingPurchases) {
            final ownerColumns = pendingPurchasesHaveOwner
                ? '''
                    user_id TEXT NOT NULL DEFAULT '',
                    category TEXT NOT NULL DEFAULT '',
                  '''
                : '';
            db.execute('''
              CREATE TABLE local_pending_purchases (
                purchase_request_id TEXT NOT NULL PRIMARY KEY,
                $ownerColumns
                item_id TEXT NOT NULL,
                request_state TEXT NOT NULL DEFAULT 'pending',
                result_json TEXT,
                created_at INTEGER NOT NULL
              )
            ''');
            if (pendingPurchasesHaveOwner) {
              db.execute('''
                INSERT INTO local_pending_purchases (
                  purchase_request_id,user_id,category,item_id,
                  request_state,created_at
                ) VALUES (
                  'legacy-purchase','legacy-account','hat','orbit_blue_hat',
                  'pending',1700000000
                )
              ''');
            } else {
              db.execute('''
                INSERT INTO local_pending_purchases (
                  purchase_request_id,item_id,request_state,created_at
                ) VALUES (
                  'legacy-purchase','orbit_blue_hat','pending',1700000000
                )
              ''');
            }
          }

          db.execute('PRAGMA user_version = $version');
        },
      ),
    );
  }

  Future<List<String>> columns(String table) async {
    final rows = await database.customSelect(
      "SELECT name FROM pragma_table_info('$table')",
    ).get();
    return rows.map((row) => row.read<String>('name')).toList();
  }

  test('v1 upgrade creates new tables once and preserves session outbox', () async {
    await openLegacyDatabase(
      version: 1,
      includeSessions: true,
      includeGuestProfile: false,
      includePendingPurchases: false,
      pendingPurchasesHaveOwner: false,
    );

    final session = await (database.select(database.localGameSessions)
          ..where((row) => row.sessionId.equals('legacy-session')))
        .getSingle();
    final operation = await (database.select(database.syncOutbox)
          ..where((row) => row.operationId.equals('legacy-operation')))
        .getSingle();

    expect(session.contentVersion, 1);
    expect(session.snapshotJson, '{"board":[1,0,0,4]}');
    expect(operation.lastError, isNull);
    expect(operation.nextAttemptAt, isNull);

    expect(await columns('local_guest_profiles'), contains('local_coins'));
    expect(await columns('local_pending_purchases'), contains('user_id'));
    expect(await columns('local_pending_purchases'), contains('category'));
  });

  test('v2 upgrade adds v3/v4 fields and isolates legacy unowned purchases', () async {
    await openLegacyDatabase(
      version: 2,
      includeSessions: false,
      includeGuestProfile: true,
      includePendingPurchases: true,
      pendingPurchasesHaveOwner: false,
    );

    final guest = await (database.select(database.localGuestProfiles)
          ..where((row) => row.guestId.equals('legacy-guest')))
        .getSingle();
    final purchase = await (database.select(database.localPendingPurchases)
          ..where((row) => row.purchaseRequestId.equals('legacy-purchase')))
        .getSingle();

    expect(guest.experience, 125);
    expect(guest.playerLevel, 2);
    expect(guest.localCoins, 0);
    expect(purchase.userId, '');
    expect(purchase.category, '');
    expect(purchase.requestState, 'local_only');
  });

  test('v3 upgrade adds local guest coins and preserves account-owned purchases', () async {
    await openLegacyDatabase(
      version: 3,
      includeSessions: false,
      includeGuestProfile: true,
      includePendingPurchases: true,
      pendingPurchasesHaveOwner: true,
    );

    final guest = await (database.select(database.localGuestProfiles)
          ..where((row) => row.guestId.equals('legacy-guest')))
        .getSingle();
    final purchase = await (database.select(database.localPendingPurchases)
          ..where((row) => row.purchaseRequestId.equals('legacy-purchase')))
        .getSingle();

    expect(guest.experience, 125);
    expect(guest.localCoins, 0);
    expect(purchase.userId, 'legacy-account');
    expect(purchase.category, 'hat');
    expect(purchase.requestState, 'pending');
  });
}
