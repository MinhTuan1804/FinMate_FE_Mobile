import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:finmate/core/theme/app_colors.dart';
import 'package:finmate/core/theme/app_spacing.dart';
import 'package:finmate/core/theme/app_typography.dart';

/// Nhắc bật quyền đọc thông báo (hiện ở "Chờ duyệt" khi quyền đang tắt).
class NotificationAccessCard extends StatelessWidget {
  final VoidCallback onOpenSettings;

  final EdgeInsetsGeometry margin;

  const NotificationAccessCard({
    super.key,
    required this.onOpenSettings,
    this.margin = const EdgeInsets.symmetric(horizontal: AppSpacing.lg, vertical: AppSpacing.sm),
  });

  @override
  Widget build(BuildContext context) {
    return Semantics(
      container: true,
      child: Container(
        margin: margin,
        padding: const EdgeInsets.fromLTRB(AppSpacing.md, AppSpacing.md, AppSpacing.md, AppSpacing.xs),
        decoration: BoxDecoration(
          color: AppColors.warning.withValues(alpha: 0.12),
          borderRadius: AppSpacing.roundedLarge,
          border: Border.all(color: AppColors.warning.withValues(alpha: 0.5)),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(LucideIcons.bellOff, color: AppColors.warningFg, size: 22),
            const SizedBox(width: AppSpacing.md),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Chưa bật quyền đọc thông báo',
                    style: AppTypography.bodyMedium(
                      context,
                    ).copyWith(fontWeight: FontWeight.w600),
                  ),
                  const SizedBox(height: AppSpacing.xs),
                  Text(
                    'FinMate cần quyền này để tự tạo nháp từ thông báo của ngân hàng và ví.',
                    style: AppTypography.caption(context),
                  ),
                  // Wrap: đủ rộng (xoay ngang) thì hai nút nằm một hàng, hẹp thì tự xuống dòng.
                  Wrap(
                    spacing: AppSpacing.sm,
                    children: [
                      TextButton.icon(
                        onPressed: onOpenSettings,
                        icon: const Icon(LucideIcons.settings, size: 16),
                        label: const FittedBox(fit: BoxFit.scaleDown, child: Text('Mở cài đặt', maxLines: 1)),
                      ),
                      TextButton(
                        key: const ValueKey('access-card-guide'),
                        onPressed: () => context.push('/notification-guide'),
                        child: const Text('Hướng dẫn'),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
