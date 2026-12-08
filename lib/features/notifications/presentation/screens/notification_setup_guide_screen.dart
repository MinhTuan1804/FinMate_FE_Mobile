import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:finmate/core/native/notification_bridge.dart';
import 'package:finmate/core/theme/app_colors.dart';
import 'package:finmate/core/theme/app_spacing.dart';
import 'package:finmate/core/theme/app_typography.dart';

/// Hướng dẫn từng bước để FinMate đọc được thông báo biến động số dư: (1) bật quyền đọc thông báo cho FinMate,
/// (2) mở khóa nếu hệ thống báo "cài đặt bị hạn chế", (3) bật thông báo ở chính app ngân hàng/ví, (4) giữ FinMate chạy nền, (5) kiểm tra.
/// Tên mục trong Cài đặt khác nhau tùy hãng máy và đời Android, nên các bước nói theo tên thường gặp.
class NotificationSetupGuideScreen extends StatefulWidget {
  const NotificationSetupGuideScreen({super.key, this.bridge});

  /// Chỉ để thay trong test; mặc định dùng cầu nối dùng chung.
  final NotificationBridge? bridge;

  @override
  State<NotificationSetupGuideScreen> createState() => _NotificationSetupGuideScreenState();
}

class _NotificationSetupGuideScreenState extends State<NotificationSetupGuideScreen> with WidgetsBindingObserver {
  NotificationBridge get _bridge => widget.bridge ?? sharedNotificationBridge;

