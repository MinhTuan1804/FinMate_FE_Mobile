import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:finmate/core/theme/app_colors.dart';
import 'package:finmate/core/theme/app_spacing.dart';
import 'package:finmate/core/theme/app_typography.dart';
import 'package:finmate/core/widgets/glass/liquid_glass.dart';
import 'package:finmate/features/support/presentation/controllers/support_controller.dart';

String _scopeLabel(String s) => switch (s) {
      'Accounts' => 'Danh sách ví',
      'Transactions' => 'Giao dịch',
      'Budgets' => 'Hạn mức',
      'Draft' => 'Tạo giao dịch nháp',
      _ => s,
    };

/// Màn "ai đã xem dữ liệu của tôi" — GET /api/v1/support/access-log.
class SupportAccessLogScreen extends ConsumerWidget {
  const SupportAccessLogScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final logAsync = ref.watch(supportAccessLogProvider);
    return Scaffold(
      appBar: AppBar(
        title: const Text('Nhật ký truy cập'),
        centerTitle: true,
        leading: Padding(
          padding: const EdgeInsets.all(8),
          child: LiquidGlassIconButton(icon: LucideIcons.arrowLeft, size: 40, tooltip: 'Quay lại', onPressed: () => context.pop()),
        ),
      ),
      body: AmbientGlassBackground(
        child: logAsync.when(
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (e, _) => Center(child: Text(supportErrorMessage(e))),
          data: (entries) {
            if (entries.isEmpty) {
              return Center(
                child: Text('Chưa có ai xem dữ liệu của bạn.', style: AppTypography.body(context)),
              );
            }
            return ListView.separated(
              padding: const EdgeInsets.all(AppSpacing.md),
              itemCount: entries.length,
              separatorBuilder: (_, __) => const SizedBox(height: AppSpacing.sm),
              itemBuilder: (context, i) {
                final e = entries[i];
                return LiquidGlassCard(
                  key: ValueKey('support-access-log-$i'),
                  variant: LiquidGlassVariant.subtle,
                  padding: const EdgeInsets.all(14),
                  child: Row(
                    children: [
                      Container(
                        width: 36,
                        height: 36,
                        decoration: BoxDecoration(color: AppColors.secondary.withValues(alpha: 0.16), shape: BoxShape.circle),
                        child: Icon(LucideIcons.eye, size: 18, color: AppColors.slateOn(context)),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(_scopeLabel(e.scope), style: AppTypography.body(context).copyWith(fontWeight: FontWeight.w700)),
                            const SizedBox(height: 2),
                            Text(
                              'Ca #${e.ticketId.substring(0, 8)} • ${DateFormat('dd/MM HH:mm').format(e.viewedAt.toLocal())}',
                              style: AppTypography.caption(context),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                );
              },
            );
          },
        ),
      ),
    );
  }
}
