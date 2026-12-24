import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:finmate/features/transactions/presentation/controllers/data_refresh.dart';
import 'package:go_router/go_router.dart';
import 'package:finmate/core/format/money.dart';
import 'package:finmate/core/network/api_exceptions.dart';
import 'package:finmate/shared/widgets/glass/glass_error_snackbar.dart';
import 'package:finmate/core/theme/glass/glass_colors.dart';
import 'package:finmate/core/theme/glass/glass_typography.dart';
import 'package:finmate/features/auth/presentation/controllers/auth_controller.dart';
import 'package:finmate/features/finance_methods/domain/financial_plan.dart';
import 'package:finmate/features/finance_methods/presentation/controllers/financial_plan_controller.dart';
import 'package:finmate/features/forecast/data/forecast_repository.dart';
import 'package:finmate/features/planning/data/planning_repository.dart';
import 'package:finmate/shared/widgets/glass/glass_app_bar.dart';
import 'package:finmate/shared/widgets/glass/glass_background.dart';
import 'package:finmate/shared/widgets/glass/glass_bottom_dock.dart';
import 'package:finmate/shared/widgets/glass/glass_buttons.dart';
import 'package:finmate/shared/widgets/glass/glass_card.dart';
import 'package:finmate/shared/widgets/glass/glass_text_field.dart';

/// B8 — "Kế hoạch tháng của bạn": bản nháp backend tính từ khảo sát + cách quản lý chính (thu → cố định → chi → dư).
/// Người dùng sửa từng hạn mức (số dư tính lại ngay trên máy), rồi "Áp dụng" để lưu thành ngân sách theo danh mục hoặc "Để sau".
class FinancialPlanScreen extends ConsumerStatefulWidget {
  const FinancialPlanScreen({super.key});

  @override
  ConsumerState<FinancialPlanScreen> createState() => _FinancialPlanScreenState();
}

class _FinancialPlanScreenState extends ConsumerState<FinancialPlanScreen> {
  /// Hạn mức đang sửa theo slug; danh mục chưa sửa dùng hạn mức đề xuất.
  final Map<String, int> _limits = {};
  final Map<String, TextEditingController> _controllers = {};
  bool _applying = false;

  @override
  void dispose() {
    for (final c in _controllers.values) {
      c.dispose();
    }
    super.dispose();
  }

  TextEditingController _controllerFor(FinancialPlanLineEntity line) => _controllers.putIfAbsent(
        line.slug,
        () => TextEditingController(text: formatAmountDigits(BigInt.from(line.limitVnd))),
      );

  void _editLimit(FinancialPlanLineEntity line, String text) {
    final value = parseAmountInput(text, allowZero: true);
    setState(() => _limits[line.slug] = value?.toInt() ?? 0);
  }

  void _toMyMethods() => context.pushReplacement('/finance-methods/my-methods');

  Future<void> _apply(FinancialPlanEntity plan) async {
    final messenger = ScaffoldMessenger.of(context);
    final items = [
      for (final line in plan.categories)
        if ((_limits[line.slug] ?? line.limitVnd) > 0)
          CategoryBudgetItemInput(categoryId: line.categoryId, limitCents: BigInt.from(_limits[line.slug] ?? line.limitVnd)),
    ];
    setState(() => _applying = true);
    try {
      await ref.read(forecastRepositoryProvider).applyCategoryBudgets(items, applyNow: true);
      await ref.read(dataRefreshProvider)(); // màn Ngân sách và "còn được chi" phải thấy hạn mức mới
      if (!mounted) return;
      messenger.showSnackBar(SnackBar(content: Text('Đã áp dụng hạn mức cho ${items.length} danh mục, có hiệu lực ngay tháng này.')));
      await _offerToDropOldLimits(items.map((i) => i.categoryId).toSet());
      if (mounted) _toMyMethods();
    } catch (e) {
      showAppErrorSnackBar(messenger, e);
    } finally {
      if (mounted) setState(() => _applying = false);
    }
  }

