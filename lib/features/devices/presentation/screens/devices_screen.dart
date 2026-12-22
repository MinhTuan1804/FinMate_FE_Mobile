import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:finmate/core/theme/app_colors.dart';
import 'package:finmate/core/theme/app_spacing.dart';
import 'package:finmate/core/theme/app_typography.dart';
import 'package:finmate/core/widgets/glass/liquid_glass.dart';
import 'package:finmate/features/auth/presentation/controllers/auth_controller.dart';
import 'package:finmate/core/widgets/async_action_builder.dart';
import 'package:finmate/shared/widgets/glass/glass_error_snackbar.dart';

/// BE (DevicesController) chỉ có đăng ký/gỡ token push + báo trạng thái listener — không có API trả
/// danh sách thiết bị/phiên theo từng máy, nên màn này chỉ có thể cung cấp 1 hành động duy nhất:
/// đăng xuất toàn bộ thiết bị. Tên màn phản ánh đúng việc đó, không giả vờ có danh sách phiên.
class DevicesScreen extends ConsumerStatefulWidget {
  const DevicesScreen({super.key});

  @override
  ConsumerState<DevicesScreen> createState() => _DevicesScreenState();
}

class _DevicesScreenState extends ConsumerState<DevicesScreen> {
  bool _loggingOutAll = false;

  Future<void> _logoutAllDevices() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (_) => AlertDialog(
        title: const Text('Đăng xuất tất cả thiết bị?'),
        content: const Text('Mọi thiết bị đang đăng nhập (kể cả thiết bị này) sẽ bị đăng xuất.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Hủy')),
          TextButton(onPressed: () => Navigator.pop(context, true), child: const Text('Đăng xuất tất cả')),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    setState(() => _loggingOutAll = true);
    try {
      await ref.read(authControllerProvider.notifier).logoutAllDevices();
    } catch (e) {
      if (mounted) {
        showAppErrorSnackBar(ScaffoldMessenger.of(context), e);
      }
    } finally {
      if (mounted) setState(() => _loggingOutAll = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Đăng xuất tất cả thiết bị'),
        centerTitle: true,
        leading: Padding(
          padding: const EdgeInsets.all(8),
          child: LiquidGlassIconButton(icon: LucideIcons.arrowLeft, size: 40, tooltip: 'Quay lại', onPressed: () => context.pop()),
        ),
      ),
      body: AmbientGlassBackground(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
          children: [
            LiquidGlassCard(
              variant: LiquidGlassVariant.iridescentHero,
              padding: const EdgeInsets.all(18),
              child: Row(
                children: [
                  Container(
                    width: 48,
                    height: 48,
                    decoration: BoxDecoration(color: AppColors.inset(context, 0.8), shape: BoxShape.circle),
                    child: Icon(LucideIcons.smartphone, size: 22, color: AppColors.slateOn(context)),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Text(
                      'Quản lý phiên đăng nhập',
                      style: AppTypography.h2(context).copyWith(fontSize: 18, fontWeight: FontWeight.w700),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),
            LiquidGlassCard(
              padding: const EdgeInsets.all(18),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Thu hồi phiên đăng nhập', style: AppTypography.bodyLarge(context).copyWith(fontWeight: FontWeight.w700)),
                  const SizedBox(height: AppSpacing.sm),
                  Text(
                    'FinMate chưa hỗ trợ xem danh sách từng thiết bị riêng lẻ. Bạn có thể đăng xuất toàn bộ thiết bị '
                    'đang đăng nhập — kể cả thiết bị này — nếu nghi ngờ tài khoản bị truy cập trái phép hoặc đã đổi máy.',
                    style: AppTypography.caption(context),
                  ),
                  const SizedBox(height: AppSpacing.md),
                  AsyncActionBuilder(
                    onPressed: _loggingOutAll ? null : _logoutAllDevices,
                    builder: (_, onTap, running) => SizedBox(
                      width: double.infinity,
                      child: OutlinedButton(
                        key: const ValueKey('device-logout-all'),
                        onPressed: onTap,
                        style: OutlinedButton.styleFrom(
                          side: const BorderSide(color: AppColors.danger),
                          padding: const EdgeInsets.symmetric(vertical: 14),
                          shape: const StadiumBorder(),
                        ),
                        child: running
                            ? const ButtonLoadingIndicator()
                            : const Text('Đăng xuất tất cả thiết bị', style: TextStyle(color: AppColors.danger, fontWeight: FontWeight.w700)),
                      ),
                    ),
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
