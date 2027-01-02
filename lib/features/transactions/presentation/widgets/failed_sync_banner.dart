import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:finmate/core/format/money.dart';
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

/// Báo khi có giao dịch ghi ở máy nhưng server từ chối: chúng không bị xóa. Bấm vào để xem khoản nào, vì sao, rồi gửi lại hoặc xoá.
class FailedSyncBanner extends ConsumerWidget {
  const FailedSyncBanner({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final count = ref.watch(failedSyncCountProvider).valueOrNull ?? 0;
    if (count == 0) return const SizedBox.shrink();
    return GestureDetector(
      onTap: () => showModalBottomSheet<void>(context: context, isScrollControlled: true, builder: (_) => const _FailedSyncSheet()),
      child: _Notice(
        icon: LucideIcons.triangleAlert,
        text: '$count giao dịch chưa đồng bộ được lên máy chủ. Chúng vẫn nằm trên máy này. Bấm để xem và xử lý.',
      ),
    );
  }
}

final _failedSyncItemsProvider = FutureProvider.autoDispose((ref) => ref.watch(databaseProvider).failedItems());

class _FailedSyncSheet extends ConsumerWidget {
  const _FailedSyncSheet();

  void _reload(WidgetRef ref) {
    ref.invalidate(_failedSyncItemsProvider);
    ref.invalidate(failedSyncCountProvider);
    ref.invalidate(pendingTotalsProvider);
  }

  Future<void> _retry(WidgetRef ref, String requestId) async {
    await ref.read(databaseProvider).retryFailed(requestId);
    _reload(ref); // vòng đồng bộ nền sẽ gửi; server vẫn từ chối thì khoản này quay lại danh sách
  }

  Future<void> _discard(BuildContext context, WidgetRef ref, String requestId) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (dialog) => AlertDialog(
        title: const Text('Xoá giao dịch này?'),
        content: const Text('Khoản này chưa có trên máy chủ, xoá là mất hẳn.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(dialog, false), child: const Text('Giữ lại')),
          TextButton(onPressed: () => Navigator.pop(dialog, true), child: const Text('Xoá khoản này')),
        ],
      ),
    );
    if (ok != true || !context.mounted) return;
    await ref.read(databaseProvider).discardQueued(requestId);
    _reload(ref);
  }

  /// "Cơm trưa · 45.000 ₫ · 13/10/2026 12:00"
  String _title(String payload) {
    final p = jsonDecode(payload) as Map<String, dynamic>;
    final text = (p['description'] ?? p['merchantName']) as String?;
    final at = DateTime.tryParse('${p['transactedAt']}')?.toLocal();
    return [
      text == null || text.isEmpty ? 'Giao dịch' : text,
      if (p['amountCents'] is int) formatVnd(BigInt.from(p['amountCents'] as int)),
      if (at != null) DateFormat('dd/MM/yyyy HH:mm').format(at),
    ].join(' · ');
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final items = ref.watch(_failedSyncItemsProvider).valueOrNull ?? const [];
    return SafeArea(
      child: ListView(
        shrinkWrap: true,
        padding: const EdgeInsets.all(AppSpacing.lg),
        children: [
          if (items.isEmpty) Text('Không còn khoản nào cần xử lý.', style: AppTypography.caption(context)),
          for (final f in items) ...[
            Text(_title(f.item.payload)),
            if (f.error != null) Text(f.error!, style: AppTypography.caption(context).copyWith(color: AppColors.warningFg)),
            Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                TextButton(onPressed: () => _discard(context, ref, f.item.clientRequestId), child: const Text('Xoá')),
                TextButton(onPressed: () => _retry(ref, f.item.clientRequestId), child: const Text('Gửi lại')),
              ],
            ),
          ],
        ],
      ),
    );
  }
}
