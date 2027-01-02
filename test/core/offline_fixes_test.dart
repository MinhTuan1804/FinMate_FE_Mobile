import 'dart:convert';
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:finmate/core/database/app_database.dart';
import 'package:finmate/core/database/pending_totals.dart';
import 'package:finmate/core/database/sync_service.dart';
import '../fixtures/fixture.dart';

void main() {
  late AppDatabase db;

  Future<void> queue(String id) => db.enqueueSync(SyncQueueCompanion.insert(
        clientRequestId: id,
        endpoint: '/api/v1/transactions',
        payload: jsonEncode({'financialAccountId': 'a', 'amountCents': 5000, 'transactionType': 'Debit'}),
        createdAt: DateTime.now(),
      ));

  setUp(() => db = AppDatabase.forTesting(NativeDatabase.memory()));
  tearDown(() => db.close());

  test('khoản vừa gửi vẫn được cộng tạm cho tới khi số của server được tải lại', () async {
    await queue('r1');
    final server = (fixtureData('transactions') as List)[2];
    await SyncService(db: db, apiClient: testApiClient(RouteAdapter((o) => respondJson({'success': true, 'data': server})))).processQueue();

    expect(await db.pendingSyncCount(), 0);
    Future<PendingTotals> totals() async => PendingTotals.from([...await db.settlingItems(), ...await db.getPendingSyncItems()], DateTime.now());
    expect((await totals()).balanceFor('a'), BigInt.from(-5000));

    await db.clearSettling((await db.lastSettlingId())!);
    expect((await totals()).balanceFor('a'), BigInt.zero);
  });

  test('khoản bị từ chối: giữ lý do, gửi lại đặt số lần thử về 0, xoá thì mất hẳn', () async {
    await queue('bad');
    final service = SyncService(
        db: db, apiClient: testApiClient(RouteAdapter((o) => respondJson({'success': false, 'error': {'code': 'ACCOUNT_NOT_FOUND', 'message': 'Ví không còn tồn tại'}}, status: 422))));
    for (var i = 0; i < SyncService.maxRetries; i++) {
      await service.processQueue();
    }

    final failed = (await db.failedItems()).single;
    expect(failed.item.clientRequestId, 'bad');
    expect(failed.error, 'Ví không còn tồn tại');

    await db.retryFailed('bad');
    expect((await db.getPendingSyncItems()).single.retryCount, 0);
    expect(await db.failedItems(), isEmpty);

    await db.discardQueued('bad');
    expect(await db.pendingSyncCount(), 0);
  });
}
