import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:finmate/core/database/app_database.dart';
import 'package:finmate/core/database/pending_totals.dart';
import 'package:finmate/core/database/sync_service.dart';

SyncQueueData _item(int id, Map<String, Object?> payload, {int retry = 0}) => SyncQueueData(
      id: id,
      clientRequestId: 'r$id',
      endpoint: '/api/v1/transactions',
      payload: jsonEncode(payload),
      createdAt: DateTime(2026, 12, 8, 10),
      retryCount: retry,
    );

Map<String, Object?> _tx(String type, int cents, DateTime at, {String account = 'cash'}) =>
    {'financialAccountId': account, 'amountCents': cents, 'transactionType': type, 'transactedAt': at.toUtc().toIso8601String()};

void main() {
  final now = DateTime(2026, 12, 8, 20);

  test('chi, thu, chuyển ví; tháng trước chỉ đổi số dư; mục bị server từ chối bỏ qua', () {
    final t = PendingTotals.from([
      _item(1, _tx('Debit', 15000, DateTime(2026, 12, 8, 9))),
      _item(2, _tx('Credit', 100000, DateTime(2026, 12, 1, 9), account: 'bank')),
      _item(3, _tx('Debit', 5000, DateTime(2026, 11, 30, 9))),
      _item(4, {'fromAccountId': 'bank', 'toAccountId': 'cash', 'amountCents': 30000}),
      _item(5, _tx('Debit', 999, now), retry: SyncService.maxRetries),
    ], now);

    expect(t.count, 4);
    expect(t.balanceFor('cash'), BigInt.from(-15000 - 5000 + 30000));
    expect(t.balanceFor('bank'), BigInt.from(100000 - 30000));
    expect(t.balanceFor(null), BigInt.from(80000)); // chuyển ví không đổi tổng
    expect(t.spentFor(null), BigInt.from(15000)); // khoản tháng 11 không tính chi tháng này
    expect(t.incomeFor('bank'), BigInt.from(100000));
    expect(t.todaySpent, BigInt.from(15000));
    expect(t.todayCount, 1);
    expect((jsonDecode(t.toWidgetJson()) as Map)['day'], '2026-12-08');
  });

  test('hàng đợi rỗng thì không cộng gì', () {
    final t = PendingTotals.from(const [], now);
    expect((t.count, t.balanceFor(null), t.todaySpent), (0, BigInt.zero, BigInt.zero));
  });
}
