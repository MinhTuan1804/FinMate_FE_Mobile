import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:finmate/core/network/api_client.dart';
import 'package:finmate/core/theme/glass/glass_colors.dart';
import 'package:finmate/core/theme/glass/glass_radius.dart';
import 'package:finmate/core/theme/glass/glass_typography.dart';
import 'package:finmate/shared/widgets/glass/glass_buttons.dart';
import 'package:finmate/shared/widgets/glass/glass_dialog.dart';
import 'package:finmate/features/auth/presentation/controllers/auth_controller.dart';
import 'package:finmate/routes/app_router.dart';

/// Màn cần máy chủ mới dùng được (tạo/sửa, nhóm, dự báo, QR, AI...). Màn chỉ xem (trang chủ, giao dịch, kế hoạch, phân tích)
/// và ghi giao dịch/chuyển tiền nội bộ (xếp hàng gửi sau) thì dùng được khi mất mạng nên không có trong danh sách.
const networkOnlyRoutePrefixes = <String>[
  '/cost-setup',
  '/analytics/purchase-check',
  '/analytics/insights',
  '/assistant/memory',
  '/groups',
  '/group-',
  '/accept-invitation',
  '/forecast',
  '/scan-receipt',
  '/planning/goals/form',
  '/planning/budgets/form',
  '/planning/recurring/form',
  '/profile/edit',
  '/profile/backup',
  '/profile/financial-accounts/add',
  '/profile/consents',
  '/profile/categories/form',
  '/profile/subscription',
  '/profile/change-password',
  '/profile/delete-account',
  '/qr-transfers/scan',
  '/qr-transfers/confirm',
  '/qr-transfers/beneficiaries',
  '/devices',
  '/finance-methods/alert-thresholds',
  '/finance-methods/plan',
  '/survey',
  '/support',
  '/subscriptions',
];

/// Chỉ khớp đúng đường dẫn: màn con của chúng dùng được khi mất mạng (xin quyền thông báo, phương pháp đang dùng, chi tiết hũ)
const networkOnlyExactRoutes = <String>{'/onboarding', '/finance-methods'};

bool needsNetwork(String path) => networkOnlyExactRoutes.contains(path) || networkOnlyRoutePrefixes.any(path.startsWith);

/// Popup chung khi mất mạng ở chức năng cần máy chủ (màn cần mạng, nút mở form cần mạng như thêm khoản vay).
/// Dùng khung kính chung của app ([GlassDialogShell]) cho đồng bộ với các hộp thoại khác.
/// "Thử lại" gọi máy chủ thật: có mạng thì đóng và trả true (ở lại màn), chưa có thì báo ngay trong popup.
Future<bool> showNetworkRequiredDialog(BuildContext context, ApiClient api) async {
  final online = await showDialog<bool>(
    context: context,
    barrierDismissible: false,
    builder: (_) => _OfflineDialog(api: api),
  );
  return online ?? false;
}

class _OfflineDialog extends StatefulWidget {
  const _OfflineDialog({required this.api});

  final ApiClient api;

  @override
  State<_OfflineDialog> createState() => _OfflineDialogState();
}

class _OfflineDialogState extends State<_OfflineDialog> {
  bool _checking = false;
  bool _stillOffline = false;

