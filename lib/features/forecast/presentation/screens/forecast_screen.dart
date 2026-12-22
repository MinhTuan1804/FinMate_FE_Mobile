import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:finmate/features/accounts/data/data_coverage_repository.dart';
import 'package:finmate/features/accounts/domain/data_coverage.dart';
import 'package:finmate/features/accounts/presentation/widgets/data_coverage_banner.dart';
import 'package:finmate/core/format/money.dart';
import 'package:finmate/core/network/api_exceptions.dart';
import 'package:finmate/core/theme/glass/glass_colors.dart';
import 'package:finmate/core/theme/glass/glass_radius.dart';
import 'package:finmate/core/theme/glass/glass_typography.dart';
import 'package:finmate/features/forecast/data/forecast_repository.dart';
import 'package:finmate/features/forecast/domain/forecast.dart';
import 'package:finmate/features/forecast/presentation/controllers/forecast_controller.dart';
import 'package:finmate/features/planning/presentation/controllers/planning_controller.dart';
import 'package:finmate/features/recurring/domain/recurring_item.dart';
import 'package:finmate/core/widgets/async_action_builder.dart';
import 'package:finmate/shared/widgets/glass/glass_app_bar.dart';
import 'package:finmate/shared/widgets/glass/glass_background.dart';
import 'package:finmate/shared/widgets/glass/glass_buttons.dart';
import 'package:finmate/shared/widgets/glass/glass_card.dart';
import 'package:finmate/shared/widgets/glass/glass_dialog.dart';
import 'package:finmate/shared/widgets/glass/glass_error_snackbar.dart';
import 'package:finmate/shared/widgets/glass/glass_text_field.dart';

final _dayFormat = DateFormat('dd/MM');

String _confidenceLabel(String value) => switch (value) {
  'normal' => 'Bình thường',
  'low' => 'Thấp (chưa đủ dữ liệu)',
  _ => value,
};

String _basisLabel(String value) => switch (value) {
  'history' => 'Lịch sử chi tiêu',
  'budget' => 'Ngân sách đã đặt',
  'average' => 'Trung bình chi tiêu',
  'survey' => 'Mức chi bạn khai trong khảo sát (tham khảo)',
  'none' => 'Chưa có dữ liệu',
  _ => value,
};

String _periodBasisLabel(String value) => switch (value) {
  'next_income' => 'Tới kỳ lương kế tiếp',
  'month_end' => 'Tới cuối tháng',
  _ => value,
};

String _budgetStatusLabel(String value) => switch (value) {
  'ok' => 'Trong hạn mức',
  'at_risk' => 'Có thể vượt',
  'over' => 'Đã vượt hạn mức',
  _ => value,
};

Color _budgetStatusColor(String value) => switch (value) {
  'over' => GlassColors.danger,
  'at_risk' => GlassColors.warning,
  _ => GlassColors.success,
};

String _budgetBasisLabel(String value) => switch (value) {
  'pace' => 'Theo nhịp chi tháng này',
  'history' => 'Theo thói quen danh mục',
  _ => value,
};

String _alertKindLabel(String value) => switch (value) {
  'low_balance' => 'Số dư thấp',
  'budget_risk' => 'Rủi ro ngân sách',
  'bill_due' => 'Hóa đơn đến hạn',
  'bill_status_check' => 'Kiểm tra hóa đơn quá hạn',
  'income_late' => 'Thu nhập trễ',
  'price_change' => 'Thay đổi giá',
  'anomaly' => 'Bất thường',
  'group_budget' => 'Ngân sách nhóm',
  'group_goal' => 'Mục tiêu nhóm',
  _ => value,
};

String _alertStatusLabel(String value) => switch (value) {
  'pending' => 'Đang hoãn (giờ yên lặng)',
  'sent' => 'Đã gửi',
  _ => value,
};

String _anomalyKindLabel(String value) => switch (value) {
  'category_spike' => 'Cao bất thường theo danh mục',
  'merchant_spike' => 'Cao bất thường theo nơi nhận',
  'duplicate' => 'Có thể bị ghi trùng',
  _ => value,
};

String _anomalyResolutionLabel(String value) => switch (value) {
  'normal' => 'Bình thường',
  'one_off' => 'Chi một lần',
  'wrong_entry' => 'Nhập sai',
  'suspicious' => 'Giao dịch lạ',
  _ => value,
};

String _goalStatusLabel(String value) => switch (value) {
  'active' => 'Đang thực hiện',
  'completed' => 'Đã hoàn thành',
  'cancelled' => 'Đã hủy',
  _ => value,
};

String _forecastStatusLabel(String value) => switch (value) {
  'reached' => 'Đã đạt mục tiêu',
  'unreachable' => 'Khó đạt với tốc độ hiện tại',
  'no_deadline' => 'Chưa đặt hạn chót',
  'on_track' => 'Đang đúng tiến độ',
  'behind' => 'Có thể không kịp hạn',
  _ => value,
};

Color _forecastStatusColor(String value) => switch (value) {
  'reached' => GlassColors.success,
  'on_track' => GlassColors.success,
  'behind' => GlassColors.warning,
  'unreachable' => GlassColors.danger,
  _ => GlassColors.slateAnchor,
};

/// Bảng màu ví (thanh chia theo ví) — tách riêng khỏi AppColors.chartPalette (hệ theme cũ) để màn
/// này chỉ còn phụ thuộc Glass, đồng bộ với cách f2_category_report_screen.dart tự định nghĩa bảng
/// màu riêng theo chế độ sáng/tối hiện tại (không giữ trong biến toàn cục).
List<Color> _walletPalette() => <Color>[
  GlassColors.accentSkyBlue,
  GlassColors.accentDustyRose,
  GlassColors.accentWarmPeach,
  GlassColors.success,
  GlassColors.warning,
];

class ForecastScreen extends ConsumerStatefulWidget {
  const ForecastScreen({super.key});

  @override
  ConsumerState<ForecastScreen> createState() => _ForecastScreenState();
}

class _ForecastScreenState extends ConsumerState<ForecastScreen> {
  /// Kết quả thử kịch bản gần nhất (null = đang hiện dự báo thật, không giả định gì).
  CashflowForecastEntity? _scenarioResult;

  /// "Số tiền có thể chi" tính lại cho cùng kịch bản (null = số thật).
  SafeToSpendEntity? _spendableScenario;
  bool _scenarioBusy = false;

  /// Theo cùng [AnomaliesController.openOnly], chỉ để SegmentedButton rebuild đúng khi bấm.
  bool _anomaliesOpenOnly = true;

  /// categoryId đang chờ áp hạn mức đề xuất (null = không có cái nào đang chạy).
  String? _categoryApplyBusyId;

  /// Mục tiêu đang chọn để xem dự báo (null = chưa chọn, mặc định lấy mục tiêu đầu tiên).
  String? _selectedGoalId;

  /// Kết quả thử mức góp giả định gần nhất (null = đang hiện dự báo thật theo lịch sử góp).
  GoalForecastEntity? _goalScenarioResult;
  bool _goalScenarioBusy = false;