  /// Đổi cách quản lý thì các hạn mức đặt theo cách cũ cho danh mục không còn trong kế hoạch mới vẫn nằm đó: hỏi người dùng giữ hay bỏ, không tự xóa.
  Future<void> _offerToDropOldLimits(Set<String> plannedCategoryIds) async {
    try {
      final now = DateTime.now();
      final budgets = await ref.read(planningRepositoryProvider).getBudgets(month: now.month, year: now.year);
      final stale = budgets.categories.where((b) => b.categoryId != null && !plannedCategoryIds.contains(b.categoryId)).toList();
      if (stale.isEmpty || !mounted) return;
      final drop = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          key: const ValueKey('plan-stale-dialog'),
          title: const Text('Hạn mức cũ còn lại'),
          content: Text(
            'Các danh mục sau còn hạn mức từ trước nhưng không có trong kế hoạch mới: ${stale.map((b) => b.category).join(', ')}.\n\nBạn muốn giữ hay bỏ chúng?',
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Giữ lại')),
            FilledButton(key: const ValueKey('plan-stale-drop'), onPressed: () => Navigator.pop(context, true), child: const Text('Bỏ hạn mức cũ')),
          ],
        ),
      );
      if (drop == true) {
        for (final b in stale) {
          await ref.read(planningRepositoryProvider).deleteBudget(b.id);
        }
      }
    } catch (_) {
      // Chỉ là bước dọn thêm: lỗi ở đây không làm hỏng việc áp dụng kế hoạch đã thành công.
    }
  }

  @override
  Widget build(BuildContext context) {
    final async = ref.watch(financialPlanDraftProvider);
    return GlassBackground(
      child: Scaffold(
        backgroundColor: Colors.transparent,
        appBar: glassAppBar(context, title: 'Kế hoạch tháng của bạn'),
        body: SafeArea(
          child: async.when(
            loading: () => const Center(child: CircularProgressIndicator()),
            error: (e, _) => _PlanError(
              error: e,
              onRetry: () => ref.invalidate(financialPlanDraftProvider),
              onIncomeSaved: () => ref.invalidate(financialPlanDraftProvider),
            ),
            data: (plan) => Column(
              children: [
                Expanded(child: _planBody(plan)),
                GlassBottomDock(
                  actions: [
                    GlassGhostButton(
                      key: const ValueKey('plan-later'),
                      label: 'Để sau',
                      onPressed: _applying ? null : _toMyMethods,
                    ),
                    GlassPrimaryButton(
                      key: const ValueKey('plan-apply'),
                      label: 'Áp dụng',
                      loading: _applying,
                      onPressed: _applying ? null : () => _apply(plan),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  /// Gom các dòng cùng nhóm lại gần nhau (nhóm theo thứ tự xuất hiện đầu tiên, trong nhóm giữ thứ tự backend đã sắp theo hạn mức).
  static List<FinancialPlanLineEntity> _grouped(List<FinancialPlanLineEntity> lines) {
    final order = <String?>[];
    for (final l in lines) {
      if (!order.contains(l.groupLabel)) order.add(l.groupLabel);
    }
    return [for (final g in order) ...lines.where((l) => l.groupLabel == g)];
  }

  Widget _planBody(FinancialPlanEntity plan) {
    final surplus = planSurplus(plan, _limits);
    final spend = plan.incomeVnd - surplus;
    // Thâm hụt và mức để dành tính lại theo hạn mức đang sửa; cảnh báo "cố định vượt nhóm" giữ như backend tính.
    final fixedWarnings = plan.warnings.where((w) => w.startsWith('fixed_exceeds_group:'));
    final deficit = surplus < 0;
    final belowTarget = !deficit && surplus < plan.saveTargetVnd;
    // Như backend: đang thiếu thì chỉ báo thiếu; ngoài ra mục tiêu cần nhiều hơn phần dư (tính lại theo hạn mức đang sửa).
    final goalsShort = !deficit && plan.goalsPerMonthVnd > surplus;

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
      children: [
        GlassCard(
          level: 2,
          padding: const EdgeInsets.all(20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _SummaryRow(label: 'Thu nhập mỗi tháng', amount: plan.incomeVnd),
              _SummaryRow(label: 'Khoản cố định', amount: plan.fixedVnd),
              _SummaryRow(label: 'Dự kiến chi (gồm cố định)', amount: spend),
              const Divider(height: 24),
              Text('Cuối tháng dư', style: GlassTypography.bodyMd(color: GlassColors.textSecondary)),
              const SizedBox(height: 4),
              Semantics(
                liveRegion: true,
                child: Text(
                  formatVnd(BigInt.from(surplus)),
                  key: const ValueKey('plan-surplus'),
                  style: GlassTypography.headlineMd(color: deficit ? GlassColors.danger : GlassColors.textPrimary),
                ),
              ),
              if (!deficit && plan.saveTargetVnd > 0) ...[
                const SizedBox(height: 4),
                Text(
                  'Mức nên để dành: ${formatVnd(BigInt.from(plan.saveTargetVnd))}',
                  key: const ValueKey('plan-save-target'),
                  style: GlassTypography.bodySm(color: GlassColors.textSecondary),
                ),
              ],
            ],
          ),
        ),
        for (final warning in [if (deficit) 'deficit', if (belowTarget) 'below_save_target', if (goalsShort) 'goals_exceed_surplus', ...fixedWarnings]) ...[
          const SizedBox(height: 12),
          _WarningNote(
            key: ValueKey('plan-warning-${warning.split(':').first}'),
            text: financialPlanWarningText(warning, plan),
            strong: warning == 'deficit',
          ),
        ],
        if (plan.goals.isNotEmpty) ...[
          const SizedBox(height: 20),
          _GoalsBlock(goals: plan.goals, totalPerMonth: plan.goalsPerMonthVnd),
        ],
        const SizedBox(height: 20),
        Semantics(header: true, child: Text('Hạn mức từng khoản', style: GlassTypography.headlineSm())),
        const SizedBox(height: 4),
        Text(
          'Sửa số nào thấy chưa hợp lý; số dư phía trên tính lại ngay.',
          style: GlassTypography.bodySm(color: GlassColors.textSecondary),
        ),
        if (plan.categories.any((l) => l.isSuggested)) ...[
          const SizedBox(height: 4),
          Text(
            'Đây là gợi ý chia theo cách quản lý bạn đã chọn, chưa phải số bạn khai.',
            key: const ValueKey('plan-suggested-note'),
            style: GlassTypography.bodySm(color: GlassColors.slateAnchor),
          ),
        ],
        const SizedBox(height: 12),
        for (final (i, line) in _grouped(plan.categories).indexed) ...[
          // Cách quản lý có chia nhóm (Bắt buộc/Linh hoạt, phong bì...): hiện tên nhóm khi sang nhóm mới.
          if (line.groupLabel != null && (i == 0 || _grouped(plan.categories)[i - 1].groupLabel != line.groupLabel)) ...[
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Text(line.groupLabel!, key: ValueKey('plan-group-${line.groupLabel}'), style: GlassTypography.labelCaps()),
            ),
          ],
          _LimitRow(
            key: ValueKey('plan-limit-${line.slug}'),
            line: line,
            controller: _controllerFor(line),
            onChanged: (text) => _editLimit(line, text),
          ),
          const SizedBox(height: 16),
        ],
      ],
    );
  }
}

/// Mục tiêu tiết kiệm đang chạy và số cần để dành mỗi tháng; bấm vào mở màn mục tiêu (nơi sửa số tiền, hạn).
class _GoalsBlock extends StatelessWidget {
  final List<FinancialPlanGoalEntity> goals;
  final int totalPerMonth;

  const _GoalsBlock({required this.goals, required this.totalPerMonth});

  @override
  Widget build(BuildContext context) {
    return GlassCard(
      key: const ValueKey('plan-goals'),
      level: 2,
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Semantics(header: true, child: Text('Mục tiêu tiết kiệm', style: GlassTypography.headlineSm())),
          const SizedBox(height: 8),
          for (final g in goals)
            InkWell(
              key: ValueKey('plan-goal-${g.goalId}'),
              onTap: () => context.push('/planning/goals'),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 8),
                child: Row(
                  children: [
                    Expanded(child: Text(g.name, style: GlassTypography.bodyMd())),
                    Text('${formatVnd(BigInt.from(g.requiredPerMonthVnd))}/tháng', style: GlassTypography.bodyMd(color: GlassColors.textSecondary)),
                    const SizedBox(width: 4),
                    Icon(LucideIcons.chevronRight, size: 18, color: GlassColors.textMuted),
                  ],
                ),
              ),
            ),
          const Divider(height: 20),
          _SummaryRow(label: 'Cần để dành mỗi tháng', amount: totalPerMonth),
        ],
      ),
    );
  }
}

class _SummaryRow extends StatelessWidget {
  final String label;
  final int amount;

  const _SummaryRow({required this.label, required this.amount});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        children: [
          Expanded(child: Text(label, style: GlassTypography.bodyMd(color: GlassColors.textSecondary))),
          Text(formatVnd(BigInt.from(amount)), style: GlassTypography.bodyMd()),
        ],
      ),
    );
  }
}

