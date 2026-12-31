import 'package:drift/drift.dart';
import 'package:drift_flutter/drift_flutter.dart';

part 'app_database.g.dart';

class LocalGuestProfiles extends Table {
  TextColumn get guestId => text()();
  TextColumn get displayName => text()();
  TextColumn get selectedCompanionId => text().nullable()();
  IntColumn get playerLevel => integer().withDefault(const Constant(1))();
  IntColumn get experience => integer().withDefault(const Constant(0))();
  IntColumn get localCoins => integer().withDefault(const Constant(0))();
  DateTimeColumn get createdAt => dateTime()();
  DateTimeColumn get updatedAt => dateTime()();

  @override
  Set<Column> get primaryKey => <Column>{guestId};
}

class LocalUserSettings extends Table {
  TextColumn get settingKey => text()();
  TextColumn get settingValue => text()();
  DateTimeColumn get updatedAt => dateTime()();

  @override
  Set<Column> get primaryKey => <Column>{settingKey};
}

class LocalGameProgress extends Table {
  TextColumn get gameId => text()();
  IntColumn get currentStageNumber => integer().withDefault(const Constant(1))();
  IntColumn get completedStages => integer().withDefault(const Constant(0))();
  IntColumn get totalStars => integer().withDefault(const Constant(0))();
  IntColumn get bestScore => integer().withDefault(const Constant(0))();
  DateTimeColumn get lastPlayedAt => dateTime().nullable()();
  DateTimeColumn get updatedAt => dateTime()();

  @override
  Set<Column> get primaryKey => <Column>{gameId};
}

class LocalGameSessions extends Table {
  TextColumn get sessionId => text()();
  TextColumn get userId => text().nullable()();
  TextColumn get gameId => text()();
  TextColumn get stageId => text()();
  TextColumn get sessionState => text()();
  TextColumn get snapshotJson => text()();
  IntColumn get elapsedSeconds => integer().withDefault(const Constant(0))();
  IntColumn get moveCount => integer().withDefault(const Constant(0))();
  IntColumn get errorCount => integer().withDefault(const Constant(0))();
  IntColumn get hintCount => integer().withDefault(const Constant(0))();
  IntColumn get contentVersion => integer().withDefault(const Constant(1))();
  DateTimeColumn get updatedAt => dateTime()();

  @override
  Set<Column> get primaryKey => <Column>{sessionId};
}

class LocalStageResults extends Table {
  TextColumn get localResultId => text()();
  TextColumn get gameId => text()();
  TextColumn get stageId => text()();
  IntColumn get stars => integer().withDefault(const Constant(0))();
  IntColumn get score => integer().withDefault(const Constant(0))();
  IntColumn get elapsedSeconds => integer().withDefault(const Constant(0))();
  IntColumn get errorCount => integer().withDefault(const Constant(0))();
  IntColumn get hintCount => integer().withDefault(const Constant(0))();
  TextColumn get verificationStatus =>
      text().withDefault(const Constant('pending_verification'))();
  DateTimeColumn get completedAt => dateTime()();

  @override
  Set<Column> get primaryKey => <Column>{localResultId};
}

class LocalTaskEvents extends Table {
  TextColumn get eventId => text()();
  TextColumn get taskTemplateId => text()();
  TextColumn get eventType => text()();
  TextColumn get payloadJson => text()();
  TextColumn get verificationStatus =>
      text().withDefault(const Constant('pending'))();
  DateTimeColumn get createdAt => dateTime()();

  @override
  Set<Column> get primaryKey => <Column>{eventId};
}

class LocalAchievements extends Table {
  TextColumn get achievementId => text()();
  IntColumn get progressValue => integer().withDefault(const Constant(0))();
  BoolColumn get unlockedLocally => boolean().withDefault(const Constant(false))();
  BoolColumn get cloudVerified => boolean().withDefault(const Constant(false))();
  DateTimeColumn get unlockedAt => dateTime().nullable()();

  @override
  Set<Column> get primaryKey => <Column>{achievementId};
}

class LocalInventory extends Table {
  TextColumn get itemId => text()();
  IntColumn get quantity => integer().withDefault(const Constant(1))();
  TextColumn get ownershipState =>
      text().withDefault(const Constant('pending_cloud_verification'))();
  DateTimeColumn get acquiredAt => dateTime()();

  @override
  Set<Column> get primaryKey => <Column>{itemId};
}

class LocalPendingPurchases extends Table {
  TextColumn get purchaseRequestId => text()();
  TextColumn get userId => text().withDefault(const Constant(''))();
  TextColumn get itemId => text()();
  TextColumn get category => text().withDefault(const Constant(''))();
  TextColumn get requestState =>
      text().withDefault(const Constant('pending'))();
  TextColumn get resultJson => text().nullable()();
  DateTimeColumn get createdAt => dateTime()();

