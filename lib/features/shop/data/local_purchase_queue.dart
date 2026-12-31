import 'dart:convert';

import 'package:drift/drift.dart';
import 'package:uuid/uuid.dart';

import '../../../core/database/app_database.dart';

class LocalPurchaseQueue {
  LocalPurchaseQueue(this._database);

  final AppDatabase _database;

  Future<List<LocalPendingPurchase>> forUser(String userId) {
    final query = _database.select(_database.localPendingPurchases)
      ..where((row) => row.userId.equals(userId))
      ..orderBy([(row) => OrderingTerm.desc(row.createdAt)]);
    return query.get();
  }

  Future<LocalPendingPurchase?> pendingForItem({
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

  /// Creates an idempotent purchase intent and reserves its outbox row
  /// for an immediate foreground RPC. Returning null means an earlier
  /// pending request for the same account/item already exists and must be
  /// handled by the background synchronizer.
  Future<LocalPendingPurchase?> enqueueImmediateIfNew({
    required String userId,
    required String itemId,
    required String category,
  }) {
    return _database.transaction(() async {
      final existing = await pendingForItem(
        userId: userId,
        itemId: itemId,
      );
      if (existing != null) return null;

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
              userId: Value(userId),
              itemId: itemId,
              category: Value(category),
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
              syncStatus: const Value('syncing'),
              createdAt: now,
            ),
          );

      return (await (_database.select(_database.localPendingPurchases)
                ..where((row) => row.purchaseRequestId.equals(requestId)))
              .getSingle());
    });
  }

  Future<void> setOutboxStatus({
    required String requestId,
    required String status,
    String? error,
  }) async {
    await (_database.update(_database.syncOutbox)
          ..where((row) => row.operationId.equals(requestId)))
        .write(
      SyncOutboxCompanion(
        syncStatus: Value(status),
        lastError: Value(error),
        nextAttemptAt: const Value(null),
      ),
    );
  }

  Future<LocalPendingPurchase> enqueue({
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
              userId: Value(userId),
              itemId: itemId,
              category: Value(category),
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