class _WarningNote extends StatelessWidget {
  final String text;
  final bool strong;

  const _WarningNote({super.key, required this.text, required this.strong});

  @override
  Widget build(BuildContext context) {
    return GlassCard(
      level: 1,
      padding: const EdgeInsets.all(16),
      child: Text(text, style: GlassTypography.bodyMd(color: strong ? GlassColors.danger : GlassColors.textPrimary)),
    );
  }
}

/// Một danh mục: tên làm nhãn, ô sửa hạn mức (bàn phím số, tự thêm dấu chấm), ghi chú nếu kế hoạch đã giảm so với mức khai.
class _LimitRow extends StatelessWidget {
  final FinancialPlanLineEntity line;
  final TextEditingController controller;
  final ValueChanged<String> onChanged;

  const _LimitRow({super.key, required this.line, required this.controller, required this.onChanged});

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        GlassTextField(
          controller: controller,
          label: line.name,
          keyboardType: TextInputType.number,
          inputFormatters: [ThousandsSeparatorInputFormatter()],
          onChanged: onChanged,
        ),
        if (line.reducedByVnd > 0) ...[
          const SizedBox(height: 4),
          Text(
            'Đã giảm ${formatVnd(BigInt.from(line.reducedByVnd))} so với mức bạn khai',
            style: GlassTypography.bodySm(color: GlassColors.textSecondary),
          ),
        ],
      ],
    );
  }
}

