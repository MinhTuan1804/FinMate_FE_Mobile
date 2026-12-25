import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:finmate/core/native/notification_bridge.dart';
import 'package:finmate/features/onboarding/presentation/widgets/flow_step_label.dart';
import 'package:finmate/core/theme/glass/glass_colors.dart';
import 'package:finmate/core/theme/glass/glass_typography.dart';
import 'package:finmate/shared/widgets/glass/glass_background.dart';
import 'package:finmate/shared/widgets/glass/glass_buttons.dart';
import 'package:finmate/shared/widgets/glass/glass_card.dart';

/// Cuối chuỗi onboarding bắt buộc (sau [InitialSetupScreen], trước /survey) — hỏi chủ động quyền
/// đọc thông báo một lần duy nhất (§16.4). Không có trong Stitch gốc, tự thiết kế theo phong cách
/// Glass đã dùng cho [AiConsentScreen]. Quyền hệ thống Android không thể ép buộc nên luôn có nút
/// "Bỏ qua" — `notification_access_card.dart` ở màn Giao dịch vẫn là nơi bật lại sau này.
class NotificationPermissionScreen extends StatefulWidget {
  const NotificationPermissionScreen({super.key});

  @override
  State<NotificationPermissionScreen> createState() => _NotificationPermissionScreenState();
}

class _NotificationPermissionScreenState extends State<NotificationPermissionScreen> with WidgetsBindingObserver {
  /// Đã mở cài đặt hệ thống, chờ người dùng quay lại để đọc trạng thái quyền.
  bool _waiting = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  Future<void> _enable() async {
    _waiting = true;
    await sharedNotificationBridge.openNotificationAccessSettings();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && _waiting) _checkAccess();
  }

  // Mở cài đặt không trả kết quả: chỉ đi tiếp khi quyền thật sự đã bật, chưa bật thì ở lại và nói rõ.
  Future<void> _checkAccess() async {
    final enabled = await sharedNotificationBridge.isNotificationAccessEnabled();
    if (!mounted || !_waiting) return;
    if (enabled) {
      _waiting = false;
      context.go('/survey');
    } else {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Quyền đọc thông báo chưa được bật. Bật lại hoặc chọn "Bỏ qua".')),
      );
    }
  }

  void _skip() => context.go('/survey');

  @override
  Widget build(BuildContext context) {
    return GlassBackground(
      child: Scaffold(
        backgroundColor: Colors.transparent,
        body: SafeArea(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const FlowStepLabel(step: 2, title: 'Quyền đọc thông báo'),
                Text('Tự động ghi nhận giao dịch', style: GlassTypography.headlineLg()),
                const SizedBox(height: 8),
                Text(
                  'FinMate cần quyền đọc thông báo để tự động phát hiện giao dịch ngân hàng, '
                  'không cần bạn nhập tay.',
                  style: GlassTypography.bodyMd(),
                ),
                const SizedBox(height: 24),
                GlassCard(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Icon(LucideIcons.bellRing, color: GlassColors.slateAnchor, size: 20),
                          const SizedBox(width: 10),
                          Text('Vì sao cần quyền này?', style: GlassTypography.headlineSm()),
                        ],
                      ),
                      const SizedBox(height: 8),
                      Text(
                        'FinMate chỉ đọc thông báo biến động số dư từ ngân hàng/ví điện tử bạn chọn theo dõi, '
                        'không đọc nội dung tin nhắn hay thông báo khác.',
                        style: GlassTypography.bodyMd(),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 28),
                GlassPrimaryButton(
                  key: const ValueKey('notif-permission-enable'),
                  label: 'Cấp quyền truy cập thông báo',
                  onPressed: _enable,
                ),
                const SizedBox(height: 12),
                GlassGhostButton(
                  key: const ValueKey('notif-permission-guide'),
                  label: 'Xem hướng dẫn từng bước',
                  onPressed: () => context.push('/notification-guide'),
                ),
                const SizedBox(height: 12),
                GlassGhostButton(
                  key: const ValueKey('notif-permission-skip'),
                  label: 'Bỏ qua (có thể bật sau trong Cá nhân)',
                  onPressed: _skip,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
