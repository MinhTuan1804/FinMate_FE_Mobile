import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:finmate/core/native/widget_refresh_bridge.dart';
import 'package:finmate/features/auth/presentation/controllers/auth_controller.dart';
import 'package:finmate/features/finance_methods/presentation/controllers/finance_methods_controller.dart';
import 'package:finmate/features/planning/data/planning_repository.dart';
import 'package:finmate/features/planning/domain/entities/budget_entity.dart';
import 'package:finmate/features/planning/domain/entities/savings_goal_entity.dart';

class PlanningState {
  /// Ngân sách tổng của tháng; null nếu người dùng chưa đặt
  final BudgetEntity? overallBudget;
  final List<BudgetEntity> categoryBudgets;
  final List<SavingsGoalEntity> savingsGoals;
  final int daysRemainingInMonth;

  const PlanningState({
    required this.overallBudget,
    required this.categoryBudgets,
    required this.savingsGoals,
    required this.daysRemainingInMonth,
  });
}

/// Tạo lại (và tải lại) khi đổi người dùng; chưa đăng nhập thì không gọi API
final planningControllerProvider = StateNotifierProvider<PlanningController, AsyncValue<PlanningState>>((ref) {
  final signedIn = ref.watch(currentUserIdProvider) != null;
  return PlanningController(
    repository: ref.watch(planningRepositoryProvider),
    enabled: signedIn,
    // Ngân sách/mục tiêu đổi thì "Chi an toàn hôm nay" của server (Trang chủ, widget) đổi theo.
    onChanged: () => ref.invalidate(spendableProvider),
  );
});

/// "Chi an toàn hôm nay": CHỈ số của server (cùng nguồn với Trang chủ và widget). Null = server không đưa số; máy không tự tính lại (BR-SAFE-02).
BigInt? effectiveDailySafeLimit(WidgetRef ref) {
  final server = ref.watch(spendableProvider).valueOrNull?.safeTodayCents;
  return server != null && server < BigInt.zero ? BigInt.zero : server;
}

class PlanningController extends StateNotifier<AsyncValue<PlanningState>> {
  final PlanningRepository repository;
  final void Function()? onChanged;

  PlanningController({required this.repository, this.onChanged, bool enabled = true})
      : super(const AsyncValue.loading()) {
    if (enabled) {
      loadPlanningData();
    } else {
      state = AsyncValue.data(const PlanningState(overallBudget: null, categoryBudgets: [], savingsGoals: [], daysRemainingInMonth: 1));
    }
  }

  int _calculateDaysRemaining() {
    final now = DateTime.now();
    final lastDayOfMonth = DateTime(now.year, now.month + 1, 0).day;
    // Tính cả hôm nay, giống server (SpendableCalculator, SafeToday): ngày 27/30 còn 4 ngày chứ không phải 3.
    return lastDayOfMonth - now.day + 1;
  }

  /// Lỗi của lần tải ngầm gần nhất (null nếu thành công), để màn đang kéo làm mới báo cho người dùng.
  Object? reloadError;

  /// [silent]: giữ nguyên dữ liệu đang hiển thị trong lúc tải lại (dùng sau khi tạo/sửa)
  Future<void> loadPlanningData({bool silent = false}) async {
    reloadError = null;
    if (!silent) state = const AsyncValue.loading();
    try {
      final now = DateTime.now();
      final budgets = await repository.getBudgets(month: now.month, year: now.year);
      final goals = await repository.getGoals();
      if (!mounted) return;
      state = AsyncValue.data(
        PlanningState(
          overallBudget: budgets.total,
          categoryBudgets: budgets.categories,
          savingsGoals: goals,
          daysRemainingInMonth: _calculateDaysRemaining(),
        ),
      );
      // await (không fire-and-forget nữa) — cùng lý do với accounts_controller.dart's load().
      onChanged?.call();
      await syncAllWidgets();
    } catch (e, st) {
      reloadError = e;
      // Tải lại ngầm hỏng thì giữ số đang có: lệnh ghi vừa rồi đã thành công, không đè màn bằng lỗi.
      if (mounted && !(silent && state.hasValue)) state = AsyncValue.error(e, st);
    }
  }

