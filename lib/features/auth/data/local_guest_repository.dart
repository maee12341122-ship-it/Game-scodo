import 'package:drift/drift.dart';
import 'package:uuid/uuid.dart';

import '../../../core/database/app_database.dart';

class LocalGuestRepository {
  LocalGuestRepository(this._database);

  final AppDatabase _database;

  Future<LocalGuestProfileData> getOrCreate({
    String displayName = 'ضيف',
  }) async {
    final query = _database.select(_database.localGuestProfiles)..limit(1);
    final existing = await query.getSingleOrNull();
    if (existing != null) return existing;

    final now = DateTime.now().toUtc();
    final guestId = const Uuid().v4();
    await _database.into(_database.localGuestProfiles).insert(
          LocalGuestProfilesCompanion.insert(
            guestId: guestId,
            displayName: displayName,
            createdAt: now,
            updatedAt: now,
          ),
        );
    return (_database.select(_database.localGuestProfiles)
          ..where((row) => row.guestId.equals(guestId)))
        .getSingle();
  }

  Future<void> updateDisplayName(String guestId, String displayName) async {
    final cleanName = displayName.trim();
    if (cleanName.isEmpty || cleanName.length > 32) {
      throw ArgumentError('Guest display name must contain 1–32 characters.');
    }
    await (_database.update(_database.localGuestProfiles)
          ..where((row) => row.guestId.equals(guestId)))
        .write(
      LocalGuestProfilesCompanion(
        displayName: Value(cleanName),
        updatedAt: Value(DateTime.now().toUtc()),
      ),
    );
  }
}
