import 'dart:convert';

import 'package:drift/drift.dart';
import 'package:uuid/uuid.dart';

import '../../../core/database/app_database.dart';

class LocalPurchaseQueue {
  LocalPurchaseQueue(this._database);

  final AppDatabase _database;

  Future<List<LocalPendingPurchasesData>> forUser(String userId) {
    final query = _database.select(_database.localPendingPurchases)
      ..where((row) => row.userId.equals(userId))
      ..orderBy([(row) => OrderingTerm.desc(row.createdAt)]);
    return query.get();
  }

  Future<LocalPendingPurchasesData?> pendingForItem({
    required String userId,
    required String itemId,
  }) {
    final query = _database.select(_database.localPendingPurchases)
      ..where((row) =>
          row.userId.equals(userId) &
          row.itemId.equals(itemId) &
          row.requestState.equals('pending'))
      ..orderBy([(row) => OrderingTerm.desc(row.createdAt)])
      ..limit(1);
    return query.getSingleOrNull();
  }

  Future<LocalPendingPurchasesData> enqueue({
    required String userId,
    required String itemId,
    required String category,
  }) {
    return _database.transaction(() async {
      final existing = await pendingForItem(
        userId: userId,
        itemId: itemId,
      );
      if (existing != null) return existing;

      final requestId = const Uuid().v4();
      final now = DateTime.now().toUtc();
      final payload = jsonEncode(<String, Object?>{
        'userId': userId,
        'itemId': itemId,
        'category': category,
      });

      await _database.into(_database.localPendingPurchases).insert(
            LocalPendingPurchasesCompanion.insert(
              purchaseRequestId: requestId,
              userId: userId,
              itemId: itemId,
              category: category,
              requestState: const Value('pending'),
              createdAt: now,
            ),
          );

      await _database.into(_database.syncOutbox).insert(
            SyncOutboxCompanion.insert(
              operationId: requestId,
              entityType: 'purchase',
              entityId: requestId,
              operationType: 'purchase_cosmetic',
              payloadJson: payload,
              createdAt: now,
            ),
          );

      return (await (_database.select(_database.localPendingPurchases)
            ..where((row) => row.purchaseRequestId.equals(requestId)))
          .getSingle());
    });
  }

  Future<void> setStatus({
    required String requestId,
    required String status,
    String? resultJson,
  }) async {
    await (_database.update(_database.localPendingPurchases)
          ..where((row) => row.purchaseRequestId.equals(requestId)))
        .write(
      LocalPendingPurchasesCompanion(
        requestState: Value(status),
        resultJson: Value(resultJson),
      ),
    );
  }
}