  /// null = đang kiểm tra.
  bool? _enabled;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _refresh();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  /// Người dùng bật quyền trong Cài đặt rồi quay lại app: đọc lại trạng thái thật.
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _refresh();
  }

  Future<void> _refresh() async {
    final enabled = await _bridge.isNotificationAccessEnabled();
    if (mounted) setState(() => _enabled = enabled);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Bật đọc thông báo ngân hàng')),
      body: ListView(
        padding: const EdgeInsets.all(AppSpacing.md),
        children: [
          Text(
            'FinMate tự ghi giao dịch bằng cách đọc thông báo biến động số dư của ngân hàng hoặc ví. '
            'Làm lần lượt 4 bước dưới đây; bước nào đã xong thì bỏ qua.',
            style: AppTypography.body(context),
          ),
          const SizedBox(height: AppSpacing.md),
          _StatusCard(enabled: _enabled, onRefresh: _refresh),
          const SizedBox(height: AppSpacing.md),
          _Step(
            index: 1,
            title: 'Cho phép FinMate đọc thông báo',
            steps: const [
              'Bấm nút **"Mở cài đặt đọc thông báo"** bên dưới.',
              'Trong danh sách, chọn **FinMate** rồi **gạt công tắc sang Bật**.',
              'Nếu máy hỏi xác nhận, chọn **"Cho phép"**. Sau đó quay lại FinMate.',
            ],
            action: OutlinedButton(
              key: const ValueKey('guide-open-access-settings'),
              onPressed: _bridge.openNotificationAccessSettings,
              child: const Text('Mở cài đặt đọc thông báo'),
            ),
          ),
          const _Step(
            index: 2,
            callout: 'Chỉ làm bước này nếu công tắc ở bước 1 bị mờ, không gạt được.',
            title: 'Công tắc bị mờ hoặc báo "Cài đặt bị hạn chế"',
            steps: [
              'Thường gặp khi cài app **ngoài cửa hàng ứng dụng** (Android 13 trở lên).',
              '**Cài đặt → Ứng dụng → FinMate** → chạm **dấu ba chấm** ở góc trên bên phải.',
              'Chọn **"Cho phép cài đặt bị hạn chế"** (có thể phải nhập mã mở khóa máy).',
              'Quay lại **bước 1** và bật lại công tắc.',
            ],
          ),
          const _Step(
            index: 3,
            callout: 'Quan trọng: nếu app ngân hàng không gửi thông báo, FinMate không có gì để đọc.',
            title: 'Bật thông báo ở app ngân hàng hoặc ví',
            steps: [
              'Mở app ngân hàng/ví của bạn, vào phần Cài đặt hoặc Thông báo và **bật thông báo biến động số dư** (thường tên là "Thông báo giao dịch" hoặc "Biến động số dư").',
              'Trên điện thoại: **Cài đặt → Thông báo** (hoặc Ứng dụng → tên ngân hàng → Thông báo) → bật **"Cho phép thông báo"**.',
              '**Đừng đặt thông báo của app ngân hàng ở chế độ im lặng hoàn toàn hoặc ẩn nội dung**, vì FinMate cần đọc được số tiền trong thông báo.',
              'Nếu có chế độ **Không làm phiền**, hãy cho phép thông báo của app ngân hàng đi qua.',
            ],
          ),
          _Step(
            index: 4,
            title: 'Giữ FinMate chạy nền',
            steps: const [
              'Nhiều hãng máy **tự tắt app chạy nền** để tiết kiệm pin, khi đó FinMate bỏ lỡ thông báo.',
            ],
            action: OutlinedButton(
              key: const ValueKey('guide-open-battery-guide'),
              onPressed: () => context.push('/battery-guide'),
              child: const Text('Xem hướng dẫn theo hãng máy'),
            ),
          ),
          const SizedBox(height: AppSpacing.sm),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(AppSpacing.md),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Kiểm tra đã hoạt động chưa', style: AppTypography.bodyMedium(context)),
                  const SizedBox(height: AppSpacing.xs),
                  _emphasized(
                    context,
                    'Khi ngân hàng gửi thông báo biến động số dư tiếp theo, giao dịch sẽ xuất hiện ở mục **"Chờ duyệt"** trong vài giây. '
                    'FinMate chỉ đọc thông báo của ngân hàng/ví bạn đã chọn theo dõi, không đọc tin nhắn hay thông báo khác.',
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _StatusCard extends StatelessWidget {
  const _StatusCard({required this.enabled, required this.onRefresh});

  final bool? enabled;
  final Future<void> Function() onRefresh;

  @override
  Widget build(BuildContext context) {
    final (icon, text) = switch (enabled) {
      null => (LucideIcons.hourglass, 'Đang kiểm tra quyền đọc thông báo…'),
      true => (LucideIcons.circleCheck, 'Quyền đọc thông báo: đã bật'),
      false => (LucideIcons.circleAlert, 'Quyền đọc thông báo: chưa bật. Làm bước 1.'),
    };
    return Card(
      key: const ValueKey('guide-status'),
      child: ListTile(
        leading: Icon(icon),
        title: Text(text),
        trailing: TextButton(
          key: const ValueKey('guide-recheck'),
          onPressed: onRefresh,
          child: const Text('Kiểm tra lại'),
        ),
      ),
    );
  }
}

class _Step extends StatelessWidget {
  const _Step({required this.index, required this.title, required this.steps, this.action, this.callout});

  final int index;
  final String title;
  final List<String> steps;
  final Widget? action;

  /// Dòng nhấn mạnh đặt ngay dưới tiêu đề bước.
  final String? callout;

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.md),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Bước $index: $title', style: AppTypography.bodyMedium(context).copyWith(fontWeight: FontWeight.w700)),
            const SizedBox(height: AppSpacing.sm),
            if (callout != null) ...[
              _Callout(callout!),
              const SizedBox(height: AppSpacing.sm),
            ],
            for (final (i, step) in steps.indexed)
              Padding(
                padding: const EdgeInsets.only(bottom: 6),
                child: _emphasized(context, steps.length > 1 ? '${i + 1}. $step' : step),
              ),
            if (action != null) ...[const SizedBox(height: AppSpacing.xs), action!],
          ],
        ),
      ),
    );
  }
}

/// Văn bản có phần **in đậm**: phần nằm giữa cặp `**` được làm nổi bật bằng chữ đậm, màu chính.
Widget _emphasized(BuildContext context, String text) {
  // Không lấy DefaultTextStyle: ngoài Material nó là kiểu chữ dự phòng của Flutter (to, gạch chân vàng) nên phần in đậm hiện khổng lồ.
  final base = Theme.of(context).textTheme.bodyMedium ?? const TextStyle();
  final strong = base.copyWith(fontWeight: FontWeight.w700, color: Theme.of(context).colorScheme.primary);
  final parts = text.split('**');
  return Text.rich(
    TextSpan(
      style: base,
      children: [
        for (final (i, part) in parts.indexed) TextSpan(text: part, style: i.isOdd ? strong : null),
      ],
    ),
  );
}

class _Callout extends StatelessWidget {
  const _Callout(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    return Container(
      key: const ValueKey('guide-callout'),
      width: double.infinity,
      padding: const EdgeInsets.all(AppSpacing.sm),
      decoration: BoxDecoration(
        color: AppColors.warning.withValues(alpha: 0.14),
        borderRadius: AppSpacing.roundedLarge,
        border: Border.all(color: AppColors.warning.withValues(alpha: 0.6)),
      ),
      child: Text(text, style: AppTypography.bodyMedium(context).copyWith(fontWeight: FontWeight.w600)),
    );
  }
}