  void _refresh() {
    ref.invalidate(cashflowForecastProvider);
    ref.invalidate(safeToSpendProvider);
    ref.invalidate(budgetForecastProvider);
    ref.invalidate(incomeForecastProvider);
    ref.invalidate(forecastAlertsControllerProvider);
    ref.invalidate(anomaliesControllerProvider);
    ref.invalidate(categoryForecastControllerProvider);
    if (_selectedGoalId != null)
      ref.invalidate(goalForecastProvider(_selectedGoalId!));
    setState(() {
      _scenarioResult = null;
      _spendableScenario = null;
      _anomaliesOpenOnly = true;
      _goalScenarioResult = null;
    });
  }

  Future<void> _sendAnomalyFeedback(String anomalyId, String resolution) async {
    final messenger = ScaffoldMessenger.of(context);
    try {
      final result = await ref
          .read(anomaliesControllerProvider.notifier)
          .sendFeedback(anomalyId, resolution);
      if (result.guidance != null && mounted) {
        await showDialog<void>(
          context: context,
          builder: (_) => GlassDialogShell(
            title: 'Giao dịch lạ',
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(result.guidance!, style: GlassTypography.bodyMd(color: GlassColors.textSecondary)),
                const SizedBox(height: 16),
                GlassPrimaryButton(label: 'Đã hiểu', onPressed: () => Navigator.pop(context)),
              ],
            ),
          ),
        );
      }
    } catch (e) {
      showAppErrorSnackBar(messenger, e);
    }
  }

  Future<void> _applySuggestedBudget(CategoryForecastItemEntity item) async {
    final messenger = ScaffoldMessenger.of(context);
    setState(() => _categoryApplyBusyId = item.categoryId);
    try {
      final applied = await ref
          .read(categoryForecastControllerProvider.notifier)
          .applySuggested(item);
      if (!mounted) return;
      messenger.showSnackBar(
        SnackBar(
          content: Text(
            applied.isNow
                ? 'Đã tạo ngân sách ${applied.formattedLimit} cho ${item.categoryName}, áp dụng ngay.'
                : 'Đã đặt hạn mức mới ${applied.formattedLimit} cho ${item.categoryName}, áp dụng từ kỳ sau.',
          ),
        ),
      );
    } catch (e) {
      showAppErrorSnackBar(messenger, e);
    } finally {
      if (mounted) setState(() => _categoryApplyBusyId = null);
    }
  }

  Future<void> _openGoalScenario(String goalId) async {
    final amount = await showDialog<BigInt>(
      context: context,
      builder: (_) => const _GoalScenarioDialog(),
    );
    if (amount == null || !mounted) return;
    setState(() => _goalScenarioBusy = true);
    final messenger = ScaffoldMessenger.of(context);
    try {
      final result = await ref
          .read(forecastRepositoryProvider)
          .getGoalForecast(goalId, scenarioMonthlyCents: amount);
      if (!mounted) return;
      setState(() => _goalScenarioResult = result);
    } catch (e) {
      showAppErrorSnackBar(messenger, e);
    } finally {
      if (mounted) setState(() => _goalScenarioBusy = false);
    }
  }

  static const _feedbackReasons = <(String, String)>[
    ('balance_wrong', 'Số dư dự kiến sai'),
    ('missing_bill', 'Thiếu hóa đơn/khoản sắp tới'),
    ('wrong_bill', 'Hóa đơn/khoản sắp tới sai'),
    ('unusual_spending', 'Không nhận diện đúng chi tiêu bất thường'),
    ('other', 'Lý do khác'),
  ];

  Future<void> _reportForecastWrong() async {
    var reason = _feedbackReasons.first.$1;
    final note = TextEditingController();
    final confirmed = await GlassDialog.custom<bool>(
      context,
      title: 'Báo dự báo không đúng',
      contentBuilder: (ctx, setDialogState) => Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Cho biết chỗ nào chưa đúng để hệ thống cải thiện dự báo sau này.',
            style: GlassTypography.bodyMd(color: GlassColors.textSecondary),
          ),
          const SizedBox(height: 14),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final r in _feedbackReasons)
                GestureDetector(
                  onTap: () => setDialogState(() => reason = r.$1),
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                    decoration: BoxDecoration(
                      color: reason == r.$1 ? GlassColors.activeFill : GlassColors.glassFill,
                      borderRadius: GlassRadius.roundedPill,
                      border: Border.all(
                        color: reason == r.$1 ? GlassColors.activeBorder : GlassColors.glassBorder,
                      ),
                    ),
                    child: Text(
                      r.$2,
                      style: GlassTypography.bodySm(
                        color: reason == r.$1 ? GlassColors.activeFg : GlassColors.textSecondary,
                      ).copyWith(fontWeight: FontWeight.w600),
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 14),
          GlassTextField(
            key: const ValueKey('forecast-feedback-note'),
            controller: note,
            label: 'Ghi chú (tùy chọn, tối đa 300 ký tự)',
          ),
        ],
      ),
      actionsBuilder: (ctx, setDialogState) => Row(
        children: [
          Expanded(
            child: GlassGhostButton(label: 'Hủy', onPressed: () => Navigator.pop(ctx, false)),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: GlassPrimaryButton(
              key: const ValueKey('forecast-feedback-submit'),
              label: 'Gửi báo cáo',
              onPressed: () => Navigator.pop(ctx, true),
            ),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    final messenger = ScaffoldMessenger.of(context);
    try {
      await ref
          .read(forecastRepositoryProvider)
          .submitFeedback(reason: reason, note: note.text.trim());
      if (mounted) {
        messenger.showSnackBar(
          const SnackBar(content: Text('Đã gửi báo cáo, cảm ơn bạn đã phản hồi.')),
        );
      }
    } catch (e) {
      showAppErrorSnackBar(messenger, e);
    }
  }

  Future<void> _openScenario() async {
    final item = await showDialog<ScenarioItemInput>(
      context: context,
      builder: (_) => const _ScenarioDialog(),
    );
    if (item == null || !mounted) return;
    setState(() => _scenarioBusy = true);
    final messenger = ScaffoldMessenger.of(context);
    try {
      final repo = ref.read(forecastRepositoryProvider);
      // Cùng một kịch bản cho cả dự báo dòng tiền lẫn "Số tiền có thể chi", để hai khối không mâu thuẫn nhau.
      final (result, spendable) = await (
        repo.runScenario(items: [item]),
        repo.runSpendableScenario(items: [item]),
      ).wait;
      if (!mounted) return;
      setState(() {
        _scenarioResult = result;
        _spendableScenario = spendable;
      });
    } catch (e) {
      showAppErrorSnackBar(messenger, e);
    } finally {
      if (mounted) setState(() => _scenarioBusy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final cashflowAsync = ref.watch(cashflowForecastProvider);
    final spendableAsync = ref.watch(safeToSpendProvider);
    final budgetsAsync = ref.watch(budgetForecastProvider);
    final incomeAsync = ref.watch(incomeForecastProvider);
    final alertsAsync = ref.watch(forecastAlertsControllerProvider);
    final anomaliesAsync = ref.watch(anomaliesControllerProvider);
    final categoryForecastAsync = ref.watch(categoryForecastControllerProvider);

    return GlassBackground(
      child: Scaffold(
        backgroundColor: Colors.transparent,
        appBar: glassAppBar(
          context,
          title: 'Dự báo tài chính',
          actions: [
            IconButton(
              key: const ValueKey('forecast-feedback-button'),
              onPressed: _reportForecastWrong,
              icon: Icon(LucideIcons.flag, color: GlassColors.textPrimary),
              tooltip: 'Báo dự báo không đúng',
            ),
            IconButton(
              key: const ValueKey('forecast-settings-button'),
              onPressed: () => context.push('/forecast-settings'),
              icon: Icon(LucideIcons.settings, color: GlassColors.textPrimary),
              tooltip: 'Cài đặt dự báo',
            ),
          ],
        ),
        body: SafeArea(
          child: RefreshIndicator(
            onRefresh: () async => _refresh(),
            child: ListView(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 32),
              children: [
                // Độ phủ dữ liệu thấp hoặc mất quyền đọc thông báo: dự báo có thể thiếu giao dịch (BE đã hạ độ tin cậy). Đủ tốt thì không chiếm chỗ.
                if (ref.watch(dataCoverageProvider).valueOrNull case final coverage?
                    when coverage.hasPermissionLost || coverage.level == CoverageLevel.partial || coverage.level == CoverageLevel.poor)
                  if (dataCoverageBanner(context, coverage) case final banner?) ...[banner, const SizedBox(height: 16)],
                _buildCashflowSection(context, cashflowAsync),
                const SizedBox(height: 16),
                _buildSpendableSection(context, spendableAsync),
                const SizedBox(height: 16),
                _buildBudgetsSection(context, budgetsAsync),
                const SizedBox(height: 16),
                _buildIncomeSection(context, incomeAsync),
                const SizedBox(height: 16),
                _buildAlertsSection(context, alertsAsync),
                const SizedBox(height: 16),
                _buildAnomaliesSection(context, anomaliesAsync),
                const SizedBox(height: 16),
                _buildCategoriesSection(context, categoryForecastAsync),
                const SizedBox(height: 16),
                _buildGoalSection(context),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _sectionCard({required String title, required Widget child}) {
    return GlassCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Semantics(
            header: true,
            child: Text(title, style: GlassTypography.headlineSm()),
          ),
          const SizedBox(height: 10),
          child,
        ],
      ),
    );
  }

  Widget _buildCashflowSection(
    BuildContext context,
    AsyncValue<CashflowForecastEntity> async,
  ) {
    return _sectionCard(
      title: 'Dự báo dòng tiền',
      child: async.when(
        loading: () => const Padding(
          padding: EdgeInsets.all(16),
          child: Center(child: CircularProgressIndicator()),
        ),
        error: (e, __) => Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(errorMessage(e), style: GlassTypography.bodySm(color: GlassColors.danger)),
            TextButton(onPressed: _refresh, child: const Text('Thử lại')),
          ],
        ),
        data: (real) {
          final shown = _scenarioResult ?? real;
          final isScenario = _scenarioResult != null;
          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (isScenario)
                Container(
                  margin: const EdgeInsets.only(bottom: 8),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: GlassColors.warning.withValues(alpha: 0.15),
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: Text(
                    'Đang xem kịch bản giả định (chưa lưu)',
                    style: GlassTypography.bodySm(color: GlassColors.warning).copyWith(fontWeight: FontWeight.w600),
                  ),
                ),
              Text(
                '${_dayFormat.format(shown.from)} - ${_dayFormat.format(shown.to)}',
                style: GlassTypography.bodySm(),
              ),
              const SizedBox(height: 4),
              Text('Số dư đầu kỳ: ${shown.formattedStartBalance}', style: GlassTypography.bodyMd(color: GlassColors.textPrimary)),
              Text(
                'Số dư dự kiến cuối kỳ: ${shown.formattedEndBalance}',
                style: GlassTypography.bodyMd(color: GlassColors.textPrimary).copyWith(fontWeight: FontWeight.w600),
              ),
              Text(
                'Thấp nhất: ${shown.formattedLowestBalance} (ngày ${_dayFormat.format(shown.lowestDay)})',
                style: GlassTypography.bodyMd(color: GlassColors.textPrimary),
              ),
              const SizedBox(height: 4),
              Text(
                'Độ tin cậy: ${_confidenceLabel(shown.confidence)} · Cơ sở: ${_basisLabel(shown.basis)}',
                style: GlassTypography.bodySm(),
              ),
              if (shown.mainCauses.isNotEmpty) ...[
                const SizedBox(height: 8),
                Text(
                  'Nguyên nhân chính',
                  style: GlassTypography.bodySm().copyWith(fontWeight: FontWeight.w600),
                ),
                for (final cause in shown.mainCauses)
                  Padding(
                    padding: const EdgeInsets.only(top: 2),
                    child: Text(
                      '• ${cause.label}: ${cause.formattedAmount}',
                      style: GlassTypography.bodySm(),
                    ),
                  ),
              ],
              const SizedBox(height: 10),
              Row(
                children: [
                  AsyncActionBuilder(
                    onPressed: _scenarioBusy ? null : _openScenario,
                    builder: (_, onTap, running) => TextButton.icon(
                      key: const ValueKey('forecast-scenario-button'),
                      onPressed: onTap,
                      icon: running
                          ? const ButtonLoadingIndicator(size: 16)
                          : const Icon(LucideIcons.plusCircle, size: 16),
                      label: const FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text('Thử kịch bản', maxLines: 1),
                      ),
                    ),
                  ),
                  if (isScenario)
                    TextButton(
                      key: const ValueKey('forecast-reset-scenario'),
                      onPressed: () => setState(() {
                        _scenarioResult = null;
                        _spendableScenario = null;
                      }),
                      child: const Text('Xem lại dự báo gốc'),
                    ),
                ],
              ),
            ],
          );
        },
      ),
    );
  }

  Widget _buildSpendableSection(
    BuildContext context,
    AsyncValue<SafeToSpendEntity> async,
  ) {
    final scenario = _spendableScenario;
    // BR-SAFE-21: chỉ gọi là "có thể chi" khi dữ liệu cho phép; còn đang tải hay chưa đủ thì dùng tên trung tính.
    final canSpend = (scenario ?? async.valueOrNull)?.isEstimate == false;
    final title = canSpend ? 'Số tiền có thể chi' : 'Số dư sau khoản phải trả';
    return _sectionCard(
      title: scenario != null ? '$title (kịch bản giả định)' : title,
      child: (scenario != null ? AsyncValue.data(scenario) : async).when(
        loading: () => const Padding(
          padding: EdgeInsets.all(16),
          child: Center(child: CircularProgressIndicator()),
        ),
        error: (e, __) => Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(errorMessage(e), style: GlassTypography.bodySm(color: GlassColors.danger)),
            TextButton(onPressed: _refresh, child: const Text('Thử lại')),
          ],
        ),
        data: (spendable) => _SpendableView(
          spendable: spendable,
          basisLabel: _periodBasisLabel(spendable.periodBasis),
          dayFormat: _dayFormat,
        ),
      ),
    );
  }

  Widget _buildBudgetsSection(
    BuildContext context,
    AsyncValue<List<BudgetForecastEntity>> async,
  ) {
    return _sectionCard(
      title: 'Ngân sách dự kiến',
      child: async.when(
        loading: () => const Padding(
          padding: EdgeInsets.all(16),
          child: Center(child: CircularProgressIndicator()),
        ),
        error: (e, __) => Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(errorMessage(e), style: GlassTypography.bodySm(color: GlassColors.danger)),
            TextButton(onPressed: _refresh, child: const Text('Thử lại')),
          ],
        ),
        data: (budgets) {
          if (budgets.isEmpty) {
            return Text(
              'Chưa có ngân sách nào được đặt cho tháng này.',
              style: GlassTypography.bodySm(),
            );
          }
          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              for (final b in budgets)
                Padding(
                  key: ValueKey('budget-forecast-${b.budgetId}'),
                  padding: const EdgeInsets.only(bottom: 10),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Expanded(
                            child: Text(
                              b.isTotal
                                  ? 'Tổng chi'
                                  : (b.categoryName ?? 'Không rõ danh mục'),
                              style: GlassTypography.bodyMd(
                                color: GlassColors.textPrimary,
                              ).copyWith(fontWeight: FontWeight.w600),
                            ),
                          ),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 2,
                            ),
                            decoration: BoxDecoration(
                              color: _budgetStatusColor(
                                b.status,
                              ).withValues(alpha: 0.15),
                              borderRadius: BorderRadius.circular(6),
                            ),
                            child: Text(
                              _budgetStatusLabel(b.status),
                              style: GlassTypography.bodySm(
                                color: _budgetStatusColor(b.status),
                              ).copyWith(fontWeight: FontWeight.w600),
                            ),
                          ),
                        ],
                      ),
                      Text(
                        'Đã chi ${b.formattedSpent} / ${b.formattedLimit} (${b.projectedPercent}% dự kiến)',
                        style: GlassTypography.bodySm(),
                      ),
                      Text(
                        'Dự kiến cuối kỳ: ${b.formattedProjected}',
                        style: GlassTypography.bodySm(),
                      ),
                      if (!b.isOver)
                        Text(
                          'Có thể chi ${b.formattedMaxDailySpend}/ngày trong ${b.daysRemaining} ngày còn lại',
                          style: GlassTypography.bodySm(),
                        ),
                      Text(
                        _budgetBasisLabel(b.basis),
                        style: GlassTypography.bodySm(),
                      ),
                    ],
                  ),
                ),
            ],
          );
        },
      ),
    );
  }

  Widget _buildIncomeSection(
    BuildContext context,
    AsyncValue<IncomeForecastEntity> async,
  ) {
    return _sectionCard(
      title: 'Thu nhập dự kiến',
      child: async.when(
        loading: () => const Padding(
          padding: EdgeInsets.all(16),
          child: Center(child: CircularProgressIndicator()),
        ),
        error: (e, __) => Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(errorMessage(e), style: GlassTypography.bodySm(color: GlassColors.danger)),
            TextButton(onPressed: _refresh, child: const Text('Thử lại')),
          ],
        ),
        data: (income) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                income.isRegular
                    ? 'Thu nhập đều đặn (theo khoản thu định kỳ)'
                    : 'Thu nhập không đều',
                style: GlassTypography.bodySm(),
              ),
              if (income.late.isNotEmpty) ...[
                const SizedBox(height: 8),
                Text(
                  'Thu nhập trễ hạn',
                  style: GlassTypography.bodySm(color: GlassColors.danger).copyWith(fontWeight: FontWeight.w600),
                ),
                for (final l in income.late)
                  Padding(
                    key: ValueKey('late-income-${l.recurringItemId}'),
                    padding: const EdgeInsets.only(top: 2),
                    child: Text(
                      '${l.name}: ${l.formattedAmount} (trễ ${l.daysLate} ngày, dự kiến ${_dayFormat.format(l.expectedDate)})',
                      style: GlassTypography.bodySm(color: GlassColors.danger),
                    ),
                  ),
              ],
              if (income.upcoming.isNotEmpty) ...[
                const SizedBox(height: 8),
                Text(
                  'Sắp tới',
                  style: GlassTypography.bodySm().copyWith(fontWeight: FontWeight.w600),
                ),
                for (final u in income.upcoming)
                  Padding(
                    padding: const EdgeInsets.only(top: 2),
                    child: Text(
                      '${_dayFormat.format(u.date)} · ${u.label}: ${u.formattedAmount}',
                      style: GlassTypography.bodySm(),
                    ),
                  ),
              ],
              if (income.irregular != null) ...[
                const SizedBox(height: 8),
                Text(
                  'Ước tính thu nhập không đều',
                  style: GlassTypography.bodySm().copyWith(fontWeight: FontWeight.w600),
                ),
                Text(
                  'Mức thận trọng: ${income.irregular!.formattedConservativeMonthly}/tháng (dựa trên ${income.irregular!.monthsUsed} tháng gần nhất)',
                  style: GlassTypography.bodySm(),
                ),
                Text(
                  'Đã nhận tháng này: ${income.irregular!.formattedReceivedThisMonth}',
                  style: GlassTypography.bodySm(),
                ),
              ],
              if (income.upcoming.isEmpty &&
                  income.late.isEmpty &&
                  income.irregular == null)
                Text(
                  'Chưa có dữ liệu thu nhập để dự báo.',
                  style: GlassTypography.bodySm(),
                ),
            ],
          );
        },
      ),
    );
  }

  Widget _buildAlertsSection(
    BuildContext context,
    AsyncValue<List<ForecastAlertEntity>> async,
  ) {
    return _sectionCard(
      title: 'Cảnh báo dự báo',
      child: async.when(
        loading: () => const Padding(
          padding: EdgeInsets.all(16),
          child: Center(child: CircularProgressIndicator()),
        ),
        error: (e, __) => Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(errorMessage(e), style: GlassTypography.bodySm(color: GlassColors.danger)),
            TextButton(
              onPressed: () => ref.invalidate(forecastAlertsControllerProvider),
              child: const Text('Thử lại'),
            ),
          ],
        ),
        data: (alerts) {
          if (alerts.isEmpty) {
            return Text(
              'Chưa có cảnh báo nào.',
              style: GlassTypography.bodySm(),
            );
          }
          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              for (final a in alerts)
                Padding(
                  key: ValueKey('forecast-alert-${a.id}'),
                  padding: const EdgeInsets.only(bottom: 10),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Expanded(
                            child: Text(
                              a.title,
                              style: GlassTypography.bodyMd(
                                color: GlassColors.textPrimary,
                              ).copyWith(fontWeight: FontWeight.w600),
                            ),
                          ),
                          Text(
                            _alertStatusLabel(a.status),
                            style: GlassTypography.bodySm(),
                          ),
                        ],
                      ),
                      Text(a.body, style: GlassTypography.bodySm()),
                      Text(
                        '${_alertKindLabel(a.kind)} · ${_dayFormat.format(a.createdAt)}',
                        style: GlassTypography.bodySm(),
                      ),
                      if (a.markedInaccurate)
                        Text(
                          'Đã báo không chính xác',
                          style: GlassTypography.bodySm(color: GlassColors.warning),
                        )
                      else
                        Align(
                          alignment: Alignment.centerLeft,
                          child: TextButton(
                            key: ValueKey('alert-mark-inaccurate-${a.id}'),
                            onPressed: () => ref
                                .read(forecastAlertsControllerProvider.notifier)
                                .markInaccurate(a.id),
                            child: const Text('Báo không chính xác'),
                          ),
                        ),
                    ],
                  ),
                ),
            ],
          );
        },
      ),
    );
  }

  Widget _buildAnomaliesSection(
    BuildContext context,
    AsyncValue<List<AnomalyEntity>> async,
  ) {
    return _sectionCard(
      title: 'Khoản bất thường',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SegmentedButton<bool>(
            key: const ValueKey('anomalies-open-toggle'),
            segments: const [
              ButtonSegment(value: true, label: Text('Đang mở')),
              ButtonSegment(value: false, label: Text('Tất cả')),
            ],
            selected: {_anomaliesOpenOnly},
            onSelectionChanged: (s) {
              final value = s.first;
              setState(() => _anomaliesOpenOnly = value);
              ref.read(anomaliesControllerProvider.notifier).setOpenOnly(value);
            },
          ),
          const SizedBox(height: 8),
          async.when(
            loading: () => const Padding(
              padding: EdgeInsets.all(16),
              child: Center(child: CircularProgressIndicator()),
            ),
            error: (e, __) => Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(errorMessage(e), style: GlassTypography.bodySm(color: GlassColors.danger)),
                TextButton(
                  onPressed: () => ref.invalidate(anomaliesControllerProvider),
                  child: const Text('Thử lại'),
                ),
              ],
            ),
            data: (anomalies) {
              if (anomalies.isEmpty) {
                return Text(
                  _anomaliesOpenOnly
                      ? 'Không có khoản bất thường đang mở.'
                      : 'Chưa có khoản bất thường nào.',
                  style: GlassTypography.bodySm(),
                );
              }
              return Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  for (final a in anomalies)
                    Padding(
                      key: ValueKey('anomaly-${a.id}'),
                      padding: const EdgeInsets.only(bottom: 10),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            '${_anomalyKindLabel(a.kind)}${a.merchantName != null ? ' · ${a.merchantName}' : ''}',
                            style: GlassTypography.bodyMd(
                              color: GlassColors.textPrimary,
                            ).copyWith(fontWeight: FontWeight.w600),
                          ),
                          Text(
                            '${a.formattedAmount} (gấp ${(a.ratioPercent / 100).toStringAsFixed(1)} lần mức thường: ${a.formattedTypical})',
                            style: GlassTypography.bodySm(),
                          ),
                          if (a.transactedAt != null)
                            Text(
                              _dayFormat.format(a.transactedAt!),
                              style: GlassTypography.bodySm(),
                            ),
                          if (a.isResolved)
                            Text(
                              'Đã phản hồi: ${_anomalyResolutionLabel(a.resolution!)}',
                              style: GlassTypography.bodySm(color: GlassColors.success),
                            )
                          else
                            Wrap(
                              spacing: 6,
                              children: [
                                for (final r in const [
                                  'normal',
                                  'one_off',
                                  'wrong_entry',
                                  'suspicious',
                                ])
                                  AsyncActionBuilder(
                                    onPressed: () =>
                                        _sendAnomalyFeedback(a.id, r),
                                    builder: (_, onTap, running) =>
                                        OutlinedButton(
                                          key: ValueKey(
                                            'anomaly-feedback-$r-${a.id}',
                                          ),
                                          style: OutlinedButton.styleFrom(
                                            padding: const EdgeInsets.symmetric(
                                              horizontal: 8,
                                              vertical: 4,
                                            ),
                                          ),
                                          onPressed: onTap,
                                          child: running
                                              ? const ButtonLoadingIndicator()
                                              : Text(
                                                  _anomalyResolutionLabel(r),
                                                  style: TextStyle(
                                                    fontSize: 12,
                                                  ),
                                                ),
                                        ),
                                  ),
                              ],
                            ),
                        ],
                      ),
                    ),
                ],
              );
            },
          ),
        ],
      ),
    );
  }

  Widget _buildCategoriesSection(
    BuildContext context,
    AsyncValue<CategoryForecastEntity> async,
  ) {
    return _sectionCard(
      title: 'Dự báo chi tiêu theo danh mục',
      child: async.when(
        loading: () => const Padding(
          padding: EdgeInsets.all(16),
          child: Center(child: CircularProgressIndicator()),
        ),
        error: (e, __) => Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(errorMessage(e), style: GlassTypography.bodySm(color: GlassColors.danger)),
            TextButton(
              onPressed: () =>
                  ref.invalidate(categoryForecastControllerProvider),
              child: const Text('Thử lại'),
            ),
          ],
        ),
        data: (forecast) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Wrap(
                spacing: 6,
                children: [
                  for (final m in forecast.availableMonths)
                    ChoiceChip(
                      key: ValueKey('category-month-$m'),
                      label: Text(m),
                      selected: forecast.month == m,
                      onSelected: (_) => ref
                          .read(categoryForecastControllerProvider.notifier)
                          .setMonth(m),
                    ),
                ],
              ),
              const SizedBox(height: 8),
              if (!forecast.enoughHistory)
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Text(
                    'Chưa đủ dữ liệu lịch sử (mới có ${forecast.monthsWithData} tháng) — độ tin cậy thấp.',
                    style: GlassTypography.bodySm(color: GlassColors.warning),
                  ),
                ),
              Text(
                'Tổng dự kiến: ${forecast.formattedProjectedTotal} (tháng trước: ${forecast.formattedPreviousMonthTotal})',
                style: GlassTypography.bodyMd(color: GlassColors.textPrimary).copyWith(fontWeight: FontWeight.w600),
              ),
              const SizedBox(height: 8),
              if (forecast.items.isEmpty)
                Text(
                  'Chưa có dữ liệu để dự báo.',
                  style: GlassTypography.bodySm(),
                )
              else
                for (final item in forecast.items)
                  Padding(
                    key: ValueKey(
                      'category-forecast-${item.categoryId ?? 'uncategorized'}',
                    ),
                    padding: const EdgeInsets.only(bottom: 10),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          item.categoryName,
                          style: GlassTypography.bodyMd(
                            color: GlassColors.textPrimary,
                          ).copyWith(fontWeight: FontWeight.w600),
                        ),
                        Text(
                          'Dự kiến ${item.formattedProjected} (tháng trước ${item.formattedPreviousMonth}'
                          '${item.changePercent != null ? ', ${item.changePercent! > 0 ? '+' : ''}${item.changePercent}%' : ''})',
                          style: GlassTypography.bodySm(),
                        ),
                        Text(
                          '${_basisLabel(item.basis)} · Độ tin cậy: ${_confidenceLabel(item.confidence)}',
                          style: GlassTypography.bodySm(),
                        ),
                        if (item.currentLimitCents != null)
                          Text(
                            'Ngân sách hiện tại: ${formatVnd(item.currentLimitCents!)}',
                            style: GlassTypography.bodySm(),
                          ),
                        if (item.suggestedLimitCents != null)
                          Padding(
                            padding: const EdgeInsets.only(top: 4),
                            child: AsyncActionBuilder(
                              onPressed: _categoryApplyBusyId == item.categoryId
                                  ? null
                                  : () => _applySuggestedBudget(item),
                              builder: (_, onTap, running) => OutlinedButton(
                                key: ValueKey(
                                  'apply-category-budget-${item.categoryId}',
                                ),
                                onPressed: onTap,
                                child: running
                                    ? const ButtonLoadingIndicator()
                                    : Text(
                                        'Dùng ${formatVnd(item.suggestedLimitCents!)} làm ngân sách',
                                      ),
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
            ],
          );
        },
      ),
    );
  }

  Widget _buildGoalSection(BuildContext context) {
    final planningAsync = ref.watch(planningControllerProvider);
    return _sectionCard(
      title: 'Dự báo mục tiêu tiết kiệm',
      child: planningAsync.when(
        loading: () => const Padding(
          padding: EdgeInsets.all(16),
          child: Center(child: CircularProgressIndicator()),
        ),
        error: (e, __) => Text(errorMessage(e), style: GlassTypography.bodySm(color: GlassColors.danger)),
        data: (planning) {
          final goals = planning.savingsGoals;
          if (goals.isEmpty) {
            return Text(
              'Bạn chưa có mục tiêu tiết kiệm nào.',
              style: GlassTypography.bodySm(),
            );
          }
          final selectedId = goals.any((g) => g.id == _selectedGoalId)
              ? _selectedGoalId!
              : goals.first.id;
          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              DropdownButtonFormField<String>(
                key: const ValueKey('goal-forecast-select'),
                initialValue: selectedId,
                decoration: const InputDecoration(labelText: 'Mục tiêu'),
                items: [
                  for (final g in goals)
                    DropdownMenuItem(value: g.id, child: Text(g.title)),
                ],
                onChanged: (v) {
                  if (v == null) return;
                  setState(() {
                    _selectedGoalId = v;
                    _goalScenarioResult = null;
                  });
                },
              ),
              const SizedBox(height: 8),
              _buildGoalForecastResult(context, selectedId),
            ],
          );
        },
      ),
    );
  }

  Widget _buildGoalForecastResult(BuildContext context, String goalId) {
    final async = ref.watch(goalForecastProvider(goalId));
    return async.when(
      loading: () => const Padding(
        padding: EdgeInsets.all(16),
        child: Center(child: CircularProgressIndicator()),
      ),
      error: (e, __) => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(errorMessage(e), style: GlassTypography.bodySm(color: GlassColors.danger)),
          TextButton(
            onPressed: () => ref.invalidate(goalForecastProvider(goalId)),
            child: const Text('Thử lại'),
          ),
        ],
      ),
      data: (real) {
        final shown = _goalScenarioResult ?? real;
        final isScenario = _goalScenarioResult != null;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (isScenario)
              Container(
                margin: const EdgeInsets.only(bottom: 8),
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                decoration: BoxDecoration(
                  color: GlassColors.warning.withValues(alpha: 0.15),
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Text(
                  'Đang xem theo mức góp giả định (chưa lưu)',
                  style: GlassTypography.bodySm(color: GlassColors.warning).copyWith(fontWeight: FontWeight.w600),
                ),
              ),
            Text(
              'Đã để dành ${shown.formattedSaved} / ${shown.formattedTarget} (${shown.percentComplete}%) · ${_goalStatusLabel(shown.goalStatus)}',
              style: GlassTypography.bodyMd(color: GlassColors.textPrimary).copyWith(fontWeight: FontWeight.w600),
            ),
            Text(
              '${_forecastStatusLabel(shown.forecastStatus)} · Độ tin cậy: ${_confidenceLabel(shown.confidence)}',
              style: GlassTypography.bodySm(color: _forecastStatusColor(shown.forecastStatus)),
            ),
            const SizedBox(height: 4),
            Text(shown.message, style: GlassTypography.bodySm()),
            Text(
              'Trung bình: ${shown.formattedAverageMonthly}/tháng · Thận trọng: ${shown.formattedConservativeMonthly}/tháng',
              style: GlassTypography.bodySm(),
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                AsyncActionBuilder(
                  onPressed: _goalScenarioBusy
                      ? null
                      : () => _openGoalScenario(goalId),
                  builder: (_, onTap, running) => TextButton.icon(
                    key: const ValueKey('goal-scenario-button'),
                    onPressed: onTap,
                    icon: running
                        ? const ButtonLoadingIndicator(size: 16)
                        : const Icon(LucideIcons.plusCircle, size: 16),
                    label: const FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text('Thử mức góp khác', maxLines: 1),
                    ),
                  ),
                ),
                if (isScenario)
                  TextButton(
                    key: const ValueKey('goal-reset-scenario'),
                    onPressed: () => setState(() => _goalScenarioResult = null),
                    child: const Text('Xem lại dự báo gốc'),
                  ),
              ],
            ),
          ],
        );
      },
    );
  }
}