  @override
  Set<Column> get primaryKey => <Column>{purchaseRequestId};
}

class SyncOutbox extends Table {
  TextColumn get operationId => text()();
  TextColumn get entityType => text()();
  TextColumn get entityId => text()();
  TextColumn get operationType => text()();
  TextColumn get payloadJson => text()();
  TextColumn get syncStatus => text().withDefault(const Constant('pending'))();
  IntColumn get attempts => integer().withDefault(const Constant(0))();
  TextColumn get lastError => text().nullable()();
  DateTimeColumn get nextAttemptAt => dateTime().nullable()();
  DateTimeColumn get createdAt => dateTime()();

  @override
  Set<Column> get primaryKey => <Column>{operationId};
}

class SyncConflicts extends Table {
  TextColumn get conflictId => text()();
  TextColumn get entityType => text()();
  TextColumn get entityId => text()();
  TextColumn get localPayload => text()();
  TextColumn get cloudPayload => text()();
  TextColumn get resolution => text().nullable()();
  DateTimeColumn get detectedAt => dateTime()();

  @override
  Set<Column> get primaryKey => <Column>{conflictId};
}

class CachedStagePacks extends Table {
  TextColumn get packId => text()();
  TextColumn get gameId => text()();
  IntColumn get contentVersion => integer()();
  TextColumn get contentHash => text()();
  TextColumn get localPath => text()();
  DateTimeColumn get cachedAt => dateTime()();

  @override
  Set<Column> get primaryKey => <Column>{packId};
}

class LocalNotifications extends Table {
  TextColumn get notificationId => text()();
  TextColumn get notificationType => text()();
  TextColumn get title => text()();
  TextColumn get body => text()();
  TextColumn get payloadJson => text().withDefault(const Constant('{}'))();
  BoolColumn get isRead => boolean().withDefault(const Constant(false))();
  DateTimeColumn get createdAt => dateTime()();

  @override
  Set<Column> get primaryKey => <Column>{notificationId};
}

@DriftDatabase(tables: <Type>[
  LocalGuestProfiles,
  LocalUserSettings,
  LocalGameProgress,
  LocalGameSessions,
  LocalStageResults,
  LocalTaskEvents,
  LocalAchievements,
  LocalInventory,
  LocalPendingPurchases,
  SyncOutbox,
  SyncConflicts,
  CachedStagePacks,
  LocalNotifications,
])
class AppDatabase extends _$AppDatabase {
  AppDatabase({QueryExecutor? executor})
      : super(
          executor ??
              driftDatabase(
                name: 'mind_orbit',
                web: DriftWebOptions(
                  sqlite3Wasm: Uri.parse('sqlite3.wasm'),
                  driftWorker: Uri.parse('drift_worker.js'),
                ),
              ),
        );

  @override
  int get schemaVersion => 4;

  @override
  MigrationStrategy get migration => MigrationStrategy(
        onCreate: (Migrator migrator) async {
          await migrator.createAll();
        },
        onUpgrade: (Migrator migrator, int from, int to) async {
          if (from < 2) {
            await migrator.addColumn(localGameSessions, localGameSessions.contentVersion);
            await migrator.addColumn(syncOutbox, syncOutbox.lastError);
            await migrator.addColumn(syncOutbox, syncOutbox.nextAttemptAt);
            await migrator.createTable(localGuestProfiles);
            await migrator.createTable(localUserSettings);
            await migrator.createTable(localGameProgress);
            await migrator.createTable(localStageResults);
            await migrator.createTable(localTaskEvents);
            await migrator.createTable(localAchievements);
            await migrator.createTable(localInventory);
            await migrator.createTable(localPendingPurchases);
            await migrator.createTable(syncConflicts);
            await migrator.createTable(localNotifications);
          }
          // A v1 database creates these new v2 tables using the current
          // definitions above, so skip columns that are already present.
          if (from >= 2 && from < 3) {
            await migrator.addColumn(
              localPendingPurchases,
              localPendingPurchases.userId,
            );
            await migrator.addColumn(
              localPendingPurchases,
              localPendingPurchases.category,
            );
            // Old purchase intents have no trusted account owner. Keep them
            // local-only rather than associating them with a later sign-in.
            await migrator.customStatement(
              "UPDATE local_pending_purchases "
              "SET request_state = 'local_only' "
              "WHERE user_id = '' AND request_state = 'pending'",
            );
          }
          if (from >= 2 && from < 4) {
            await migrator.addColumn(
              localGuestProfiles,
              localGuestProfiles.localCoins,
            );
          }
        },
      );
}
