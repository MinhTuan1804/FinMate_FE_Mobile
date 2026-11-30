import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:finmate/features/analytics/domain/report_models.dart';
import 'package:finmate/features/analytics/presentation/reports_providers.dart';
import 'package:finmate/features/analytics/presentation/screens/analytics_screen.dart';
import 'package:finmate/features/analytics/presentation/widgets/cash_flow_card.dart';

Map<String, dynamic> _json({Map<String, dynamic>? cashFlow}) => {
      'totalSpentCents': 1000000,
      'totalIncomeCents': 3000000,
      'netCents': 2000000,
      'prevMonthSpentCents': 0,
      'transactionCount': 3,
      'cashFlow': cashFlow,
    };

void main() {
  test('monthly-summary đọc cashFlow; không có thì null', () {
    final s = MonthlySummary.fromJson(_json(cashFlow: {
      'netCents': -3000000,
      'loanOutflowCents': 5000000,
      'loanInflowCents': 0,
      'groupFundOutflowCents': 0,
      'groupFundInflowCents': 0,
      'transferOutflowCents': 0,
      'transferInflowCents': 0,
      'refundSurplusCents': 0,
      'reversalNetCents': 0,
    }));

    expect(s.cashFlow!.netCents, BigInt.from(-3000000));
    expect(s.cashFlow!.otherParts, [('Cho vay / trả nợ', BigInt.from(-5000000))]);
    expect(MonthlySummary.fromJson(_json()).cashFlow, isNull);
  });

  testWidgets('thẻ hiện số dư thay đổi âm và bấm thì giải thích phần vay nợ', (tester) async {
    final flow = CashFlow.fromJson({'netCents': -3000000, 'loanOutflowCents': 5000000});
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(body: CashFlowCard(cashFlow: flow, incomeCents: BigInt.from(3000000), spentCents: BigInt.from(1000000))),
    ));

    expect(find.textContaining('-3.000.000'), findsOneWidget);
    expect(find.textContaining('Thu nhập'), findsNothing);

    await tester.tap(find.byKey(const ValueKey('cash-flow-card')));
    await tester.pump();

    expect(find.text('Cho vay / trả nợ'), findsOneWidget);
    expect(find.textContaining('-5.000.000'), findsOneWidget);
  });

  group('Tỷ lệ tiết kiệm và tổng tiền vào / ra (BR-05, 06, 12)', () {
    test('period-summary đọc cashFlow, tổng vào / ra và savingRatePercent', () {
      final s = MonthlySummary.fromPeriodJson(_period(rate: 33.3));

      expect(s.cashFlow!.totalInflowCents, BigInt.from(3500000));
      expect(s.cashFlow!.totalOutflowCents, BigInt.from(1500000));
      expect(s.hasSavingRate, isTrue);
      expect(s.savingRatePercent, 33.3);
    });

    test('BE bản cũ không trả trường mới: null / không có, không thành 0', () {
      final month = MonthlySummary.fromJson(_json(cashFlow: {'netCents': 1}));
      final period = MonthlySummary.fromPeriodJson({'totalSpentCents': 1});

      expect(month.cashFlow!.totalInflowCents, isNull);
      expect(month.cashFlow!.totalOutflowCents, isNull);
      expect(month.hasSavingRate, isFalse);
      expect(period.cashFlow, isNull);
      expect(period.hasSavingRate, isFalse);
    });

    Future<void> pumpScreen(WidgetTester tester, MonthlySummary summary, {List<DateRange>? ranges, List<TimelineDaySummary> days = const []}) async {
      tester.view.physicalSize = const Size(360, 3000);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(ProviderScope(
        overrides: [
          monthlySummaryProvider.overrideWith((ref) async => summary),
          periodSummaryProvider.overrideWith((ref, range) async {
            ranges?.add(range);
            return summary;
          }),
          dailySpendingProvider.overrideWith((ref, range) async => days),
          categoryBreakdownProvider.overrideWith((ref) async => CategoryBreakdown.empty),
          forecastProvider.overrideWith((ref) async => Forecast.empty),
          spendingInsightsProvider.overrideWith((ref) async => const []),
        ],
        child: MaterialApp(
          // Phông Ahem của test rộng hơn phông thật (xem f1_f2_screens_test).
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context).copyWith(textScaler: const TextScaler.linear(0.6)),
            child: child!,
          ),
          home: const AnalyticsScreen(),
        ),
      ));
      await tester.pumpAndSettle();
    }

    testWidgets('mọi tab đều hiện tỷ lệ tiết kiệm và tổng tiền vào / ra', (tester) async {
      await pumpScreen(tester, MonthlySummary.fromPeriodJson(_period(rate: -12.5)));

      for (final tab in ['Ngày', 'Tuần', 'Tháng', 'Quý', 'Năm']) {
        await tester.tap(find.text(tab));
        await tester.pumpAndSettle();

        expect(find.text('Tỷ lệ tiết kiệm'), findsOneWidget, reason: tab);
        expect(find.text('-12,5%'), findsOneWidget, reason: tab);
        expect(find.text('Tổng tiền vào'), findsOneWidget, reason: tab);
        expect(find.text('3.500.000 ₫'), findsOneWidget, reason: tab);
        expect(find.text('Tổng tiền ra'), findsOneWidget, reason: tab);
        expect(find.text('1.500.000 ₫'), findsOneWidget, reason: tab);
        expect(tester.takeException(), isNull, reason: tab);
      }
    });

    testWidgets('không có thu (savingRatePercent null): hiện N/A', (tester) async {
      await pumpScreen(tester, MonthlySummary.fromPeriodJson(_period(rate: null)));

      expect(find.text('Tỷ lệ tiết kiệm'), findsOneWidget);
      expect(find.text('N/A'), findsOneWidget);
    });

    testWidgets('BE bản cũ: vẫn hiện số dư thay đổi, không hiện dòng mới, không bịa N/A hay 0', (tester) async {
      await pumpScreen(tester, MonthlySummary.fromJson(_json(cashFlow: {'netCents': 2000000})));

      expect(find.text('Số dư thay đổi'), findsOneWidget);
      for (final label in ['Tỷ lệ tiết kiệm', 'N/A', 'Tổng tiền vào', 'Tổng tiền ra']) {
        expect(find.text(label), findsNothing, reason: label);
      }
      expect(tester.takeException(), isNull);
    });

    testWidgets('tab Quý: hỏi đúng quý dương lịch hiện tại, so với quý trước, biểu đồ 3 cột tháng', (tester) async {
      final ranges = <DateRange>[];
      final now = DateTime.now();
      final first = quarterRange(now).$1;
      await pumpScreen(
        tester,
        MonthlySummary.fromPeriodJson(_period(rate: 10, spentChange: -5)),
        ranges: ranges,
        days: [TimelineDaySummary(date: first, totalSpentCents: BigInt.from(1000), totalIncomeCents: BigInt.zero, transactionCount: 1)],
      );

      await tester.tap(find.text('Quý'));
      await tester.pumpAndSettle();

      expect(ranges.last, quarterRange(now));
      expect(find.text('↓ 5% so với quý trước'), findsOneWidget);
      expect(find.text('Chu kỳ: Quý ${(first.month + 2) ~/ 3}, ${now.year}'), findsOneWidget);
      final bars = tester.widget<BarChart>(find.byType(BarChart)).data.barGroups;
      expect(bars.length, 3);
      expect(bars.first.barRods.single.toY, 1000);
    });

    test('quarterRange: bốn quý dương lịch, gồm cả ngày đầu và ngày cuối', () {
      for (final (month, from, to) in [
        (1, DateTime(2026, 1, 1), DateTime(2026, 3, 31, 23, 59, 59)),
        (3, DateTime(2026, 1, 1), DateTime(2026, 3, 31, 23, 59, 59)),
        (4, DateTime(2026, 4, 1), DateTime(2026, 6, 30, 23, 59, 59)),
        (9, DateTime(2026, 7, 1), DateTime(2026, 9, 30, 23, 59, 59)),
        (10, DateTime(2026, 10, 1), DateTime(2026, 12, 31, 23, 59, 59)),
        (12, DateTime(2026, 10, 1), DateTime(2026, 12, 31, 23, 59, 59)),
      ]) {
        expect(quarterRange(DateTime(2026, month, 15)), (from, to), reason: 'tháng $month');
      }
    });
  });
}

Map<String, dynamic> _period({double? rate, double? spentChange}) => {
      'totalSpentCents': 1000000,
      'totalIncomeCents': 3000000,
      'netCents': 2000000,
      'prevTotalSpentCents': 0,
      'transactionCount': 3,
      'spentChangePercent': spentChange,
      'savingRatePercent': rate,
      'cashFlow': {'netCents': 2000000, 'totalInflowCents': 3500000, 'totalOutflowCents': 1500000},
    };
