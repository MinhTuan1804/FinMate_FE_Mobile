import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:finmate/core/theme/glass/glass_colors.dart';
import 'package:finmate/core/theme/glass/glass_typography.dart';
import 'package:finmate/features/finance_methods/domain/finance_method.dart';
import 'package:finmate/features/safe_spend/presentation/widgets/safe_spend_breakdown_sheet.dart';

/// Việc cần làm khi server không đưa số chi an toàn (BR-SAFE-10). Trang chủ và Kế hoạch dùng chung để nói cùng một câu.
class SafeSpendPrompt extends StatelessWidget {
  final String message;
  final String action;
  final void Function(BuildContext context) onAction;

  const SafeSpendPrompt._(this.message, this.action, this.onAction);

  /// Null khi đã có số, hoặc server không cho biết lý do (bản cũ).
  static SafeSpendPrompt? of(SpendableEntity spendable) {
    if (spendable.safeTodayCents != null) return null;
    final safe = spendable.safeSpend;
    return switch (spendable.safeTodayBasis) {
      // Mỗi nhóm còn thiếu là một câu trên màn khai; BR-SAFE-10 buộc nêu tên các nhóm đó
      'incomplete' => SafeSpendPrompt._(
          'Trả lời ${safe?.missingGroups.length ?? 'vài'} câu để biết hôm nay nên tiêu bao nhiêu: ${safe?.missingLabel ?? ''}',
          'Trả lời ngay',
          (c) => c.push('/cost-setup')),
      'shortfall' when safe != null =>
        SafeSpendPrompt._(safe.shortfallLine, 'Xem cách tính', (c) => showSafeSpendBreakdown(c, safe)),
      'no_income' => SafeSpendPrompt._('Khai thu nhập để biết mức chi an toàn', 'Khai thu nhập', (c) => c.push('/profile')),
      _ => null,
    };
  }

  /// Đã chọn cách quản lý (server trả goalMode) nhưng chưa áp dụng hạn mức nào cho tháng này: nhắc mở kế hoạch tháng. Khác [of]:
  /// không thay cho con số chi an toàn mà đi kèm nó, nên không dùng khi server không đưa số (khi đó [of] nói việc cần làm trước).
  static SafeSpendPrompt? applyPlan(SpendableEntity spendable, {required bool hasBudgets}) {
    if (spendable.safeTodayCents == null || spendable.goalMode == null || hasBudgets) return null;
    return SafeSpendPrompt._(
        'Bạn đã chọn cách quản lý nhưng chưa áp dụng hạn mức cho tháng này.', 'Xem kế hoạch tháng', (c) => c.push('/finance-methods/plan'));
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(message, style: GlassTypography.bodySm()),
        const SizedBox(height: 8),
        OutlinedButton(
          style: OutlinedButton.styleFrom(foregroundColor: GlassColors.slateAnchor),
          onPressed: () => onAction(context),
          child: Text(action),
        ),
      ],
    );
  }
}
