import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:finmate/features/net_worth/data/net_worth_repository.dart';
import 'package:finmate/features/net_worth/domain/net_worth.dart';
import 'package:finmate/features/net_worth/presentation/screens/net_worth_screen.dart';

Map<String, dynamic> netWorthJson([Map<String, dynamic> changes = const {}]) => {
      'walletsCents': 58000000,
      'receivablesCents': 4000000,
      'totalAssetsCents': 62000000,
      'loanDebtCents': 3000000,
      'installmentDebtCents': 8000000,
      'totalLiabilitiesCents': 11000000,
      'netWorthCents': 51000000,
      'wallets': [
        {'id': 'w1', 'name': 'Ví chính', 'accountType': 'Cash', 'balanceCents': 60000000},
        {'id': 'w2', 'name': 'Thấu chi', 'accountType': 'Bank', 'balanceCents': -2000000},
      ],
      'receivables': [
        {'loanId': 'l1', 'title': 'Cho bạn mượn', 'counterparty': 'Nam', 'remainingCents': 4000000, 'dueDate': '2027-01-15'},
      ],
      'loanDebts': [
        {
          'loanId': 'l2', 'title': 'Vay chị', 'counterparty': 'Hoa', 'remainingCents': 3000000, 'dueDate': null,
          'counted': true, 'duplicateOfRecurringItemId': null,
        },
        {
          'loanId': 'l3', 'title': 'Vay mua máy', 'counterparty': 'Cửa hàng', 'remainingCents': 8000000, 'dueDate': null,
          'counted': false, 'duplicateOfRecurringItemId': 'r1',
        },
      ],
      'installmentDebts': [
        {
          'recurringItemId': 'r1', 'name': 'Trả góp máy', 'amountCents': 2000000, 'remainingPeriods': 4,
          'remainingCents': 8000000, 'status': 'paused',
        },
      ],
      'warnings': ['possible_duplicate_debt'],
      ...changes,
    };

final _emptyJson = netWorthJson({
  for (final k in [
    'walletsCents', 'receivablesCents', 'totalAssetsCents', 'loanDebtCents', 'installmentDebtCents',
    'totalLiabilitiesCents', 'netWorthCents',
  ])
    k: 0,
  for (final k in ['wallets', 'receivables', 'loanDebts', 'installmentDebts', 'warnings']) k: <dynamic>[],
});

const _excluded = 'Chưa tính: mục tiêu tiết kiệm';

void main() {
  Future<void> pump(WidgetTester tester, Future<NetWorthEntity> Function() load, {Size size = const Size(800, 2400)}) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [netWorthProvider.overrideWith((ref) => load())],
        child: const MaterialApp(home: NetWorthScreen()),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('hiện tài sản ròng, tổng tài sản, tổng nợ và từng khoản', (tester) async {
    await pump(tester, () async => NetWorthEntity.fromJson(netWorthJson()));

    expect(find.text('Số tiền thực sự của bạn sau khi trừ nợ'), findsOneWidget);
    expect(find.text('51.000.000 ₫'), findsOneWidget);
    expect(find.text('62.000.000 ₫'), findsOneWidget);
    expect(find.text('11.000.000 ₫'), findsOneWidget);
    for (final name in ['Ví chính', 'Thấu chi', 'Cho bạn mượn', 'Vay chị', 'Vay mua máy', 'Trả góp máy']) {
      expect(find.text(name), findsOneWidget, reason: name);
    }
    expect(find.text('-2.000.000 ₫'), findsOneWidget);
    expect(find.textContaining('Còn 4 kỳ × 2.000.000 ₫'), findsOneWidget);
    expect(find.textContaining('Tạm dừng'), findsOneWidget);
    expect(find.textContaining('Hạn 15/01/2027'), findsOneWidget);
    expect(find.textContaining(_excluded), findsOneWidget);
  });

  testWidgets('khoản nợ ghi hai lần: có cảnh báo và đánh dấu đúng khoản không được cộng', (tester) async {
    await pump(tester, () async => NetWorthEntity.fromJson(netWorthJson()));

    expect(find.byKey(const ValueKey('net-worth-duplicate-warning')), findsOneWidget);
    expect(find.text('Không cộng vào tổng nợ: trùng với trả góp "Trả góp máy"'), findsOneWidget);
    expect(
      find.descendant(of: find.byKey(const ValueKey('loan-debt-l3')), matching: find.textContaining('Không cộng')),
      findsOneWidget,
    );
    expect(
      find.descendant(of: find.byKey(const ValueKey('loan-debt-l2')), matching: find.textContaining('Không cộng')),
      findsNothing,
    );
  });

  testWidgets('không có cảnh báo thì không hiện thẻ cảnh báo; tài sản ròng âm hiện dấu trừ', (tester) async {
    await pump(tester, () async => NetWorthEntity.fromJson(netWorthJson({'netWorthCents': -5000000, 'warnings': <String>[]})));

    expect(find.byKey(const ValueKey('net-worth-duplicate-warning')), findsNothing);
    expect(find.text('-5.000.000 ₫'), findsOneWidget);
  });

  testWidgets('chưa có dữ liệu: nói rõ và vẫn nêu phần chưa tính', (tester) async {
    await pump(tester, () async => NetWorthEntity.fromJson(_emptyJson));

    expect(find.textContaining('Chưa có gì để tính'), findsOneWidget);
    expect(find.textContaining(_excluded), findsOneWidget);
    expect(find.text('TÀI SẢN RÒNG'), findsNothing);
  });

  testWidgets('đang tải thì hiện vòng quay, không hiện số', (tester) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [netWorthProvider.overrideWith((ref) => Completer<NetWorthEntity>().future)],
        child: const MaterialApp(home: NetWorthScreen()),
      ),
    );
    await tester.pump();

    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    expect(find.textContaining('₫'), findsNothing);
  });

  testWidgets('lỗi tải: hiện lý do và Thử lại tải lại được', (tester) async {
    var calls = 0;
    await pump(tester, () async {
      calls++;
      if (calls == 1) throw Exception('Không có kết nối mạng');
      return NetWorthEntity.fromJson(netWorthJson());
    });

    expect(find.text('Không có kết nối mạng'), findsOneWidget);
    await tester.tap(find.text('Thử lại'));
    await tester.pumpAndSettle();

    expect(find.text('51.000.000 ₫'), findsOneWidget);
  });

  // Thấy trên điện thoại 30/11/2026: số tiền đứng giữa thẻ thay vì sát lề phải.
  testWidgets('số tiền của từng dòng canh sát lề phải của thẻ', (tester) async {
    // màn đủ rộng để số tiền ngắn hơn nửa hàng (font thử nghiệm rất rộng, màn hẹp sẽ che mất lỗi)
    await pump(tester, () async => NetWorthEntity.fromJson(netWorthJson()), size: const Size(800, 2400));

    final amount = find.descendant(of: find.byKey(const ValueKey('loan-debt-l2')), matching: find.textContaining('₫'));
    // lề danh sách 16, lề trong thẻ 16
    expect(tester.getTopRight(amount.first).dx, closeTo(800 - 32, 2));
  });

  testWidgets('màn hẹp 320 không tràn chữ', (tester) async {
    final big = netWorthJson({'netWorthCents': -999999999999, 'totalAssetsCents': 999999999999});
    (big['wallets'] as List).add({'id': 'w3', 'name': 'Tên ví rất dài ' * 6, 'accountType': 'Bank', 'balanceCents': 999999999999});

    await pump(tester, () async => NetWorthEntity.fromJson(big), size: const Size(320, 3200));

    expect(tester.takeException(), isNull);
  });
}
