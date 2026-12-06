import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:finmate/core/theme/glass/glass_colors.dart';
import 'package:finmate/core/format/money.dart';
import 'package:finmate/core/theme/app_colors.dart';
import 'package:finmate/core/theme/glass/glass_typography.dart';
import 'package:finmate/features/safe_spend/domain/safe_spend.dart';

Future<void> showSafeSpendBreakdown(BuildContext context, SafeSpendEntity data) => showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => SafeArea(child: SingleChildScrollView(child: SafeSpendBreakdown(data: data))),
    );

/// Cách ra con số chi an toàn (BR-SAFE-20): từng khoản, số ngày, mức đang chặn và tiết kiệm dự kiến.
class SafeSpendBreakdown extends StatelessWidget {
  final SafeSpendEntity data;

  const SafeSpendBreakdown({super.key, required this.data});

  @override
  Widget build(BuildContext context) {
    final saving = data.expectedSavingCents;
    final largest = data.deductions.entries.reduce((a, b) => b.value > a.value ? b : a);
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Cách tính chi an toàn', style: GlassTypography.headlineLg()),
          const SizedBox(height: 12),
          _row('Thu nhập tháng', data.incomeCents),
          _row('Trả nợ trong tháng', data.debtCents, minus: true),
          _row('Chi cố định', data.fixedCents, minus: true),
          _row('Khoản không đều (quy theo tháng)', data.irregularCents, minus: true),
          _row('Tiết kiệm', data.savingCents, minus: true),
          const Divider(),
          _row('Tiền tự do để chi trong tháng', data.freeCents),
          if (data.limitedByBudget) _row('Giới hạn theo ngân sách bạn đặt', data.poolCents),
          _row('Đã chi sinh hoạt trước hôm nay', data.livingSpentCents),
          _row('Trần theo số dư ví (${data.daysToIncome} ngày tới kỳ thu nhập)', data.cashCapCents),
          const SizedBox(height: 8),
          Text('Còn ${data.daysLeft} / ${data.daysInMonth} ngày trong tháng', style: GlassTypography.bodySm()),
          if (data.monthRemainingLine case final line?) _note(line),
          if (data.status != 'shortfall') _note('Mỗi ngày không vượt quá phần chia đều cho cả tháng.'),
          if (data.binding == 'plan') _note('Đang tính theo phần tiền tự do chia theo ngày'),
          if (data.binding == 'cash') _note('Đang giới hạn theo số dư trong ví'),
          if (data.status == 'shortfall') ...[
            _warning(data.shortfallLine),
            if (data.limitedByBudget) _warning('Ngân sách bạn đặt không đủ cho các khoản bắt buộc.'),
            if (largest.value > BigInt.zero) _note('Khoản lớn nhất: ${costGroupLabels[largest.key]} ${formatVnd(largest.value)}'),
          ],
          if (saving != null) ...[
            const SizedBox(height: 12),
            Text(
              '${saving < BigInt.zero ? 'Dự kiến thiếu ${formatVnd(-saving)}' : 'Dự kiến để dành ${formatVnd(saving)}'}'
              '${data.expectedSavingIsReference ? ' (tham khảo)' : ''}',
              style: GlassTypography.labelNumeric(),
            ),
            if (data.savingCents > BigInt.zero && saving < data.savingCents)
              _warning('Con số này ít hơn mức bạn định để dành (${formatVnd(data.savingCents)}).'),
          ],
          if (data.warnings.contains('possible_duplicate_debt'))
            _warning('Một khoản vay trùng với một kỳ trả góp nên chỉ trừ một lần. Nếu là hai khoản khác nhau, hãy kiểm tra lại.'),
          if (data.warnings.contains('undated_loans')) _warning('Có khoản đi vay chưa đặt hạn trả nên chưa được trừ.'),
          const SizedBox(height: 16),
          // Có số rồi thì thẻ không còn nút khai: đây là đường quay lại sửa các câu trả lời
          OutlinedButton(
            style: OutlinedButton.styleFrom(foregroundColor: GlassColors.slateAnchor),
            onPressed: () {
              final router = GoRouter.of(context); // lấy trước khi đóng bảng
              Navigator.pop(context); // bảng giữ số cũ, không để lại phía sau màn khai
              router.push('/cost-setup');
            },
            child: const Text('Sửa các khoản'),
          ),
        ],
      ),
    );
  }

  Widget _row(String label, BigInt amount, {bool minus = false}) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 3),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(child: Text(label, style: GlassTypography.bodySm())),
            const SizedBox(width: 12),
            Text('${minus && amount > BigInt.zero ? '− ' : ''}${formatVnd(amount)}', style: GlassTypography.labelNumeric()),
          ],
        ),
      );

  Widget _note(String text) => Padding(padding: const EdgeInsets.only(top: 6), child: Text(text, style: GlassTypography.bodySm()));

  Widget _warning(String text) => Padding(
        padding: const EdgeInsets.only(top: 6),
        child: Text(text, style: GlassTypography.bodySm(color: AppColors.dangerFg)),
      );
}
