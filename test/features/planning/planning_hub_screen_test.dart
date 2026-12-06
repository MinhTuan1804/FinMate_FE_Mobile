import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:finmate/features/planning/domain/entities/budget_entity.dart';
import 'package:finmate/features/planning/domain/entities/savings_goal_entity.dart';
import 'package:finmate/features/planning/presentation/controllers/planning_controller.dart';
import 'package:finmate/features/planning/presentation/screens/planning_hub_screen.dart';
import 'package:finmate/features/recurring/domain/recurring_item.dart';
import 'package:finmate/features/recurring/presentation/controllers/recurring_items_controller.dart';
import 'package:finmate/features/finance_methods/domain/finance_method.dart';
import 'package:finmate/features/finance_methods/presentation/controllers/finance_methods_controller.dart';

SpendableEntity _spendable(String status, {int? safeToday, List<String> missing = const []}) => SpendableEntity.fromJson({
      'spentCents': 0,
      'goalSetAsideCents': 0,
      'goals': <dynamic>[],
      'safeTodayCents': safeToday,
      'safeTodayBasis': status,
      'safeSpend': {
        'status': status, 'missingGroups': missing, 'daysInMonth': 30, 'daysLeft': 1, 'daysToIncome': 1, 'binding': 'plan',
        if (safeToday != null) 'monthRemainingCents': 900000,
      },
    });

class _FakePlanning extends StateNotifier<AsyncValue<PlanningState>> implements PlanningController {
  _FakePlanning(super.state);

