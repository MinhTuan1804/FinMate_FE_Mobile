import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:finmate/core/database/app_database.dart';
import 'package:finmate/core/database/pending_totals.dart';
import 'package:finmate/core/theme/app_colors.dart';
import 'package:finmate/features/auth/presentation/controllers/auth_controller.dart';
import 'package:finmate/core/theme/app_spacing.dart';
import 'package:finmate/core/theme/app_typography.dart';

/// Số giao dịch ở máy mà server từ chối khi đồng bộ (đánh dấu failed sau nhiều lần thử)
final failedSyncCountProvider = FutureProvider.autoDispose<int>(
  (ref) => ref.watch(databaseProvider).failedSyncCount(),
);

/// Báo cáo và thống kê là số máy chủ tính: giao dịch ghi lúc mất mạng chỉ được tính sau khi gửi lên, nên nói rõ cho người dùng
class PendingSyncNotice extends ConsumerWidget {
  const PendingSyncNotice({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final count = ref.watch(pendingTotalsProvider).valueOrNull?.count ?? 0;
    if (count == 0) return const SizedBox.shrink();
    return _Notice(
      icon: LucideIcons.cloudOff,
      text: '$count giao dịch chờ đồng bộ: đã tạm cộng vào trang chủ và widget. Thống kê, báo cáo cập nhật khi có mạng.',
    );
  }
}

/// Tab "Chờ duyệt" lấy nháp từ máy chủ (không lưu ở máy): mất mạng thì nói rõ vì sao danh sách trống
class DraftsOfflineNotice extends ConsumerWidget {
  const DraftsOfflineNotice({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) => ValueListenableBuilder<bool>(
        valueListenable: ref.watch(apiClientProvider).offline,
        builder: (context, offline, _) => offline
            ? const _Notice(
                icon: LucideIcons.wifiOff,
                text: 'Cần kết nối mạng để xem và duyệt giao dịch chờ duyệt.',
              )
            : const SizedBox.shrink(),
      );
}

class _Notice extends StatelessWidget {
  const _Notice({required this.icon, required this.text});

  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) => Container(
        margin: const EdgeInsets.fromLTRB(16, 8, 16, 0),
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: AppColors.warning.withValues(alpha: 0.12),
          borderRadius: AppSpacing.roundedMedium,
          border: Border.all(color: AppColors.warning.withValues(alpha: 0.45)),
        ),
        child: Row(
          children: [
            Icon(icon, size: 18, color: AppColors.warningFg),
            const SizedBox(width: 8),
            Expanded(child: Text(text, style: AppTypography.caption(context))),
          ],
        ),
      );
}

/// Báo khi có giao dịch ghi ở máy nhưng server từ chối: chúng không bị xóa, chỉ chưa lên được máy chủ nên cần xem lại
class FailedSyncBanner extends ConsumerWidget {
  const FailedSyncBanner({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final count = ref.watch(failedSyncCountProvider).valueOrNull ?? 0;
    if (count == 0) return const SizedBox.shrink();
    return Container(
      margin: const EdgeInsets.fromLTRB(16, 8, 16, 0),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: AppColors.warning.withValues(alpha: 0.12),
        borderRadius: AppSpacing.roundedMedium,
        border: Border.all(color: AppColors.warning.withValues(alpha: 0.45)),
      ),
      child: Row(
        children: [
          Icon(
            LucideIcons.triangleAlert,
            size: 18,
            color: AppColors.warningFg,
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              '$count giao dịch chưa đồng bộ được lên máy chủ. Chúng vẫn nằm trên máy này, bạn kiểm tra lại giúp mình nhé.',
              style: AppTypography.caption(context),
            ),
          ),
        ],
      ),
    );
  }
}
