import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:finmate/core/format/money.dart';
import 'package:finmate/core/network/api_exceptions.dart';
import 'package:finmate/core/theme/glass/glass_colors.dart';
import 'package:finmate/core/theme/glass/glass_radius.dart';
import 'package:finmate/core/theme/glass/glass_typography.dart';
import 'package:finmate/features/net_worth/data/net_worth_repository.dart';
import 'package:finmate/features/net_worth/domain/net_worth.dart';
import 'package:finmate/shared/widgets/glass/glass_app_bar.dart';
import 'package:finmate/shared/widgets/glass/glass_background.dart';
import 'package:finmate/shared/widgets/glass/glass_card.dart';
import 'package:finmate/shared/widgets/glass/glass_loading_spinner.dart';

const _excludedNote = 'Chưa tính: mục tiêu tiết kiệm (tiền vẫn nằm trong ví), quỹ nhóm, lãi chưa trả, '
    'tài sản khác như vàng hay bất động sản.';

String _loanDetail(NetWorthLine loan) => [
      if (loan.counterparty?.isNotEmpty ?? false) loan.counterparty!,
      loan.dueDate == null ? 'Không có hạn' : 'Hạn ${DateFormat('dd/MM/yyyy').format(loan.dueDate!)}',
    ].join(' · ');

/// Tài sản ròng = tổng tài sản − tổng nợ, kèm từng khoản. Chỉ để xem.
class NetWorthScreen extends ConsumerWidget {
  const NetWorthScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return GlassBackground(
      child: Scaffold(
        backgroundColor: Colors.transparent,
        appBar: glassAppBar(context, title: 'Tài sản ròng'),
        body: SafeArea(
          child: ref.watch(netWorthProvider).when(
                loading: () => const GlassLoadingSpinner(),
                error: (e, _) => Center(
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(errorMessage(e), textAlign: TextAlign.center, style: GlassTypography.bodyMd()),
                        TextButton(onPressed: () => ref.invalidate(netWorthProvider), child: const Text('Thử lại')),
                      ],
                    ),
                  ),
                ),
                data: (data) => RefreshIndicator(
                  onRefresh: () => ref.refresh(netWorthProvider.future),
                  child: ListView(
                    physics: const AlwaysScrollableScrollPhysics(),
                    padding: const EdgeInsets.fromLTRB(16, 12, 16, 32),
                    children: [
                      if (data.isEmpty)
                        GlassCard(
                          child: Text(
                            'Chưa có gì để tính. Thêm ví, khoản vay hoặc khoản trả góp để xem tài sản ròng.',
                            textAlign: TextAlign.center,
                            style: GlassTypography.bodyMd(),
                          ),
                        )
                      else
                        ..._content(data),
                      const SizedBox(height: 16),
                      Text(_excludedNote, style: GlassTypography.bodySm()),
                    ],
                  ),
                ),
              ),
        ),
      ),
    );
  }

  List<Widget> _content(NetWorthEntity data) => [
        _Hero(data),
        if (data.hasDuplicateDebt) ...[const SizedBox(height: 12), const _DuplicateWarning()],
        const SizedBox(height: 20),
        Text('TÀI SẢN', style: GlassTypography.labelCaps()),
        const SizedBox(height: 8),
        _Group('Số dư ví', data.walletsCents, [
          for (final wallet in data.wallets) _Item(name: wallet.name, amountCents: wallet.amountCents),
        ]),
        const SizedBox(height: 12),
        _Group('Cho vay còn phải thu', data.receivablesCents, [
          for (final loan in data.receivables)
            _Item(name: loan.name, amountCents: loan.amountCents, detail: _loanDetail(loan)),
        ]),
        const SizedBox(height: 20),
        Text('NỢ', style: GlassTypography.labelCaps()),
        const SizedBox(height: 8),
        _Group('Khoản đi vay', data.loanDebtCents, [
          for (final debt in data.loanDebts)
            _Item(
              key: ValueKey('loan-debt-${debt.line.id}'),
              name: debt.line.name,
              amountCents: debt.line.amountCents,
              detail: _loanDetail(debt.line),
              excludedReason: debt.counted ? null : _excludedReason(data.installmentName(debt.duplicateOfRecurringItemId)),
            ),
        ]),
        const SizedBox(height: 12),
        _Group('Trả góp còn lại (ước tính)', data.installmentDebtCents, [
          for (final item in data.installmentDebts)
            _Item(
              name: item.name,
              amountCents: item.remainingCents,
              detail: [
                'Còn ${item.remainingPeriods} kỳ × ${formatVnd(item.amountCents)}',
                if (item.paused) 'Tạm dừng',
              ].join(' · '),
            ),
        ]),
      ];

  String _excludedReason(String? installment) =>
      'Không cộng vào tổng nợ: trùng với trả góp${installment == null ? '' : ' "$installment"'}';
}

