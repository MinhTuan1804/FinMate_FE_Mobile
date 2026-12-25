import 'package:flutter/material.dart';
import 'package:finmate/features/survey/presentation/controllers/survey_controller.dart';
import 'package:finmate/features/notifications/presentation/notification_capture_scope.dart';
import 'package:finmate/features/transactions/presentation/widgets/notification_access_card.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:finmate/core/database/pending_totals.dart';
import 'package:finmate/core/format/money.dart';
import 'package:finmate/core/theme/glass/glass_colors.dart';
import 'package:finmate/core/theme/glass/glass_radius.dart';
import 'package:finmate/core/theme/glass/glass_typography.dart';
import 'package:finmate/features/accounts/domain/financial_account.dart';
import 'package:finmate/features/accounts/presentation/controllers/accounts_controller.dart';
import 'package:finmate/features/analytics/presentation/reports_providers.dart';
import 'package:finmate/features/assistant/presentation/widgets/assistant_prompt_bar.dart';
import 'package:finmate/features/auth/presentation/controllers/auth_controller.dart';
import 'package:finmate/features/finance_methods/presentation/controllers/finance_methods_controller.dart';
import 'package:finmate/features/planning/presentation/controllers/planning_controller.dart';
import 'package:finmate/features/safe_spend/presentation/widgets/safe_spend_breakdown_sheet.dart';
import 'package:finmate/features/safe_spend/presentation/widgets/safe_spend_prompt.dart';
import 'package:finmate/features/transactions/domain/entities/transaction_entity.dart';
import 'package:finmate/features/transactions/presentation/controllers/transaction_controller.dart';
import 'package:finmate/features/transactions/presentation/widgets/create_transaction_bottom_sheet.dart';
import 'package:finmate/shared/widgets/glass/glass_background.dart';
import 'package:finmate/shared/widgets/glass/main_bottom_nav.dart';
import 'package:finmate/shared/widgets/glass/glass_card.dart';
import 'package:finmate/shared/widgets/glass/glass_circular_progress.dart';
import 'package:finmate/shared/widgets/glass/glass_transaction_row.dart';

/// Ví đang được chọn qua chip trên Trang chủ; null = "Tất cả" (tổng mọi ví, hành vi mặc định
/// trước đây). Issue D (2026-11-13): trước đây chip chỉ trang trí, không đổi số liệu nào cả.
final homeSelectedAccountProvider = StateProvider.autoDispose<String?>(
  (ref) => null,
);

class HomeScreen extends ConsumerWidget {
  const HomeScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final user = ref.watch(authControllerProvider).value;
    final txState = ref.watch(transactionControllerProvider);