  /// Tạo ngân sách (categoryId null = ngân sách tổng) hoặc sửa hạn mức nếu đã tồn tại. Lỗi được ném lại.
  Future<void> createOrUpdateBudget({String? categoryId, required BigInt limitAmountCents}) async {
    final current = state.valueOrNull;
    final existing = categoryId == null
        ? current?.overallBudget
        : current?.categoryBudgets.where((b) => b.categoryId == categoryId).firstOrNull;

    if (existing != null) {
      await repository.updateBudgetLimit(existing.id, limitAmountCents);
    } else {
      await repository.createBudget(categoryId: categoryId, limitCents: limitAmountCents);
    }
    await loadPlanningData(silent: true);
  }

  /// Trả id mục tiêu vừa tạo (có thể null)
  Future<String?> createSavingsGoal({
    required String title,
    required BigInt targetAmountCents,
    DateTime? targetDate,
    bool isDraft = false,
    String? marketTopic,
  }) async {
    final id = await repository.createGoal(
      name: title,
      targetCents: targetAmountCents,
      deadline: targetDate,
      isDraft: isDraft,
      marketTopic: marketTopic,
    );
    await loadPlanningData(silent: true);
    return id;
  }

  Future<void> cancelSavingsGoal(String goalId) async {
    await repository.cancelGoal(goalId);
    await loadPlanningData(silent: true);
  }

  Future<SavingsGoalEntity> contributeToGoal(String goalId, BigInt amountCents) async {
    final result = await repository.contribute(goalId, amountCents);
    await loadPlanningData(silent: true);
    return result;
  }

  /// Xoá một ngân sách (theo hạng mục hoặc ngân sách tổng)
  Future<void> deleteBudget(String id) async {
    await repository.deleteBudget(id);
    await loadPlanningData(silent: true);
  }

  /// Chuyển một phần hạn mức từ ngân sách này sang ngân sách khác
  Future<void> transferBudgetLimit({required String fromBudgetId, required String toBudgetId, required BigInt amountCents}) async {
    await repository.transferBudgetLimit(fromBudgetId: fromBudgetId, toBudgetId: toBudgetId, amountCents: amountCents);
    await loadPlanningData(silent: true);
  }

  /// Sửa tên/hạn mức/hạn chót của mục tiêu
  Future<void> updateGoal({
    required String id,
    required String name,
    required BigInt targetCents,
    DateTime? deadline,
    String? marketTopic,
  }) async {
    await repository.updateGoal(id: id, name: name, targetCents: targetCents, deadline: deadline, marketTopic: marketTopic);
    await loadPlanningData(silent: true);
  }

  /// Kích hoạt một bản nháp thành mục tiêu đang chạy.
  Future<void> activateGoal(String id) async {
    await repository.activateGoal(id);
    await loadPlanningData(silent: true);
  }

  /// Hủy một mục tiêu đang theo đuổi
  Future<void> cancelGoal(String id) async {
    await repository.cancelGoal(id);
    await loadPlanningData(silent: true);
  }

  /// Xem tiến độ chi tiết của một mục tiêu — không ảnh hưởng state đang hiển thị
  Future<GoalProgressEntity> getGoalProgress(String id) => repository.getGoalProgress(id);

  /// Xem trước tính khả thi cho một mục tiêu CHƯA tạo — không ảnh hưởng state đang hiển thị
  Future<GoalFeasibilityEntity?> previewFeasibility({required BigInt targetCents, BigInt? savedCents, required DateTime deadline}) =>
      repository.previewFeasibility(targetCents: targetCents, savedCents: savedCents, deadline: deadline);
}
