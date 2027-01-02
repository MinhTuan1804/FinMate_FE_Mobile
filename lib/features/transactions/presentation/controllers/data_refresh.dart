import 'package:finmate/core/database/app_database.dart';
import 'package:finmate/core/database/pending_totals.dart';
import 'dart:async';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:finmate/features/auth/presentation/controllers/auth_controller.dart';
import 'package:finmate/features/accounts/presentation/controllers/accounts_controller.dart';
import 'package:finmate/features/analytics/presentation/reports_providers.dart';
import 'package:finmate/features/finance_methods/presentation/controllers/finance_methods_controller.dart';
import 'package:finmate/features/planning/presentation/controllers/planning_controller.dart';

/// Tăng sau mỗi lần dữ liệu tiền đổi: provider riêng của màn (vd tổng theo khoảng ngày) watch để tải lại.
final dataRevisionProvider = StateProvider<int>((_) => 0);

/// [refreshDerivedData] cho màn hình (chỉ có `WidgetRef`).
final dataRefreshProvider = Provider<Future<void> Function()>((ref) => () => refreshDerivedData(ref));

/// Ghi giao dịch làm thay đổi số dư, ngân sách và báo cáo: tải lại các phần phụ thuộc.
///
/// async + await `load()`/`loadPlanningData()` (trước đây fire-and-forget): 2 hàm này tận cùng gọi
/// `syncAllWidgets()` (đẩy dữ liệu mới cho W1/W2/4×4) — phải đợi xong thật sự thì hàm tạo/xác nhận
/// giao dịch gọi `refreshDerivedData` mới được coi là xong, để tránh race lúc người dùng thoát app
/// ngay sau khi lưu (widget có thể chưa kịp nhận dữ liệu mới, phải mở lại app 1 lần nữa mới đúng).
Future<void> refreshDerivedData(Ref ref) async {
  ref.read(dataRevisionProvider.notifier).state++;
  ref.invalidate(pendingTotalsProvider); // phần chờ gửi vừa đổi (ghi mới hoặc vừa đồng bộ): trang chủ và widget cộng lại
  final db = ref.read(databaseProvider);
  final api = ref.read(apiClientProvider);
  final sent = await db.lastSettlingId(); // chỉ những khoản đã gửi TRƯỚC lần tải này mới chắc nằm trong số mới
  // Báo cáo của màn đang không mở cũng phải mới trong bản lưu
  final reports = api.refreshCached('/api/v1/reports/');
  await ref.read(accountsControllerProvider.notifier).load();
  if (sent != null) {
    await reports;
    // Mất mạng thì số vừa "tải" là bản lưu cũ: giữ phần cộng tạm
    if (!api.offline.value && ref.read(accountsControllerProvider).hasValue) {
      await db.clearSettling(sent);
      ref.invalidate(pendingTotalsProvider);
    }
  } else {
    unawaited(reports);
  }
  await ref.read(planningControllerProvider.notifier).loadPlanningData(silent: true);
  ref.invalidate(monthlySummaryProvider);
  ref.invalidate(categoryBreakdownProvider);
  ref.invalidate(forecastProvider);
  ref.invalidate(
    spendableProvider,
  ); // trang chủ: "còn được chi" phụ thuộc vào số đã chi
  ref.invalidate(jarsProvider); // và số đã chi của từng hũ
}
