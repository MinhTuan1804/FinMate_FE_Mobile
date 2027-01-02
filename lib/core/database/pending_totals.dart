import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:finmate/core/database/app_database.dart';
import 'package:finmate/core/database/sync_service.dart';

/// Phần tiền của các giao dịch ghi ở máy CHƯA lên server, để trang chủ và widget cộng tạm vào số server (vốn chưa gồm chúng).
/// Không sửa số đã lưu: đồng bộ xong hàng đợi rỗng thì phần cộng thêm tự về 0.
class PendingTotals {
  final int count;
  final int todayCount;
  final BigInt todaySpent;
  /// Theo id ví: thay đổi số dư, thu và chi trong tháng này
  final Map<String, BigInt> balance, income, spent;
  /// Các khoản chờ gửi cho widget 4×4, mới nhất trước
  final List<Map<String, Object?>> recent;
  final DateTime asOf;

  const PendingTotals._(this.count, this.todayCount, this.todaySpent, this.balance, this.income, this.spent, this.recent, this.asOf);

  static PendingTotals empty() => PendingTotals.from(const [], DateTime.now());

  factory PendingTotals.from(List<SyncQueueData> items, DateTime now) {
    var count = 0, todayCount = 0;
    var todaySpent = BigInt.zero;
    final balance = <String, BigInt>{}, income = <String, BigInt>{}, spent = <String, BigInt>{};
    final recent = <Map<String, Object?>>[];
    void add(Map<String, BigInt> map, String key, BigInt value) => map[key] = (map[key] ?? BigInt.zero) + value;

    for (final item in items) {
      if (item.retryCount >= SyncService.maxRetries) continue; // server đã từ chối: sẽ không vào số dư
      final Map<String, dynamic> p;
      try {
        p = jsonDecode(item.payload) as Map<String, dynamic>;
      } catch (_) {
        continue;
      }
      final cents = p['amountCents'];
      if (cents is! int) continue;
      final amount = BigInt.from(cents);
      count++;
      final from = p['fromAccountId'] as String?, to = p['toAccountId'] as String?;
      if (from != null && to != null) {
        add(balance, from, -amount); // chuyển nội bộ: không phải thu hay chi
        add(balance, to, amount);
        continue;
      }
      final account = p['financialAccountId'] as String?;
      if (account == null) continue;
      final isIncome = p['transactionType'] == 'Credit';
      final at = (DateTime.tryParse('${p['transactedAt']}') ?? item.createdAt).toLocal();
      final today = at.year == now.year && at.month == now.month && at.day == now.day;
      add(balance, account, isIncome ? amount : -amount);
      if (at.year == now.year && at.month == now.month) add(isIncome ? income : spent, account, amount);
      if (today) {
        todayCount++;
        if (!isIncome) todaySpent += amount;
      }
      final text = (p['description'] ?? p['merchantName']) as String?;
      recent.insert(0, {
        'description': text == null || text.isEmpty ? 'Giao dịch' : text,
        'accountId': account,
        'timeMillis': at.millisecondsSinceEpoch,
        'amountCents': cents,
        'isIncome': isIncome,
      });
    }
    return PendingTotals._(count, todayCount, todaySpent, balance, income, spent, recent.take(3).toList(), now);
  }

  static BigInt _of(Map<String, BigInt> map, String? accountId) =>
      accountId == null ? map.values.fold(BigInt.zero, (a, b) => a + b) : map[accountId] ?? BigInt.zero;

  /// [accountId] null = tất cả ví
  BigInt balanceFor(String? accountId) => _of(balance, accountId);
  BigInt incomeFor(String? accountId) => _of(income, accountId);
  BigInt spentFor(String? accountId) => _of(spent, accountId);

  /// Gửi cho widget Android (PendingOverlay.kt đọc đúng các tên này)
  String toWidgetJson() {
    String two(int n) => n.toString().padLeft(2, '0');
    Map<String, int> ints(Map<String, BigInt> m) => {for (final e in m.entries) e.key: e.value.toInt()};
    return jsonEncode({
      'count': count,
      'month': '${asOf.year}-${two(asOf.month)}',
      'day': '${asOf.year}-${two(asOf.month)}-${two(asOf.day)}',
      'todayCount': todayCount,
      'todaySpentCents': todaySpent.toInt(),
      'balance': ints(balance),
      'income': ints(income),
      'spent': ints(spent),
      'recent': recent,
    });
  }
}

/// Làm mới ở `refreshDerivedData` (sau mỗi lần ghi giao dịch hoặc đồng bộ) và khi vòng đồng bộ thấy hàng đợi đổi.
/// Không dùng luồng watch của drift vì nó để lại timer sau khi widget huỷ.
final FutureProvider<PendingTotals> pendingTotalsProvider = FutureProvider<PendingTotals>(
  (ref) async {
    final db = ref.watch(databaseProvider);
    return PendingTotals.from([...await db.settlingItems(), ...await db.getPendingSyncItems()], DateTime.now());
  },
);
