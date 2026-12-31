import 'dart:convert';

import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:mind_orbit/core/database/app_database.dart';
import 'package:mind_orbit/features/shop/data/local_purchase_queue.dart';

void main() {
  late AppDatabase database;
  late LocalPurchaseQueue queue;

  setUp(() {
    database = AppDatabase(executor: NativeDatabase.memory());
    queue = LocalPurchaseQueue(database);
  });

  tearDown(() async {
    await database.close();
  });

  test('offline purchase request is account scoped and idempotent', () async {
    final first = await queue.enqueue(
      userId: 'account-a',
      itemId: 'orbit_blue_hat',
      category: 'hat',
    );
    final duplicate = await queue.enqueue(
      userId: 'account-a',
      itemId: 'orbit_blue_hat',
      category: 'hat',
    );
    final otherUser = await queue.forUser('account-b');
    final rows = await queue.forUser('account-a');
    final outbox = await database.select(database.syncOutbox).get();

    expect(first.purchaseRequestId, duplicate.purchaseRequestId);
    expect(rows, hasLength(1));
    expect(rows.single.requestState, 'pending');
    expect(otherUser, isEmpty);
    expect(outbox, hasLength(1));
    expect(outbox.single.operationType, 'purchase_cosmetic');
    expect(outbox.single.operationId, first.purchaseRequestId);

    final payload = jsonDecode(outbox.single.payloadJson) as Map<String, dynamic>;
    expect(payload['userId'], 'account-a');
    expect(payload['itemId'], 'orbit_blue_hat');
    expect(payload['category'], 'hat');
  });

  test('server response can confirm or reject a queued request', () async {
    final queued = await queue.enqueue(
      userId: 'account-a',
      itemId: 'sakin_companion',
      category: 'companion',
    );

    await queue.setStatus(
      requestId: queued.purchaseRequestId,
      status: 'confirmed',
      resultJson: jsonEncode(<String, Object?>{'success': true}),
    );

    var current = await (database.select(database.localPendingPurchases)
          ..where((row) =>
              row.purchaseRequestId.equals(queued.purchaseRequestId)))
        .getSingle();
    expect(current.requestState, 'confirmed');
    expect(jsonDecode(current.resultJson!)['success'], isTrue);

    await queue.setStatus(
      requestId: queued.purchaseRequestId,
      status: 'rejected',
      resultJson: jsonEncode(<String, Object?>{'error': 'insufficient_funds'}),
    );

    current = await (database.select(database.localPendingPurchases)
          ..where((row) =>
              row.purchaseRequestId.equals(queued.purchaseRequestId)))
        .getSingle();
    expect(current.requestState, 'rejected');
    expect(jsonDecode(current.resultJson!)['error'], 'insufficient_funds');
  });
  test('foreground purchase reserves a stable outbox id before the RPC', () async {
    final first = await queue.enqueueImmediateIfNew(
      userId: 'account-a',
      itemId: 'moon_companion',
      category: 'companion',
    );
    final duplicate = await queue.enqueueImmediateIfNew(
      userId: 'account-a',
      itemId: 'moon_companion',
      category: 'companion',
    );

    expect(first, isNotNull);
    expect(duplicate, isNull);
    final firstPurchase = first!;
    final event = await (database.select(database.syncOutbox)
          ..where((row) => row.operationId.equals(firstPurchase.purchaseRequestId)))
        .getSingle();
    expect(event.syncStatus, 'syncing');
    expect(event.operationId, firstPurchase.purchaseRequestId);
    expect(event.operationType, 'purchase_cosmetic');
  });

  test('foreground purchase can return to pending for idempotent retry', () async {
    final request = await queue.enqueueImmediateIfNew(
      userId: 'account-a',
      itemId: 'nebula_hat',
      category: 'hat',
    );
    expect(request, isNotNull);
    final savedRequest = request!;

    await queue.setOutboxStatus(
      requestId: savedRequest.purchaseRequestId,
      status: 'pending',
      error: 'network_timeout_after_server_commit',
    );

    final event = await (database.select(database.syncOutbox)
          ..where((row) => row.operationId.equals(savedRequest.purchaseRequestId)))
        .getSingle();
    expect(event.syncStatus, 'pending');
    expect(event.lastError, 'network_timeout_after_server_commit');
    expect(event.nextAttemptAt, isNull);
  });

}