/// Lỗi tải bản nháp: thiếu thu nhập thì cho nhập ngay tại đây (lưu vào hồ sơ rồi tải lại kế hoạch); chưa chọn cách quản lý thì chỉ đường;
/// lỗi khác thì cho thử lại.
/// Nhập thu nhập hằng tháng ngay trên màn kế hoạch. Lưu qua PATCH /users/me (cùng chỗ màn hồ sơ lưu), không bắt làm lại khảo sát.
class _IncomeForm extends ConsumerStatefulWidget {
  final VoidCallback onSaved;

  const _IncomeForm({required this.onSaved});

  @override
  ConsumerState<_IncomeForm> createState() => _IncomeFormState();
}

class _IncomeFormState extends ConsumerState<_IncomeForm> {
  final _controller = TextEditingController();
  bool _saving = false;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final income = parseAmountInput(_controller.text);
    final messenger = ScaffoldMessenger.of(context);
    if (income == null) {
      messenger.showSnackBar(const SnackBar(content: Text('Hãy nhập một số tiền lớn hơn 0.')));
      return;
    }
    setState(() => _saving = true);
    try {
      final repository = ref.read(authRepositoryProvider);
      final me = await repository.getMe();
      await repository.updateProfile(displayName: me.displayName, monthlyIncomeCents: income.toInt());
      widget.onSaved();
    } catch (e) {
      showAppErrorSnackBar(messenger, e);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.all(24),
      children: [
        Text('Cần biết thu nhập hằng tháng của bạn để lập kế hoạch.', style: GlassTypography.bodyMd()),
        const SizedBox(height: 16),
        GlassTextField(
          key: const ValueKey('plan-income'),
          controller: _controller,
          label: 'Mỗi tháng bạn thực nhận khoảng bao nhiêu?',
          hintText: 'Ví dụ: 10.000.000',
          keyboardType: TextInputType.number,
          inputFormatters: [ThousandsSeparatorInputFormatter()],
        ),
        const SizedBox(height: 16),
        GlassPrimaryButton(
          key: const ValueKey('plan-save-income'),
          label: 'Lưu và lập kế hoạch',
          loading: _saving,
          onPressed: _saving ? null : _save,
        ),
      ],
    );
  }
}

class _PlanError extends StatelessWidget {
  final Object error;
  final VoidCallback onRetry;
  final VoidCallback onIncomeSaved;

  const _PlanError({required this.error, required this.onRetry, required this.onIncomeSaved});

  @override
  Widget build(BuildContext context) {
    final code = error is ApiException ? (error as ApiException).code : null;
    if (code == 'FINANCE_PLAN_NO_INCOME') return _IncomeForm(onSaved: onIncomeSaved);
    final (message, action) = switch (code) {
      'FINANCE_PLAN_NO_ACTIVE_METHOD' => (
          'Hãy chọn một cách quản lý tài chính trước.',
          GlassPrimaryButton(
            key: const ValueKey('plan-choose-method'),
            label: 'Chọn cách quản lý',
            onPressed: () => context.push('/finance-methods'),
          ),
        ),
      _ => (errorMessage(error), GlassSecondaryButton(label: 'Thử lại', onPressed: onRetry)),
    };
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(message, textAlign: TextAlign.center, style: GlassTypography.bodyMd()),
            const SizedBox(height: 16),
            action,
          ],
        ),
      ),
    );
  }
}