class _Hero extends StatelessWidget {
  final NetWorthEntity data;

  const _Hero(this.data);

  @override
  Widget build(BuildContext context) {
    return GlassCard(
      level: 2,
      borderRadius: GlassRadius.roundedCardLarge,
      padding: const EdgeInsets.all(22),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('TÀI SẢN RÒNG', style: GlassTypography.labelCaps()),
          const SizedBox(height: 8),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(formatVnd(data.netWorthCents), style: GlassTypography.displayHero()),
          ),
          const SizedBox(height: 4),
          Text('Số tiền thực sự của bạn sau khi trừ nợ', style: GlassTypography.bodySm()),
          const SizedBox(height: 14),
          Divider(height: 1, color: GlassColors.glassBorder),
          const SizedBox(height: 14),
          _total('Tổng tài sản', data.totalAssetsCents, GlassColors.success),
          const SizedBox(height: 6),
          _total('Tổng nợ', data.totalLiabilitiesCents, GlassColors.danger),
        ],
      ),
    );
  }

  Widget _total(String label, BigInt amount, Color color) => Row(
        children: [
          Expanded(child: Text(label, style: GlassTypography.bodyMd())),
          _Amount(Text(formatVnd(amount), style: GlassTypography.labelNumeric(color: color))),
        ],
      );
}

/// Số tiền rất dài trên màn hẹp thì thu nhỏ cho vừa, không tràn và không cắt mất chữ số.
class _Amount extends StatelessWidget {
  final Widget child;

  const _Amount(this.child);

  // Không chia đôi hàng: số tiền chỉ lấy đúng bề rộng cần (tối đa 55% màn), nhãn chiếm phần còn lại nên số luôn sát lề phải.
  @override
  Widget build(BuildContext context) => ConstrainedBox(
        constraints: BoxConstraints(maxWidth: MediaQuery.sizeOf(context).width * 0.55),
        child: FittedBox(fit: BoxFit.scaleDown, alignment: Alignment.centerRight, child: child),
      );
}

class _DuplicateWarning extends StatelessWidget {
  const _DuplicateWarning();

  @override
  Widget build(BuildContext context) {
    return GlassCard(
      key: const ValueKey('net-worth-duplicate-warning'),
      padding: const EdgeInsets.all(16),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(LucideIcons.triangleAlert, size: 18, color: GlassColors.warning),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              'Có khoản nợ nằm ở cả Sổ vay và khoản trả góp. FinMate chỉ tính một lần, theo khoản trả góp. '
              'Nếu đó là hai khoản khác nhau thì tổng nợ thật cao hơn số đang hiện.',
              style: GlassTypography.bodySm(),
            ),
          ),
        ],
      ),
    );
  }
}

class _Group extends StatelessWidget {
  final String title;
  final BigInt totalCents;
  final List<Widget> items;

  const _Group(this.title, this.totalCents, this.items);

  @override
  Widget build(BuildContext context) {
    return GlassCard(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(child: Text(title, style: GlassTypography.headlineSm())),
              const SizedBox(width: 8),
              // Tổng một nhóm có thể trùng số với dòng duy nhất bên dưới: tách nhãn để trình đọc màn hình không lẫn.
              _Amount(Text(formatVnd(totalCents), semanticsLabel: 'Tổng ${formatVnd(totalCents)}', style: GlassTypography.labelNumeric())),
            ],
          ),
          if (items.isEmpty) ...[const SizedBox(height: 8), Text('Không có', style: GlassTypography.bodySm())],
          ...items,
        ],
      ),
    );
  }
}

class _Item extends StatelessWidget {
  final String name;
  final BigInt amountCents;
  final String? detail;

  /// Khác null: khoản này không được cộng vào tổng; nói bằng chữ, không chỉ bằng gạch ngang.
  final String? excludedReason;

  const _Item({super.key, required this.name, required this.amountCents, this.detail, this.excludedReason});

  @override
  Widget build(BuildContext context) {
    final amountStyle = GlassTypography.labelNumeric(color: amountCents < BigInt.zero ? GlassColors.danger : null);
    return Padding(
      padding: const EdgeInsets.only(top: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(child: Text(name, style: GlassTypography.bodyMd())),
              const SizedBox(width: 8),
              _Amount(Text(
                formatVnd(amountCents),
                style: excludedReason == null ? amountStyle : amountStyle.copyWith(decoration: TextDecoration.lineThrough),
              )),
            ],
          ),
          if (detail != null) Text(detail!, style: GlassTypography.bodySm()),
          if (excludedReason != null)
            Text(excludedReason!, style: GlassTypography.bodySm(color: GlassColors.warning)),
        ],
      ),
    );
  }
}