    return GlassBackground(
      child: Scaffold(
        backgroundColor: Colors.transparent,
        body: SafeArea(
          child: SingleChildScrollView(
            padding: const EdgeInsets.symmetric(
              horizontal: 20.0,
              vertical: 16.0,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('Xin chào,', style: GlassTypography.bodyMd()),
                          const SizedBox(height: 2),
                          Text(
                            user?.displayName ?? 'Bạn của FinMate',
                            style: GlassTypography.headlineLg(),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ],
                      ),
                    ),
                    Row(
                      children: [
                        IconButton(
                          tooltip: 'Thông báo',
                          icon: Icon(
                            LucideIcons.bell,
                            size: 22,
                            color: GlassColors.textPrimary,
                          ),
                          onPressed: () => context.push('/notifications'),
                        ),
                        IconButton(
                          tooltip: 'Hồ sơ và cài đặt',
                          icon: Icon(
                            LucideIcons.circleUser,
                            size: 24,
                            color: GlassColors.textPrimary,
                          ),
                          onPressed: () => context.push('/profile'),
                        ),
                      ],
                    ),
                  ],
                ),
                // Thiếu quyền thì không tự theo dõi được: nói ngay ở trang chủ, không đợi người dùng mở màn Giao dịch.
                if (ref.watch(notificationAccessEnabledProvider).valueOrNull == false)
                  NotificationAccessCard(
                    margin: const EdgeInsets.only(top: 12),
                    onOpenSettings: () => ref.read(notificationBridgeProvider).openNotificationAccessSettings(),
                  ),
                const SizedBox(height: 16),
                _AccountChipRow(),
                const SizedBox(height: 16),
                _buildBalanceCard(context, ref),
                const SizedBox(height: 16),
                const AssistantPromptBar(),
                const SizedBox(height: 16),
                _buildSafeToSpendCard(context, ref),
                const SizedBox(height: 16),
                _buildQuickActions(context),
                const SizedBox(height: 16),
                // Thoát app giữa chuỗi thiết lập thì khảo sát vẫn 'pending' trên server: dẫn lại từ đây.
                _buildMethodShortcut(context, surveyPending: ref.watch(surveyControllerProvider).valueOrNull?.isPending ?? false),
                const SizedBox(height: 24),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      'GIAO DỊCH GẦN ĐÂY',
                      style: GlassTypography.labelCaps(),
                    ),
                    TextButton(
                      onPressed: () => context.push('/transactions'),
                      child: Text(
                        'Xem tất cả',
                        style: GlassTypography.bodyMd(
                          color: GlassColors.accentSkyBlue,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                txState.when(
                  loading: () => const Center(
                    child: Padding(
                      padding: EdgeInsets.all(20.0),
                      child: CircularProgressIndicator(),
                    ),
                  ),
                  error: (_, __) => Text(
                    'Không thể tải giao dịch',
                    style: GlassTypography.bodyMd(),
                  ),
                  data: (transactions) {
                    final recents = transactions.take(4).toList();
                    if (recents.isEmpty) {
                      return GlassCard(
                        child: Center(
                          child: Text(
                            'Chưa có giao dịch nào. Hãy bấm "Ghi chép" để thêm giao dịch đầu tiên!',
                            textAlign: TextAlign.center,
                            style: GlassTypography.bodyMd(),
                          ),
                        ),
                      );
                    }
                    final accountNames = {
                      for (final a in ref.watch(accountsControllerProvider).valueOrNull ?? const <FinancialAccount>[]) a.id: a.name,
                    };
                    return GlassCard(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 16,
                        vertical: 4,
                      ),
                      child: Column(
                        children: [for (final tx in recents) _buildTransactionRow(tx, accountNames)],
                      ),
                    );
                  },
                ),
              ],
            ),
          ),
        ),
        bottomNavigationBar: const MainBottomNav(currentIndex: 0),
      ),
    );
  }

  Widget _buildBalanceCard(BuildContext context, WidgetRef ref) {
    final accounts = ref.watch(accountsControllerProvider);
    final selectedAccountId = ref.watch(homeSelectedAccountProvider);
    final summary = ref.watch(
      monthlySummaryForAccountProvider(selectedAccountId),
    );

    final selectedAccount = accounts.valueOrNull
        ?.where((a) => a.id == selectedAccountId)
        .firstOrNull;
    // Giao dịch chờ đồng bộ chưa có trong số của server: cộng tạm
    final pending = ref.watch(pendingTotalsProvider).valueOrNull;
    final balanceText = accounts.when(
      data: (list) => formatVnd(
        (selectedAccount?.balanceCents ??
                list.fold<BigInt>(BigInt.zero, (sum, a) => sum + a.balanceCents)) +
            (pending?.balanceFor(selectedAccount?.id) ?? BigInt.zero),
      ),
      loading: () => '...',
      error: (_, __) => '—',
    );
    final hasNoAccount = accounts.valueOrNull?.isEmpty ?? false;
    final hasError = accounts.hasError || summary.hasError;
    final income = summary.valueOrNull == null
        ? '—'
        : '+${formatVnd(summary.value!.totalIncomeCents + (pending?.incomeFor(selectedAccountId) ?? BigInt.zero))}';
    final expense = summary.valueOrNull == null
        ? '—'
        : '-${formatVnd(summary.value!.totalSpentCents + (pending?.spentFor(selectedAccountId) ?? BigInt.zero))}';

    void openNetWorth() => context.push('/net-worth');

    final card = GlassCard(
      level: 2,
      borderRadius: GlassRadius.roundedCardLarge,
      padding: const EdgeInsets.all(22),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          AnimatedSwitcher(
            duration: const Duration(milliseconds: 220),
            child: Column(
              key: ValueKey(selectedAccountId),
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  selectedAccount == null
                      ? 'TỔNG TÀI SẢN KHẢ DỤNG'
                      : 'SỐ DƯ · ${selectedAccount.name.toUpperCase()}',
                  style: GlassTypography.labelCaps(),
                ),
                const SizedBox(height: 8),
                Text(balanceText, style: GlassTypography.displayHero()),
                if ((pending?.count ?? 0) > 0) ...[
                  const SizedBox(height: 4),
                  Text(
                    'Tạm tính · gồm ${pending!.count} giao dịch chờ đồng bộ',
                    style: GlassTypography.bodySm(color: GlassColors.warning),
                  ),
                ],
                if (hasNoAccount) ...[
                  const SizedBox(height: 4),
                  Text(
                    'Bạn chưa có tài khoản. Bấm "Ghi chép" để tạo ví đầu tiên.',
                    style: GlassTypography.bodySm(),
                  ),
                ],
                const SizedBox(height: 18),
                Divider(height: 1, color: GlassColors.glassBorder),
                const SizedBox(height: 16),
                Row(
                  children: [
                    Expanded(
                      child: _flowItem(
                        'Thu nhập',
                        income,
                        LucideIcons.arrowDownLeft,
                        GlassColors.success,
                      ),
                    ),
                    Expanded(
                      child: _flowItem(
                        'Chi tiêu',
                        expense,
                        LucideIcons.arrowUpRight,
                        GlassColors.danger,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          if (hasError)
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton(
                onPressed: () {
                  ref.invalidate(monthlySummaryForAccountProvider);
                  ref.read(accountsControllerProvider.notifier).load();
                },
                child: Text(
                  'Thử lại',
                  style: GlassTypography.bodyMd(
                    color: GlassColors.accentSkyBlue,
                  ),
                ),
              ),
            ),
          const SizedBox(height: 8),
          Align(
            alignment: Alignment.centerRight,
            child: TextButton.icon(
              onPressed: openNetWorth,
              iconAlignment: IconAlignment.end,
              icon: Icon(LucideIcons.chevronRight, size: 16, color: GlassColors.slateAnchor),
              label: Text(
                'Xem tài sản ròng',
                style: GlassTypography.bodyMd(color: GlassColors.slateAnchor),
              ),
            ),
          ),
          Align(
            alignment: Alignment.centerRight,
            child: Text('Số tiền thực sự của bạn sau khi trừ nợ', style: GlassTypography.bodySm()),
          ),
        ],
      ),
    );
    // Chạm cả thẻ cũng mở; trình đọc màn hình và bàn phím đi qua nút "Xem tài sản ròng" trong thẻ.
    return GestureDetector(onTap: openNetWorth, excludeFromSemantics: true, child: card);
  }

  Widget _flowItem(String label, String value, IconData icon, Color color) {
    return Row(
      children: [
        Container(
          padding: const EdgeInsets.all(8),
          decoration: BoxDecoration(
            color: color.withValues(alpha: 0.12),
            shape: BoxShape.circle,
          ),
          child: Icon(icon, size: 16, color: color),
        ),
        const SizedBox(width: 10),
        Flexible(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(label, style: GlassTypography.bodySm()),
              Text(
                value,
                overflow: TextOverflow.ellipsis,
                style: GlassTypography.labelNumeric(color: color),
              ),
            ],
          ),
        ),
      ],
    );
  }

  /// "Chi an toàn hôm nay": số và trạng thái đều do server tính theo BR-SAFE; app chỉ hiển thị.
  Widget _buildSafeToSpendCard(BuildContext context, WidgetRef ref) {
    final async = ref.watch(spendableProvider);
    return async.when(
      loading: () => const SizedBox.shrink(),
      error: (_, __) => const SizedBox.shrink(),
      data: (s) {
        final safe = s.safeSpend;
        final safeToday = s.safeTodayCents;
        if (safeToday == null) {
          // BR-SAFE-10: không có con số "an toàn" thì nói việc cần làm
          final prompt = SafeSpendPrompt.of(s);
          return prompt == null ? const SizedBox.shrink() : _safeSpendPromptCard(prompt);
        }
        // Ngân sách chưa tải xong thì coi như đã có, để khỏi nhắc nhầm trong lúc chờ.
        final planning = ref.watch(planningControllerProvider).valueOrNull;
        final hasBudgets = planning == null || planning.overallBudget != null || planning.categoryBudgets.isNotEmpty;
        final applyPlan = SafeSpendPrompt.applyPlan(s, hasBudgets: hasBudgets);
        final notes = [
          if (safe?.monthRemainingLine case final line?) line,
          if (safe?.limitedByBudget ?? false) 'Theo ngân sách bạn đặt',
          if (safe?.binding == 'cash') 'Đang giới hạn theo số dư',
        ];
        // Vòng tròn = đã chi hôm nay ÷ mức hôm nay, sang ngày mới về 0.
        final overMonth = safeToday <= BigInt.zero;
        final perDay = overMonth ? BigInt.zero : safeToday;
        final spentToday = s.spentTodayCents + (ref.watch(pendingTotalsProvider).valueOrNull?.todaySpent ?? BigInt.zero);
        final percentUsed = overMonth
            ? 100.0
            : (spentToday.toDouble() / safeToday.toDouble() * 100);

        return GlassCard(
          key: const ValueKey('safe-spend-card'),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Chi an toàn hôm nay',
                      style: GlassTypography.labelCaps(),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      formatVnd(perDay),
                      style: GlassTypography.headlineLg(),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      overMonth
                          ? 'Tháng này đã chi vượt mức. Đã chi hôm nay: ${formatVnd(spentToday)}'
                          : 'Đã chi hôm nay: ${formatVnd(spentToday)}',
                      style: GlassTypography.bodySm(),
                    ),
                    for (final note in notes) ...[
                      const SizedBox(height: 2),
                      Text(note, style: GlassTypography.bodySm()),
                    ],
                    if (safe != null)
                      TextButton(
                        style: TextButton.styleFrom(padding: EdgeInsets.zero),
                        onPressed: () => showSafeSpendBreakdown(context, safe),
                        child: const Text('Xem cách tính'),
                      ),
                    if (applyPlan != null) ...[
                      const SizedBox(height: 8),
                      KeyedSubtree(key: const ValueKey('safe-spend-apply-plan'), child: applyPlan),
                    ],
                  ],
                ),
              ),
              GlassCircularProgress(
                percent: percentUsed,
                center: Text(
                  '${percentUsed.round()}%',
                  style: GlassTypography.labelNumeric(),
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _safeSpendPromptCard(SafeSpendPrompt prompt) {
    return GlassCard(
      key: const ValueKey('safe-spend-card'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Chi an toàn hôm nay', style: GlassTypography.labelCaps()),
          const SizedBox(height: 6),
          prompt,
        ],
      ),
    );
  }

  Widget _buildQuickActions(BuildContext context) {
    return Row(
      children: [
        _buildActionItem(
          context,
          icon: LucideIcons.notebookPen,
          label: 'Ghi chép',
          onTap: () => CreateTransactionBottomSheet.show(context),
          highlight: true,
        ),
        // Kế hoạch / Báo cáo / Lịch sử đã có ở thanh điều hướng dưới nên không lặp lại ở đây; thay bằng các màn khó tìm hơn.
        _buildActionItem(
          context,
          icon: LucideIcons.users,
          label: 'Nhóm tài chính',
          onTap: () => context.push('/groups'),
        ),
        _buildActionItem(
          context,
          icon: LucideIcons.chartLine,
          label: 'Dự báo',
          onTap: () => context.push('/forecast'),
        ),
        _buildActionItem(
          context,
          icon: LucideIcons.lifeBuoy,
          label: 'Hỗ trợ',
          onTap: () => context.push('/support'),
        ),
      ],
    );
  }

  Widget _buildActionItem(
    BuildContext context, {
    required IconData icon,
    required String label,
    required VoidCallback onTap,
    bool highlight = false,
  }) {
    return Expanded(
      child: Semantics(
        button: true,
        label: label,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: onTap,
          child: Column(
            children: [
              Container(
                width: 54,
                height: 54,
                decoration: BoxDecoration(
                  // Ô phụ: nền xanh nhạt + viền mảnh để thấy rõ khung (secondarySurface gần trùng màu nền thẻ nên mất khung).
                  color: highlight
                      ? GlassColors.ink
                      : GlassColors.activeFill,
                  borderRadius: BorderRadius.circular(16),
                  border: highlight
                      ? null
                      : Border.all(color: GlassColors.activeBorder),
                ),
                child: Icon(
                  icon,
                  size: 22,
                  color: highlight
                      ? GlassColors.onInk
                      : GlassColors.activeFg,
                ),
              ),
              const SizedBox(height: 8),
              // Một dòng, tự thu nhỏ chữ khi hẹp ("Nhóm tài chính" dài hơn các nhãn khác).
              FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  label,
                  maxLines: 1,
                  style: GlassTypography.bodySm(
                    color: GlassColors.textPrimary,
                  ).copyWith(fontWeight: FontWeight.w600),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  // Luồng 2 (B1 hub): lối tắt "Xem phương pháp" -> B5 Cách quản lý của tôi. Trước đây Trang chủ
  // không có đường nào tới B5 ngoài việc đi vòng qua Hồ sơ -> "Cách quản lý tài chính" (B4).
  Widget _buildMethodShortcut(BuildContext context, {required bool surveyPending}) {
    return InkWell(
      borderRadius: GlassRadius.roundedCard,
      onTap: () => context.push(surveyPending ? '/survey' : '/finance-methods/my-methods'),
      child: GlassCard(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        child: Row(
          children: [
            Container(
              width: 40,
              height: 40,
              decoration: BoxDecoration(
                color: GlassColors.secondarySurface,
                shape: BoxShape.circle,
              ),
              child: Icon(
                LucideIcons.wallet,
                size: 20,
                color: GlassColors.slateAnchor,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    surveyPending ? 'Hoàn thiện thiết lập' : 'Cách quản lý của bạn',
                    style: GlassTypography.bodyLg(
                      color: GlassColors.textPrimary,
                    ).copyWith(fontWeight: FontWeight.w600),
                  ),
                  Text(
                    surveyPending ? 'Trả lời khảo sát để nhận kế hoạch phù hợp' : 'Xem phương pháp và các hũ đang dùng',
                    style: GlassTypography.bodySm(),
                  ),
                ],
              ),
            ),
            Icon(
              LucideIcons.chevronRight,
              size: 18,
              color: GlassColors.textMuted,
            ),
          ],
        ),
      ),
    );
  }

  /// Tên hiển thị ưu tiên: description → merchantName → tên ví (tra [accountNames] theo
  /// tx.accountId) → categoryName → fallback cuối truyền riêng cho từng nhánh (giao dịch thường
  /// vs. chuyển khoản nội bộ).
  String _displayTitle(TransactionEntity tx, Map<String, String> accountNames, String fallback) {
    if (tx.description.isNotEmpty) return tx.description;
    if ((tx.merchantName ?? '').isNotEmpty) return tx.merchantName!;
    final accountName = accountNames[tx.accountId];
    if (accountName != null && accountName.isNotEmpty) return accountName;
    if ((tx.categoryName ?? '').isNotEmpty) return tx.categoryName!;
    return fallback;
  }

  Widget _buildTransactionRow(TransactionEntity tx, Map<String, String> accountNames) {
    if (tx.isInternalTransfer) {
      return GlassTransactionRow(
        icon: LucideIcons.arrowLeftRight,
        iconColor: GlassColors.slateAnchor,
        title: _displayTitle(tx, accountNames, 'Chuyển tiền nội bộ'),
        subtitle: 'Nội bộ - Không tính chi tiêu',
        amountText: tx.formattedAmount,
        isExpense: false,
      );
    }
    final isExpense = tx.type == TransactionType.expense;
    return GlassTransactionRow(
      icon: isExpense ? LucideIcons.arrowDownLeft : LucideIcons.arrowUpRight,
      iconColor: isExpense ? GlassColors.danger : GlassColors.success,
      title: _displayTitle(tx, accountNames, 'Giao dịch'),
      subtitle: tx.categoryName ?? 'Chung',
      amountText: '${isExpense ? '-' : '+'}${tx.formattedAmount}',
      isExpense: isExpense,
    );
  }

  // idx == -1: nút "Quét QR" nổi giữa thanh nav (không phải 1 trong 4 tab thường).
}

/// Dãy chip tài khoản — bấm một ví để lọc Số dư + Thu nhập/Chi tiêu ở Balance Card theo đúng ví
/// đó (Issue D, 2026-11-13: trước đây chỉ trang trí, bấm không đổi số liệu gì). Chip "Tất cả" đưa
/// về hành vi mặc định (tổng mọi ví).
class _AccountChipRow extends ConsumerWidget {
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final accounts = ref.watch(accountsControllerProvider);
    final list = accounts.valueOrNull ?? const <FinancialAccount>[];
    if (list.isEmpty) return const SizedBox.shrink();

    final selected = ref.watch(homeSelectedAccountProvider);

    Widget chip({
      required VoidCallback onTap,
      required Widget child,
      required bool isSelected,
    }) => GestureDetector(
      onTap: onTap,
      child: Container(
        // ListView ngang cao 44 ép chip cao 44: canh giữa để chữ không dính phía trên
        alignment: Alignment.center,
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        decoration: BoxDecoration(
          color: isSelected ? GlassColors.activeFill : GlassColors.glassFill,
          borderRadius: GlassRadius.roundedPill,
          border: Border.all(
            color: isSelected
                ? GlassColors.activeBorder
                : GlassColors.glassBorder,
          ),
        ),
        child: child,
      ),
    );

    return SizedBox(
      height: 44,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        itemCount: list.length + 1,
        separatorBuilder: (_, __) => const SizedBox(width: 8),
        itemBuilder: (context, i) {
          if (i == 0) {
            final isSelected = selected == null;
            return chip(
              onTap: () =>
                  ref.read(homeSelectedAccountProvider.notifier).state = null,
              isSelected: isSelected,
              child: Text(
                'Tất cả',
                style: GlassTypography.bodySm(
                  color: isSelected
                      ? GlassColors.activeFg
                      : GlassColors.textSecondary,
                ).copyWith(fontWeight: FontWeight.w600),
              ),
            );
          }
          final account = list[i - 1];
          final isSelected = account.id == selected;
          return chip(
            onTap: () => ref.read(homeSelectedAccountProvider.notifier).state =
                isSelected ? null : account.id,
            isSelected: isSelected,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  account.name,
                  style: GlassTypography.bodySm(
                    color: isSelected
                        ? GlassColors.activeFg
                        : GlassColors.textSecondary,
                  ).copyWith(fontWeight: FontWeight.w600),
                ),
                const SizedBox(width: 6),
                Text(
                  formatVnd(account.balanceCents + (ref.watch(pendingTotalsProvider).valueOrNull?.balanceFor(account.id) ?? BigInt.zero)),
                  style: GlassTypography.labelNumeric(
                    color: isSelected
                        ? GlassColors.activeFg
                        : GlassColors.textPrimary,
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }
}