/// Hiện số tiền kèm dấu +/- để rõ chiều ảnh hưởng tới số tiền có thể chi.
class _AmountText extends StatelessWidget {
  final BigInt amountCents;
  final bool negative;
  const _AmountText({required this.amountCents, required this.negative});

  @override
  Widget build(BuildContext context) {
    return Text(
      '${negative ? '-' : '+'}${formatVnd(amountCents)}',
      style: GlassTypography.bodySm().copyWith(fontWeight: FontWeight.w600),
    );
  }
}

/// Hộp thoại nhập một khoản thu/chi giả định để thử kịch bản dòng tiền.
class _ScenarioDialog extends StatefulWidget {
  const _ScenarioDialog();

  @override
  State<_ScenarioDialog> createState() => _ScenarioDialogState();
}

class _ScenarioDialogState extends State<_ScenarioDialog> {
  final _amount = TextEditingController();
  final _label = TextEditingController();
  RecurringDirection _direction = RecurringDirection.outflow;
  DateTime _date = DateTime.now();

  @override
  void dispose() {
    _amount.dispose();
    _label.dispose();
    super.dispose();
  }

  Future<void> _pickDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _date,
      firstDate: DateTime.now().subtract(const Duration(days: 1)),
      lastDate: DateTime.now().add(const Duration(days: 365)),
      locale: const Locale('vi'),
    );
    if (picked != null) setState(() => _date = picked);
  }

  @override
  Widget build(BuildContext context) {
    final amountValue = BigInt.tryParse(
      _amount.text.replaceAll(RegExp(r'[^0-9]'), ''),
    );
    // BE bắt buộc mỗi khoản giả định phải có tên (1-60 ký tự), không chấp nhận rỗng.
    final valid =
        amountValue != null &&
        amountValue > BigInt.zero &&
        _label.text.trim().isNotEmpty;

    Widget directionChip(RecurringDirection d, String label) {
      final selected = _direction == d;
      return Expanded(
        child: GestureDetector(
          onTap: () => setState(() => _direction = d),
          child: Container(
            padding: const EdgeInsets.symmetric(vertical: 10),
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: selected ? GlassColors.activeFill : GlassColors.glassFill,
              borderRadius: GlassRadius.roundedPill,
              border: Border.all(
                color: selected ? GlassColors.activeBorder : GlassColors.glassBorder,
              ),
            ),
            child: Text(
              label,
              style: GlassTypography.bodyMd(
                color: selected ? GlassColors.activeFg : GlassColors.textSecondary,
              ).copyWith(fontWeight: FontWeight.w600),
            ),
          ),
        ),
      );
    }

    return GlassDialogShell(
      title: 'Thử kịch bản',
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                directionChip(RecurringDirection.inflow, 'Khoản thu'),
                const SizedBox(width: 8),
                directionChip(RecurringDirection.outflow, 'Khoản chi'),
              ],
            ),
            const SizedBox(height: 14),
            GlassTextField(
              key: const ValueKey('scenario-amount'),
              controller: _amount,
              label: 'Số tiền (₫)',
              keyboardType: TextInputType.number,
              onChanged: (_) => setState(() {}),
            ),
            const SizedBox(height: 14),
            GlassTextField(
              key: const ValueKey('scenario-label'),
              controller: _label,
              label: 'Ghi chú',
              onChanged: (_) => setState(() {}),
            ),
            const SizedBox(height: 14),
            TextButton.icon(
              key: const ValueKey('scenario-date'),
              onPressed: _pickDate,
              icon: Icon(LucideIcons.calendar, size: 16, color: GlassColors.slateAnchor),
              label: FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  DateFormat('dd/MM/yyyy').format(_date),
                  maxLines: 1,
                  style: GlassTypography.bodyMd(color: GlassColors.slateAnchor),
                ),
              ),
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                Expanded(
                  child: GlassGhostButton(
                    label: 'Hủy',
                    onPressed: () => Navigator.pop(context),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: GlassPrimaryButton(
                    key: const ValueKey('confirm-scenario'),
                    label: 'Xem kết quả',
                    onPressed: !valid
                        ? null
                        : () => Navigator.pop(
                            context,
                            ScenarioItemInput(
                              date: _date,
                              amountCents: amountValue,
                              direction: _direction,
                              label: _label.text.trim(),
                            ),
                          ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

/// Hộp thoại nhập mức góp hằng tháng giả định để thử dự báo ngày đạt mục tiêu (không lưu).
class _GoalScenarioDialog extends StatefulWidget {
  const _GoalScenarioDialog();

  @override
  State<_GoalScenarioDialog> createState() => _GoalScenarioDialogState();
}

class _GoalScenarioDialogState extends State<_GoalScenarioDialog> {
  final _amount = TextEditingController();

  @override
  void dispose() {
    _amount.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final amountValue = BigInt.tryParse(
      _amount.text.replaceAll(RegExp(r'[^0-9]'), ''),
    );
    final valid = amountValue != null && amountValue > BigInt.zero;

    return GlassDialogShell(
      title: 'Thử mức góp khác',
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          GlassTextField(
            key: const ValueKey('goal-scenario-amount'),
            controller: _amount,
            label: 'Góp mỗi tháng (₫)',
            keyboardType: TextInputType.number,
            onChanged: (_) => setState(() {}),
          ),
          const SizedBox(height: 16),
          Row(
            children: [
              Expanded(
                child: GlassGhostButton(
                  label: 'Hủy',
                  onPressed: () => Navigator.pop(context),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: GlassPrimaryButton(
                  key: const ValueKey('confirm-goal-scenario'),
                  label: 'Xem kết quả',
                  onPressed: !valid ? null : () => Navigator.pop(context, amountValue),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// Thẻ "Số tiền có thể chi" dạng trực quan: con số lớn, thác nước cách tính, thanh chia theo ví.
/// Mọi số lấy nguyên từ `GET /forecast/spendable`; FE chỉ cộng dồn các bước BE đã trả để vẽ thác nước.
class _SpendableView extends StatelessWidget {
  const _SpendableView({
    required this.spendable,
    required this.basisLabel,
    required this.dayFormat,
  });

  final SafeToSpendEntity spendable;
  final String basisLabel;
  final DateFormat dayFormat;

  @override
  Widget build(BuildContext context) {
    final s = spendable;
    final short = s.hasShortfall;
    final caption = GlassTypography.bodySm();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          '$basisLabel · ${dayFormat.format(s.periodStart)} - ${dayFormat.format(s.periodEnd)} (còn ${s.daysRemaining} ngày)',
          style: caption,
        ),
        const SizedBox(height: 10),
        Text(
          short ? 'Thiếu' : s.amountLabel,
          style: caption.copyWith(fontWeight: FontWeight.w600),
        ),
        Text(
          short ? s.formattedShortfall : s.formattedSpendable,
          key: const ValueKey('spendable-amount'),
          style: GlassTypography.displayHero(
            // Màu "an toàn" chỉ dùng khi số dựa trên chi tiêu thật: chưa đủ dữ liệu thì đây chỉ là tiền còn lại
            color: short ? GlassColors.danger : (s.isEstimate ? null : GlassColors.success),
          ).copyWith(fontSize: 30),
        ),
        if (!short)
          Text(
            s.perDayLine,
            key: const ValueKey('spendable-per-day'),
            style: s.isEstimate ? caption.copyWith(fontWeight: FontWeight.w700) : caption,
          ),
        const SizedBox(height: 16),
        _Waterfall(spendable: s),
        if (s.accounts.isNotEmpty) ...[
          const SizedBox(height: 18),
          Text('Theo ví', style: caption.copyWith(fontWeight: FontWeight.w700)),
          const SizedBox(height: 8),
          _WalletBar(accounts: s.accounts),
        ],
        if (s.bills.isNotEmpty) ...[
          const SizedBox(height: 16),
          Text(
            'Hóa đơn sắp tới',
            style: caption.copyWith(fontWeight: FontWeight.w700),
          ),
          for (final b in s.bills)
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      '${dayFormat.format(b.date)} · ${b.label}',
                      style: caption,
                    ),
                  ),
                  Text(
                    b.formattedAmount,
                    style: GlassTypography.labelNumeric(color: GlassColors.danger),
                  ),
                ],
              ),
            ),
        ],
        if (s.goals.isNotEmpty) ...[
          const SizedBox(height: 16),
          Text(
            'Mục tiêu tiết kiệm',
            style: caption.copyWith(fontWeight: FontWeight.w700),
          ),
          // Mục tiêu đang để dành tiền hiện từng dòng; mục tiêu 0 ₫ gộp lại cho gọn
          for (final g in s.goals.where((g) => g.setAsideCents > BigInt.zero))
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Text(
                '${g.name}: để dành ${g.formattedSetAside}',
                style: caption,
              ),
            ),
          if (s.goals.any((g) => g.setAsideCents <= BigInt.zero))
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Text(
                '${s.goals.where((g) => g.setAsideCents <= BigInt.zero).length} mục tiêu chưa để dành trong kỳ này',
                style: caption.copyWith(color: GlassColors.textMuted),
              ),
            ),
        ],
      ],
    );
  }
}

/// Một bước trong thác nước: nhãn, số tiền (dương = cộng, âm = trừ)
class _Step {
  const _Step(this.label, this.deltaCents, this.color);
  final String label;
  final BigInt deltaCents;
  final Color color;
}

/// Biểu đồ thác nước ngang: mỗi bước là một thanh bắt đầu từ tổng trước đó, dòng cuối là kết quả.
/// Các bước bằng 0 bị ẩn.
class _Waterfall extends StatelessWidget {
  const _Waterfall({required this.spendable});
  final SafeToSpendEntity spendable;

  @override
  Widget build(BuildContext context) {
    final s = spendable;
    final steps = <_Step>[
      _Step('Số dư hiện có', s.balanceCents, GlassColors.slateAnchor),
      _Step('Thu nhập dự kiến', s.expectedIncomeCents, GlassColors.success),
      _Step('Hóa đơn sắp tới', -s.upcomingBillsCents, GlassColors.danger),
      _Step('Dành cho mục tiêu', -s.goalSetAsideCents, GlassColors.danger),
      _Step('Khoản dự phòng', -s.reserveCents, GlassColors.danger),
    ].where((st) => st.deltaCents != BigInt.zero).toList();

    // Thang vẽ: từ min(0, các mốc) tới max các mốc cộng dồn
    var running = BigInt.zero;
    var hi = BigInt.zero;
    var lo = BigInt.zero;
    final spans = <(BigInt, BigInt)>[];
    for (final st in steps) {
      final next = running + st.deltaCents;
      spans.add((running, next));
      running = next;
      if (running > hi) hi = running;
      if (running < lo) lo = running;
    }
    final total = s.hasShortfall ? -s.shortfallCents : s.spendableCents;
    final range = (hi - lo) == BigInt.zero ? BigInt.one : hi - lo;
    double pos(BigInt v) => (v - lo).toDouble() / range.toDouble();

    final caption = GlassTypography.bodySm();
    Widget row(
      String label,
      BigInt from,
      BigInt to,
      Color color,
      String value, {
      bool strong = false,
    }) {
      final a = pos(from < to ? from : to);
      final b = pos(from < to ? to : from);
      return Padding(
        padding: const EdgeInsets.only(bottom: 10),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    label,
                    style: caption.copyWith(
                      fontWeight: strong ? FontWeight.w700 : FontWeight.w500,
                      color: strong ? GlassColors.textPrimary : null,
                    ),
                  ),
                ),
                Text(
                  value,
                  style: GlassTypography.labelNumeric(color: color),
                ),
              ],
            ),
            const SizedBox(height: 4),
            LayoutBuilder(
              builder: (context, c) => SizedBox(
                height: strong ? 12 : 8,
                child: Stack(
                  children: [
                    Positioned.fill(
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          color: GlassColors.fieldFill,
                          borderRadius: GlassRadius.roundedPill,
                        ),
                      ),
                    ),
                    Positioned(
                      left: c.maxWidth * a,
                      width: (c.maxWidth * (b - a)).clamp(4.0, c.maxWidth),
                      top: 0,
                      bottom: 0,
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          color: color,
                          borderRadius: GlassRadius.roundedPill,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      );
    }

    String signed(BigInt v) =>
        '${v < BigInt.zero ? '-' : '+'}${formatVnd(v.abs())}';
    return Semantics(
      label: 'Cách tính số tiền có thể chi',
      child: Column(
        children: [
          for (var i = 0; i < steps.length; i++)
            row(
              steps[i].label,
              spans[i].$1,
              spans[i].$2,
              steps[i].color,
              i == 0
                  ? formatVnd(steps[i].deltaCents)
                  : signed(steps[i].deltaCents),
            ),
          Divider(height: 8, color: GlassColors.glassBorder),
          const SizedBox(height: 6),
          row(
            s.hasShortfall ? 'Còn thiếu' : s.amountLabel,
            BigInt.zero > lo ? BigInt.zero : lo,
            total,
            s.hasShortfall ? GlassColors.danger : GlassColors.success,
            s.hasShortfall ? s.formattedShortfall : s.formattedSpendable,
            strong: true,
          ),
        ],
      ),
    );
  }
}

/// Thanh ngang chia theo ví: mỗi ví dương một đoạn theo tỉ lệ; ví âm báo đỏ riêng; ví 0 ₫ gộp một dòng.
class _WalletBar extends StatelessWidget {
  const _WalletBar({required this.accounts});
  final List<SpendableAccountEntity> accounts;

  @override
  Widget build(BuildContext context) {
    final positive =
        accounts.where((a) => a.balanceCents > BigInt.zero).toList()
          ..sort((a, b) => b.balanceCents.compareTo(a.balanceCents));
    final negative = accounts
        .where((a) => a.balanceCents < BigInt.zero)
        .toList();
    final zero = accounts.where((a) => a.balanceCents == BigInt.zero).length;
    final palette = _walletPalette();
    final sum = positive.fold<BigInt>(
      BigInt.zero,
      (s, a) => s + a.balanceCents,
    );
    final caption = GlassTypography.bodySm();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (positive.isNotEmpty)
          ClipRRect(
            borderRadius: GlassRadius.roundedPill,
            child: SizedBox(
              height: 12,
              child: Row(
                children: [
                  for (var i = 0; i < positive.length; i++)
                    Expanded(
                      // flex tối thiểu 1 để ví nhỏ vẫn thấy được
                      flex:
                          ((positive[i].balanceCents * BigInt.from(1000)) ~/
                                  sum)
                              .toInt()
                              .clamp(1, 1000),
                      child: ColoredBox(color: palette[i % palette.length]),
                    ),
                ],
              ),
            ),
          ),
        const SizedBox(height: 8),
        for (var i = 0; i < positive.length; i++)
          _legend(
            context,
            palette[i % palette.length],
            positive[i].name,
            positive[i].formattedBalance,
          ),
        for (final a in negative)
          _legend(
            context,
            GlassColors.danger,
            '${a.name} (âm)',
            a.formattedBalance,
            valueColor: GlassColors.danger,
          ),
        if (zero > 0)
          Padding(
            padding: const EdgeInsets.only(top: 4),
            child: Text(
              '$zero ví khác: 0 ₫',
              style: caption.copyWith(color: GlassColors.textMuted),
            ),
          ),
      ],
    );
  }

  Widget _legend(
    BuildContext context,
    Color color,
    String name,
    String value, {
    Color? valueColor,
  }) {
    final caption = GlassTypography.bodySm();
    return Padding(
      padding: const EdgeInsets.only(top: 4),
      child: Row(
        children: [
          Container(
            width: 10,
            height: 10,
            decoration: BoxDecoration(color: color, shape: BoxShape.circle),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              name,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: caption,
            ),
          ),
          Text(
            value,
            style: GlassTypography.labelNumeric(color: valueColor ?? GlassColors.textPrimary),
          ),
        ],
      ),
    );
  }
}