  Future<void> _retry() async {
    setState(() => _checking = true);
    try {
      await widget.api.get('/api/v1/app-config', cacheOffline: false, fromJsonT: (json) => json);
      if (mounted) Navigator.of(context).pop(true);
    } catch (_) {
      if (mounted) setState(() => _stillOffline = true);
    } finally {
      if (mounted) setState(() => _checking = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return GlassDialogShell(
      title: 'Mục này cần mạng',
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Chip trạng thái thay cho icon to ở giữa: nói đúng một điều, cùng màu cảnh báo của app
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
            decoration: BoxDecoration(
              color: GlassColors.warning.withValues(alpha: 0.14),
              borderRadius: GlassRadius.roundedPill,
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(LucideIcons.wifiOff, size: 14, color: GlassColors.warning),
                const SizedBox(width: 6),
                Text('Ngoại tuyến', style: GlassTypography.bodySm(color: GlassColors.warning).copyWith(fontWeight: FontWeight.w600)),
              ],
            ),
          ),
          const SizedBox(height: 12),
          Text(
            'Kết nối lại để tải và lưu dữ liệu ở đây. Giao dịch bạn ghi lúc này vẫn được giữ trên máy.',
            style: GlassTypography.bodyMd(color: GlassColors.textSecondary),
          ),
          if (_stillOffline) ...[
            const SizedBox(height: 10),
            Semantics(
              liveRegion: true,
              child: Text('Vẫn chưa có mạng. Thử lại sau ít phút nhé.', style: GlassTypography.bodySm(color: GlassColors.warning)),
            ),
          ],
          const SizedBox(height: 20),
          Row(
            children: [
              Expanded(
                child: GlassGhostButton(label: 'Quay lại', onPressed: () => Navigator.of(context).pop(false)),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: GlassPrimaryButton(label: 'Thử lại', loading: _checking, onPressed: _checking ? null : _retry),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// Đang mất mạng (theo lần gọi server gần nhất) thì báo bằng popup và trả true, để nút gọi dừng lại trước khi mở form
bool blockIfOffline(BuildContext context, WidgetRef ref) {
  if (!ref.read(apiClientProvider).offline.value) return false;
  showNetworkRequiredDialog(context, ref.read(apiClientProvider));
  return true;
}

/// Đang ngoại tuyến mà người dùng ở màn cần máy chủ (vừa mở vào, hoặc đang ở đó thì mất mạng) thì báo bằng popup và đưa về màn trước,
/// để họ không thao tác trên màn chắc chắn lỗi. Mỗi lần vào một màn chỉ báo một lần.
class OfflineRouteGuard extends ConsumerStatefulWidget {
  const OfflineRouteGuard({super.key, required this.child});

  final Widget child;

  @override
  ConsumerState<OfflineRouteGuard> createState() => _OfflineRouteGuardState();
}

class _OfflineRouteGuardState extends ConsumerState<OfflineRouteGuard> {
  late final GoRouter _router = ref.read(routerProvider);
  late final ValueNotifier<bool> _offline = ref.read(apiClientProvider).offline;
  String? _warnedPath;
  bool _showing = false;

  @override
  void initState() {
    super.initState();
    _router.routerDelegate.addListener(_check);
    _offline.addListener(_check);
  }

  @override
  void dispose() {
    _router.routerDelegate.removeListener(_check);
    _offline.removeListener(_check);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.child;

  /// Màn trên cùng (kể cả màn mở bằng push); `currentConfiguration.uri` chỉ là màn gốc nên không dùng được
  String? get _topPath =>
      _router.routerDelegate.currentConfiguration.isEmpty ? null : _router.state.matchedLocation;

  void _check() {
    final path = _topPath;
    if (path == null) return;
    if (path != _warnedPath && !needsNetwork(path)) _warnedPath = null;
    if (!_offline.value || _showing || path == _warnedPath || !needsNetwork(path)) return;
    _warnedPath = path;
    WidgetsBinding.instance.addPostFrameCallback((_) => _show());
  }

  Future<void> _show() async {
    final context = _router.routerDelegate.navigatorKey.currentContext;
    if (context == null || !mounted) return;
    _showing = true;
    final online = await showNetworkRequiredDialog(context, ref.read(apiClientProvider));
    _showing = false;
    if (!mounted || online) return; // có mạng lại thì ở lại màn
    // Rời màn cần mạng; không còn màn trước (mở thẳng từ thông báo) thì về trang chủ
    final path = _topPath;
    if (path != null && needsNetwork(path)) {
      _router.canPop() ? _router.pop() : _router.go('/home');
    }
  }
}