  @override
  Future<void> loadPlanningData({bool silent = false}) async {}

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeRecurring extends StateNotifier<AsyncValue<List<RecurringItemEntity>>> implements RecurringItemsController {
  _FakeRecurring(super.state);

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

BudgetEntity _budget({String? categoryId, String category = 'Tổng thể', int limit = 10000000, int spent = 0}) => BudgetEntity(
      id: 'b-$category',
      categoryId: categoryId,
      category: category,
      limitAmountCents: BigInt.from(limit),
      spentAmountCents: BigInt.from(spent),
      month: 11,
      year: 2026,
    );

Future<List<String>> _pump(
  WidgetTester tester, {
  required AsyncValue<PlanningState> planning,
  List<RecurringItemEntity> recurring = const [],
  SpendableEntity? spendable,
  Size size = const Size(360, 1400),
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final pushed = <String>[];
  final router = GoRouter(
    routes: [
      GoRoute(path: '/', builder: (_, __) => const PlanningHubScreen()),
      for (final p in ['/cost-setup', '/planning/goals', '/planning/budgets', '/planning/budgets/form', '/planning/recurring', '/planning/loans'])
        GoRoute(
          path: p,
          builder: (_, __) {
            pushed.add(p);
            return Scaffold(appBar: AppBar(), body: Text('route:$p'));
          },
        ),
    ],
  );
  await tester.pumpWidget(ProviderScope(
    overrides: [
      planningControllerProvider.overrideWith((ref) => _FakePlanning(planning)),
      spendableProvider.overrideWith((ref) async => spendable ?? _spendable('incomplete', missing: ['debt'])),
      recurringItemsControllerProvider.overrideWith((ref) => _FakeRecurring(AsyncValue.data(recurring))),
    ],
    child: MaterialApp.router(routerConfig: router),
  ));
  await tester.pumpAndSettle();
  return pushed;
}

void main() {
  group('PlanningHubScreen (G1)', () {
    testWidgets('có ngân sách tổng: hiện hạn mức theo ngày và đủ 4 trụ cột, không tràn ngang ở 360dp', (tester) async {
      await _pump(
        tester,
        planning: AsyncValue.data(PlanningState(
          overallBudget: _budget(limit: 22000000, spent: 18250000),
          categoryBudgets: const [],
          savingsGoals: const [],
          daysRemainingInMonth: 10,
        )),
      );

      expect(find.text('HẠN MỨC THEO NGÀY'), findsOneWidget);
      expect(find.text('Chi an toàn hôm nay'), findsOneWidget);
      expect(find.byKey(const ValueKey('hub-pillar-goals')), findsOneWidget);
      expect(find.byKey(const ValueKey('hub-pillar-budgets')), findsOneWidget);
      expect(find.byKey(const ValueKey('hub-pillar-recurring')), findsOneWidget);
      expect(find.byKey(const ValueKey('hub-pillar-loans')), findsOneWidget);
      // 83% đã dùng: cảnh báo sắp chạm ngưỡng, không hiện số liệu bịa cho khoản vay
      expect(find.text('Sắp chạm ngưỡng'), findsOneWidget);
    });

    const noBudget = AsyncValue.data(
        PlanningState(overallBudget: null, categoryBudgets: [], savingsGoals: [], daysRemainingInMonth: 10));

    // BR-SAFE-02: chi an toàn tính từ thu nhập, không cần ngân sách; màn này phải hiện đúng số của server như Trang chủ
    testWidgets('chưa có ngân sách tổng vẫn hiện chi an toàn của server; ngân sách chỉ là tùy chọn', (tester) async {
      final pushed = await _pump(tester, planning: noBudget, spendable: _spendable('plan', safeToday: 566666));

      expect(find.text('Chi an toàn hôm nay'), findsOneWidget);
      expect(find.textContaining('566.666 ₫'), findsOneWidget);
      expect(find.text('Còn lại của tháng: 900.000 ₫'), findsOneWidget);
      expect(find.textContaining('Đặt hạn mức tổng để biết mỗi ngày'), findsNothing);
      await tester.tap(find.byKey(const ValueKey('hub-create-total-budget')));
      await tester.pumpAndSettle();
      expect(pushed, contains('/planning/budgets/form'));
    });

    testWidgets('chưa khai đủ: cùng lời nhắc với Trang chủ, nút khai mở màn khai, không có số tiền', (tester) async {
      final pushed = await _pump(tester, planning: noBudget, spendable: _spendable('incomplete', missing: ['debt', 'saving']));

      expect(find.text('Trả lời 2 câu để biết hôm nay nên tiêu bao nhiêu: trả nợ, tiết kiệm'), findsOneWidget);
      expect(find.textContaining(' ₫'), findsOneWidget, reason: 'chỉ còn dòng "Đã góp 0 ₫" của trụ cột mục tiêu');
      await tester.tap(find.text('Trả lời ngay'));
      await tester.pumpAndSettle();
      expect(pushed, contains('/cost-setup'));
    });

    testWidgets('có ngân sách nhưng chưa khai đủ: cũng hiện lời nhắc thay vì "Chưa đủ dữ liệu"', (tester) async {
      await _pump(
        tester,
        planning: AsyncValue.data(PlanningState(
          overallBudget: _budget(limit: 1000000, spent: 100000),
          categoryBudgets: const [],
          savingsGoals: const [],
          daysRemainingInMonth: 10,
        )),
        spendable: _spendable('incomplete', missing: ['fixed']),
      );

      expect(find.text('Trả lời 1 câu để biết hôm nay nên tiêu bao nhiêu: chi cố định'), findsOneWidget);
      expect(find.text('Chưa đủ dữ liệu'), findsNothing);
    });

    // Flow 3: khoản lặp lại hệ thống phát hiện đang chờ khách xác nhận phải thấy được ngay ở thẻ, không cần vào màn định kỳ
    testWidgets('thẻ Chi phí định kỳ: huy hiệu đếm khoản chờ xác nhận; không có thì giữ huy hiệu số khoản', (tester) async {
      RecurringItemEntity item(String id, RecurringStatus status) => RecurringItemEntity(
            id: id,
            direction: RecurringDirection.outflow,
            name: 'Netflix $id',
            amountCents: BigInt.from(260000),
            cadence: RecurringCadence.monthly,
            nextDueDate: DateTime(2026, 12, 15),
            status: status,
          );
      const noBudget = AsyncValue.data(PlanningState(overallBudget: null, categoryBudgets: [], savingsGoals: [], daysRemainingInMonth: 10));

      await _pump(tester, planning: noBudget, recurring: [item('a', RecurringStatus.active), item('b', RecurringStatus.suggested), item('c', RecurringStatus.suggested)]);
      expect(find.text('2 chờ xác nhận'), findsOneWidget);
      expect(find.text('1 khoản'), findsNothing);

      await tester.pumpWidget(const SizedBox());
      await _pump(tester, planning: noBudget, recurring: [item('b', RecurringStatus.suggested)]);
      expect(find.text('1 chờ xác nhận'), findsOneWidget);
      expect(find.text('Có khoản chờ bạn xác nhận'), findsOneWidget);
      expect(find.text('Chưa có khoản định kỳ nào'), findsNothing);

      await tester.pumpWidget(const SizedBox());
      await _pump(tester, planning: noBudget, recurring: [item('a', RecurringStatus.active)]);
      expect(find.text('1 khoản'), findsOneWidget);
      expect(find.textContaining('chờ xác nhận'), findsNothing);
    });

    testWidgets('bấm từng trụ cột mở đúng màn', (tester) async {
      final pushed = await _pump(
        tester,
        planning: AsyncValue.data(PlanningState(
          overallBudget: _budget(limit: 1000000, spent: 100000),
          categoryBudgets: const [],
          savingsGoals: <SavingsGoalEntity>[],
          daysRemainingInMonth: 10,
        )),
      );

      for (final entry in {
        'hub-pillar-goals': '/planning/goals',
        'hub-pillar-budgets': '/planning/budgets',
        'hub-pillar-recurring': '/planning/recurring',
        'hub-pillar-loans': '/planning/loans',
      }.entries) {
        await tester.ensureVisible(find.byKey(ValueKey(entry.key)));
        await tester.tap(find.byKey(ValueKey(entry.key)));
        await tester.pumpAndSettle();
        expect(pushed.last, entry.value);
        await tester.pageBack();
        await tester.pumpAndSettle();
      }
    });

    testWidgets('lỗi tải: hiện thông điệp và nút Thử lại', (tester) async {
      await _pump(tester, planning: AsyncValue.error(Exception('boom'), StackTrace.empty));
      expect(find.text('Thử lại'), findsOneWidget);
    });
  });
}
