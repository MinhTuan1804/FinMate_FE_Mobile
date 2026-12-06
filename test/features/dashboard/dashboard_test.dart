import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:finmate/features/accounts/domain/financial_account.dart';
import 'package:finmate/features/accounts/presentation/controllers/accounts_controller.dart';
import 'package:finmate/features/analytics/domain/report_models.dart';
import 'package:finmate/features/analytics/presentation/reports_providers.dart';
import 'package:finmate/features/auth/domain/entities/user_profile.dart';
import 'package:finmate/features/auth/presentation/controllers/auth_controller.dart';
import 'package:finmate/features/dashboard/presentation/screens/home_screen.dart';
import 'package:finmate/core/theme/glass/glass_colors.dart';
import 'package:finmate/features/finance_methods/domain/finance_method.dart';
import 'package:finmate/features/finance_methods/presentation/controllers/finance_methods_controller.dart';
import 'package:finmate/features/planning/presentation/controllers/planning_controller.dart';
import 'package:finmate/features/transactions/domain/entities/transaction_entity.dart';
import 'package:finmate/features/transactions/presentation/controllers/transaction_controller.dart';

class MockAuthController extends StateNotifier<AsyncValue<UserProfile?>>
    implements AuthController {
  MockAuthController(super.state);

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class MockTransactionController
    extends StateNotifier<AsyncValue<List<TransactionEntity>>>
    implements TransactionController {
  MockTransactionController(super.state);

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class MockPlanningController extends StateNotifier<AsyncValue<PlanningState>> implements PlanningController {
  MockPlanningController(super.state);

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class MockAccountsController extends StateNotifier<AsyncValue<List<FinancialAccount>>>
    implements AccountsController {
  MockAccountsController(super.state);

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

final _accounts = [
  FinancialAccount(id: 'a1', type: AccountType.bank, name: 'Vietcombank', balanceCents: BigInt.from(30955000)),
  FinancialAccount(id: 'a2', type: AccountType.cash, name: 'Ví tiền mặt', balanceCents: BigInt.from(4000000)),
];

final _summary = MonthlySummary(
  totalSpentCents: BigInt.from(45000),
  totalIncomeCents: BigInt.from(20000000),
  netCents: BigInt.from(19955000),
  prevMonthSpentCents: BigInt.zero,
  transactionCount: 3,
  changePercent: null,
);

void main() {
  final mockUser = UserProfile(
    id: 'usr-1',
    email: 'alex@finmate.com',
    displayName: 'Alex Rivers',
    isEmailVerified: true,
    notificationPrefs: NotificationPrefs.defaultPrefs(),
    createdAt: DateTime.now(),
  );

  Future<void> pumpHome(
    WidgetTester tester, {
    List<FinancialAccount>? accounts,
    Future<MonthlySummary> Function()? summary,
    SpendableEntity? spendable,
    PlanningState? planning,
    GoRouter? router,
  }) async {
    tester.view.physicalSize = const Size(800, 2400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          if (spendable != null) spendableProvider.overrideWith((ref) async => spendable),
          if (planning != null) planningControllerProvider.overrideWith((ref) => MockPlanningController(AsyncValue.data(planning))),
          authControllerProvider.overrideWith((ref) => MockAuthController(AsyncValue.data(mockUser))),
          transactionControllerProvider.overrideWith((ref) => MockTransactionController(const AsyncValue.data([]))),
          accountsControllerProvider.overrideWith((ref) => MockAccountsController(AsyncValue.data(accounts ?? _accounts))),
          monthlySummaryProvider.overrideWith((ref) => (summary ?? () async => _summary)()),
        ],
        child: router == null ? const MaterialApp(home: HomeScreen()) : MaterialApp.router(routerConfig: router),
      ),
    );
    await tester.pumpAndSettle();
  }

  SpendableEntity safeSpendable(String status, {int? today, Map<String, dynamic> safe = const {}, String? goalMode}) => SpendableEntity.fromJson({
        'goalMode': goalMode,
        'incomeCents': null,
        'spentCents': 0,
        'goalSetAsideCents': 0,
        'spendableCents': null,
        'spentTodayCents': 0,
        'safeTodayCents': today,
        'safeTodayBasis': status,
        'goals': <dynamic>[],
        'safeSpend': {
          'status': status,
          'missingGroups': <String>[],
          'daysInMonth': 30,
          'daysLeft': 2,
          'daysToIncome': 2,
          'binding': 'plan',
          ...safe,
        },
      });

  group('Chi an toàn theo BR-SAFE', () {
    // BR-SAFE-27: số của một ngày không gồm phần dồn cả tháng; phần đó là một dòng riêng
    testWidgets('hiện riêng "Còn lại của tháng" của server; hết hoặc âm thì không hiện', (tester) async {
      await pumpHome(tester, spendable: safeSpendable('plan', today: 333333, safe: {'monthRemainingCents': 3872000}));
      expect(find.text('Còn lại của tháng: 3.872.000 ₫'), findsOneWidget);
      expect(find.text('333.333 ₫'), findsOneWidget);

      await tester.pumpWidget(const SizedBox());
      await pumpHome(tester, spendable: safeSpendable('plan', today: -5000, safe: {'monthRemainingCents': -5000}));
      expect(find.textContaining('Còn lại của tháng'), findsNothing);
    });

    testWidgets('có số thì hiện số và nút xem cách tính; ghi rõ khi bị ngân sách hoặc số dư chặn', (tester) async {
      await pumpHome(tester, spendable: safeSpendable('plan', today: 566666));
      expect(find.text('566.666 ₫'), findsOneWidget);
      expect(find.text('Xem cách tính'), findsOneWidget);
      expect(find.text('Theo ngân sách bạn đặt'), findsNothing);

      await tester.pumpWidget(const SizedBox());
      await pumpHome(tester, spendable: safeSpendable('plan', today: 150000, safe: {'limitedByBudget': true, 'binding': 'cash'}));
      expect(find.text('Theo ngân sách bạn đặt'), findsOneWidget);
      expect(find.text('Đang giới hạn theo số dư'), findsOneWidget);

      await tester.tap(find.text('Xem cách tính'));
      await tester.pumpAndSettle();
      expect(find.text('Cách tính chi an toàn'), findsOneWidget);
    });

    // Flow 3: đã chọn cách quản lý mà chưa áp dụng hạn mức thì trang chủ nhắc mở kế hoạch tháng
    testWidgets('đã chọn cách quản lý nhưng chưa có hạn mức nào: nhắc xem kế hoạch tháng, bấm mở màn kế hoạch', (tester) async {
      const empty = PlanningState(overallBudget: null, categoryBudgets: [], savingsGoals: [], daysRemainingInMonth: 10);
      final router = GoRouter(routes: [
        GoRoute(path: '/', builder: (_, __) => const HomeScreen()),
        GoRoute(path: '/finance-methods/plan', builder: (_, __) => const Text('plan-screen')),
      ]);
      await pumpHome(tester, router: router, planning: empty, spendable: safeSpendable('plan', today: 566666, goalMode: 'reserve_first'));

      expect(find.byKey(const ValueKey('safe-spend-apply-plan')), findsOneWidget);
      expect(find.text('566.666 ₫'), findsOneWidget);

      await tester.tap(find.text('Xem kế hoạch tháng'));
      await tester.pumpAndSettle();
      expect(find.text('plan-screen'), findsOneWidget);
    });

    testWidgets('không nhắc khi chưa chọn cách quản lý, đã có hạn mức, hoặc chưa có số chi an toàn', (tester) async {
      const empty = PlanningState(overallBudget: null, categoryBudgets: [], savingsGoals: [], daysRemainingInMonth: 10);
      await pumpHome(tester, planning: empty, spendable: safeSpendable('plan', today: 566666));
      expect(find.byKey(const ValueKey('safe-spend-apply-plan')), findsNothing, reason: 'chưa chọn cách quản lý');

      await tester.pumpWidget(const SizedBox());
      await pumpHome(tester, planning: empty, spendable: safeSpendable('incomplete', goalMode: 'reserve_first', safe: {'missingGroups': ['debt']}));
      expect(find.byKey(const ValueKey('safe-spend-apply-plan')), findsNothing, reason: 'chưa có số: [of] nói việc cần làm trước');
    });

    testWidgets('chưa khai đủ thì không hiện số tiền nào, nêu nhóm còn thiếu và nút khai', (tester) async {
      await pumpHome(tester, spendable: safeSpendable('incomplete', safe: {'missingGroups': ['debt', 'saving']}));

      expect(find.text('Trả lời 2 câu để biết hôm nay nên tiêu bao nhiêu: trả nợ, tiết kiệm'), findsOneWidget);
      // Phải nhìn ra là nút bấm, không phải chữ thường
      expect(find.widgetWithText(OutlinedButton, 'Trả lời ngay'), findsOneWidget);
      // Chữ link đủ đậm trên nền sáng (xanh trời nhạt khó đọc)
      expect(tester.widget<Text>(find.text('Xem tài sản ròng')).style?.color, GlassColors.slateAnchor);
      // Người dùng không hiểu từ "tài sản ròng": giải nghĩa ngay cạnh link
      expect(find.text('Số tiền thực sự của bạn sau khi trừ nợ'), findsOneWidget);
      expect(
        find.descendant(of: find.byKey(const ValueKey('safe-spend-card')), matching: find.textContaining('₫')),
        findsNothing,
      );
    });

    testWidgets('thiếu tiền hoặc chưa có thu nhập thì nói đúng việc cần làm', (tester) async {
      await pumpHome(tester, spendable: safeSpendable('shortfall', safe: {'freeCents': -3000000}));
      expect(find.text('Tháng này thiếu 3.000.000 ₫ cho các khoản bắt buộc và tiết kiệm'), findsOneWidget);

      await tester.pumpWidget(const SizedBox());
      await pumpHome(tester, spendable: safeSpendable('no_income'));
      expect(find.text('Khai thu nhập để biết mức chi an toàn'), findsOneWidget);
      expect(find.textContaining('Đã chi hôm nay'), findsNothing);
    });
  });

  group('HomeScreen & Dashboard Tests', () {
    testWidgets('hiển thị chào người dùng, các lối tắt và không còn linh vật', (tester) async {
      await pumpHome(tester);

      expect(find.text('Alex Rivers'), findsOneWidget);
      expect(find.text('TỔNG TÀI SẢN KHẢ DỤNG'), findsOneWidget);
      expect(find.text('Finny'), findsNothing);
      expect(find.textContaining('Hỏi FinMate'), findsOneWidget);
      expect(find.text('Ghi chép'), findsOneWidget);
      // Lối tắt: Nhóm tài chính / Dự báo / Hỗ trợ; Kế hoạch chỉ còn ở thanh điều hướng dưới (không lặp lại).
      expect(find.text('Nhóm tài chính'), findsOneWidget);
      expect(find.text('Dự báo'), findsOneWidget);
      expect(find.text('Hỗ trợ'), findsOneWidget);
      expect(find.text('Kế hoạch'), findsOneWidget);
      expect(find.text('Báo cáo'), findsNothing);
      expect(find.text('Lịch sử'), findsNothing);
    });

    testWidgets('chạm thẻ tổng tài sản hoặc "Xem tài sản ròng" mở màn tài sản ròng', (tester) async {
      final router = GoRouter(routes: [
        GoRoute(path: '/', builder: (_, __) => const HomeScreen()),
        GoRoute(path: '/net-worth', builder: (_, __) => const Scaffold(body: Text('màn tài sản ròng'))),
      ]);
      await pumpHome(tester, router: router);

      for (final target in ['TỔNG TÀI SẢN KHẢ DỤNG', '34.955.000 ₫', 'Xem tài sản ròng']) {
        await tester.tap(find.text(target));
        await tester.pumpAndSettle();
        expect(find.text('màn tài sản ròng'), findsOneWidget, reason: target);
        router.pop();
        await tester.pumpAndSettle();
      }
    });

    testWidgets('số dư = tổng số dư các tài khoản; thu/chi tháng lấy từ báo cáo (không số giả)', (tester) async {
      await pumpHome(tester);

      expect(find.text('34.955.000 ₫'), findsOneWidget);
      expect(find.text('+20.000.000 ₫'), findsOneWidget);
      expect(find.text('-45.000 ₫'), findsOneWidget);
      expect(find.textContaining('24.500.000'), findsNothing);
      expect(find.textContaining('18.500.000'), findsNothing);
    });

    testWidgets('chưa có tài khoản: số dư 0 kèm gợi ý tạo ví', (tester) async {
      await pumpHome(tester, accounts: const []);

      expect(find.text('0 ₫'), findsWidgets);
      expect(find.textContaining('chưa có tài khoản'), findsOneWidget);
    });

    testWidgets('lỗi tải báo cáo: không hiện số giả, có nút Thử lại', (tester) async {
      await pumpHome(tester, summary: () async => throw Exception('Không có kết nối mạng'));

      expect(find.text('Thử lại'), findsOneWidget);
      expect(find.text('+20.000.000 ₫'), findsNothing);
      expect(find.textContaining('18.500.000'), findsNothing);
    });

    testWidgets('danh sách giao dịch trống hiện chữ "Chưa có giao dịch nào" (không nói "hôm nay")', (tester) async {
      await pumpHome(tester);

      expect(find.textContaining('Chưa có giao dịch nào'), findsOneWidget);
      expect(find.textContaining('hôm nay'), findsNothing);
    });
  });
}
