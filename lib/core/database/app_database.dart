import 'package:drift/drift.dart';
import 'package:drift_flutter/drift_flutter.dart';

part 'app_database.g.dart';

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
  DateTimeColumn get updatedAt => dateTime()();

  @override
  Set<Column> get primaryKey => <Column>{sessionId};
}

class SyncOutbox extends Table {
  TextColumn get operationId => text()();
  TextColumn get entityType => text()();
  TextColumn get entityId => text()();
  TextColumn get operationType => text()();
  TextColumn get payloadJson => text()();
  TextColumn get syncStatus => text().withDefault(const Constant('pending'))();
  IntColumn get attempts => integer().withDefault(const Constant(0))();
  DateTimeColumn get createdAt => dateTime()();

  @override
  Set<Column> get primaryKey => <Column>{operationId};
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

@DriftDatabase(tables: <Type>[
  LocalGameSessions,
  SyncOutbox,
  CachedStagePacks,
])
class AppDatabase extends _$AppDatabase {
  AppDatabase()
      : super(
          driftDatabase(
            name: 'mind_orbit',
            web: DriftWebOptions(
              sqlite3Wasm: Uri.parse('sqlite3.wasm'),
              driftWorker: Uri.parse('drift_worker.js'),
            ),
          ),
        );

  @override
  int get schemaVersion => 1;
}
