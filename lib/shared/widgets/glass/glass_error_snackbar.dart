import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:finmate/core/network/api_exceptions.dart';
import 'package:finmate/core/theme/glass/glass_colors.dart';
import 'package:finmate/core/theme/glass/glass_typography.dart';

/// SnackBar lỗi dùng chung toàn app: card bo góc + icon cảnh báo, màu [GlassColors.danger] (màu
/// các màn Glass đã thống nhất dùng, nhiều hơn AppColors.danger cũ). Thay cho việc mỗi màn tự viết
/// `messenger.showSnackBar(SnackBar(content: Text(errorMessage(e)), backgroundColor: ...danger))`.
/// Nhận [ScaffoldMessengerState] (không phải BuildContext) để giữ đúng cách gọi sẵn có ở hầu hết
/// các màn: bắt `messenger` TRƯỚC `await`, tránh lỗi "dùng BuildContext qua async gap".
void showAppErrorSnackBar(ScaffoldMessengerState messenger, Object error) {
  messenger.showSnackBar(
    SnackBar(
      backgroundColor: GlassColors.danger,
      behavior: SnackBarBehavior.floating,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      content: Row(
        children: [
          const Icon(LucideIcons.triangleAlert, color: Colors.white, size: 20),
          const SizedBox(width: 10),
          Expanded(
            child: Text(errorMessage(error), style: GlassTypography.bodyMd(color: Colors.white)),
          ),
        ],
      ),
    ),
  );
}
