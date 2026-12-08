import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:finmate/core/database/sync_service.dart';
import 'package:finmate/features/auth/presentation/controllers/auth_controller.dart';
import 'package:finmate/features/transactions/data/transaction_repository.dart';
import 'package:finmate/features/transactions/presentation/controllers/data_refresh.dart';
import 'package:finmate/features/transactions/domain/entities/transaction_entity.dart';
import 'package:finmate/features/transactions/domain/entities/transaction_page.dart';

/// Tạo lại (và tải lại) khi đổi người dùng; chưa đăng nhập thì rỗng và không gọi API
final transactionControllerProvider =
    StateNotifierProvider<
      TransactionController,
      AsyncValue<List<TransactionEntity>>
    >((ref) {
      final signedIn = ref.watch(currentUserIdProvider) != null;
      return TransactionController(
        repository: ref.watch(transactionRepositoryProvider),
        syncService: ref.watch(syncServiceProvider),
        enabled: signedIn,
        onDataChanged: () => refreshDerivedData(ref),
      );
    });

class TransactionController
    extends StateNotifier<AsyncValue<List<TransactionEntity>>> {
  final TransactionRepository repository;
  final SyncService syncService;

  /// Gọi sau khi dữ liệu ghi thành công (tạo/chuyển/xác nhận giao dịch, hoặc đồng bộ được hàng đợi
  /// offline). Trả về Future (không phải VoidCallback) và LUÔN được await ở mọi nơi gọi trong file
  /// này — để widget home-screen (syncAllWidgets, tận cùng của refreshDerivedData) nhận dữ liệu mới
  /// XONG rồi hàm tạo/xác nhận giao dịch mới thật sự return, tránh race: trước đây fire-and-forget
  /// nên người dùng thoát app ngay sau khi lưu có thể thoát TRƯỚC khi widget kịp nhận dữ liệu mới,
  /// phải mở lại app 1 lần nữa mới thấy số đúng.
  final Future<void> Function()? onDataChanged;

  TransactionType? _filter;
  DateTime? _from;
  DateTime? _to;
  bool _draftsOnly = false;
  String? _cursor;
  bool _loadingMore = false;
  int _gen = 0;

  TransactionController({
    required this.repository,
    required this.syncService,
    bool enabled = true,
    this.onDataChanged,
  }) : super(enabled ? const AsyncValue.loading() : const AsyncValue.data([])) {
    if (enabled) loadTransactions();
  }

  /// Bộ lọc loại giao dịch đang áp dụng (null = tất cả)
  TransactionType? get filter => _filter;

  /// Khoảng ngày đang lọc (ngày đầu và ngày cuối, gồm cả hai, giờ địa phương); null = không lọc
  DateTime? get fromDay => _from;
  DateTime? get toDay => _to;

  /// Đang xem danh sách nháp (chưa xác nhận); khi đó bộ lọc loại bị bỏ qua
  bool get draftsOnly => _draftsOnly;

  /// Còn trang tiếp theo trên server
  bool get hasMore => _cursor != null;

  /// Tải trang đầu; trước đó thử đồng bộ hàng đợi offline (lỗi đồng bộ không chặn việc tải)
  Future<void> loadTransactions() async {
    state = const AsyncValue.loading();
    // Chế độ/bộ lọc chốt ngay đây: tải chậm của chế độ cũ không được ghi đè kết quả của chế độ mới.
    final gen = ++_gen;
    final draftsOnly = _draftsOnly;
    final filter = _filter;
    final from = _from;
    final to = _to;
    try {
      var synced = 0;
      try {
        synced = await syncService.processQueue();
      } catch (_) {}
      final page = await _fetch(draftsOnly, filter, from, to);
      if (!mounted) return;
      if (synced > 0) await onDataChanged?.call();
      if (gen != _gen) return;
      _cursor = page.nextCursor;
      state = AsyncValue.data(page.items);
    } catch (e, st) {
      if (mounted && gen == _gen) state = AsyncValue.error(e, st);
    }
  }

  Future<void> loadMore() async {
    final cursor = _cursor;
    final current = state.value;
    if (cursor == null || current == null || _loadingMore) return;

    final gen = _gen;
    _loadingMore = true;
    try {
      final page = await _fetch(_draftsOnly, _filter, _from, _to, cursor: cursor);
      if (!mounted || gen != _gen) return;
      _cursor = page.nextCursor;
      state = AsyncValue.data([...current, ...page.items]);
    } catch (_) {
      // Giữ nguyên danh sách hiện có; người dùng có thể cuộn để thử lại
    } finally {
      _loadingMore = false;
    }
  }

  Future<TransactionPage> _fetch(
    bool draftsOnly,
    TransactionType? filter,
    DateTime? from,
    DateTime? to, {
    String? cursor,
  }) => repository.getTransactions(
    type: draftsOnly ? null : filter,
    // Nháp không lọc theo ngày; "toDate" là mili-giây cuối cùng của ngày cuối
    fromDate: draftsOnly ? null : from,
    toDate: draftsOnly || to == null
        ? null
        : DateTime(
            to.year,
            to.month,
            to.day + 1,
          ).subtract(const Duration(milliseconds: 1)),
    cursor: cursor,
    status: draftsOnly ? TransactionStatus.draft : TransactionStatus.confirmed,
  );

  /// Chế độ nháp là trạng thái dùng chung của provider: màn nháp phải gọi `setDraftsOnly(false)` khi rời đi.
  Future<void> setDraftsOnly(bool value) {
    _draftsOnly = value;
    _cursor = null;
    return loadTransactions();
  }

  /// Lọc theo tháng (truyền ngày bất kỳ trong tháng); null = bỏ lọc
  Future<void> setMonth(DateTime? month) => month == null
      ? setRange(null, null)
      : setRange(
          DateTime(month.year, month.month),
          DateTime(month.year, month.month + 1, 0),
        );

  /// Lọc theo khoảng ngày (gồm cả hai đầu); null = bỏ lọc
  Future<void> setRange(DateTime? from, DateTime? to) {
    _from = from == null ? null : DateTime(from.year, from.month, from.day);
    _to = to == null ? null : DateTime(to.year, to.month, to.day);
    _cursor = null;
    return loadTransactions();
  }

  Future<void> setFilter(TransactionType? type) {
    _filter = type;
    _cursor = null;
    return loadTransactions();
  }

  Future<void> _prepend(TransactionEntity tx) async {
    if (mounted && !_draftsOnly && (_filter == null || tx.type == _filter)) {
      // Lưu lại (server trả 200 bản đã có) không được hiện hai dòng cùng một giao dịch.
      state = AsyncValue.data([
        tx,
        ...(state.value ?? const []).where((t) => t.id != tx.id),
      ]);
    }
    if (mounted) await onDataChanged?.call();
  }

  Future<void> createTransaction({
    required String accountId,
    String? categoryId,
    required BigInt amountCents,
    required TransactionType type,
    String? merchantName,
    String description = '',
    required DateTime date,
    String source = 'Manual',
    String? receiptScanId,
    String? receiptGroup,
    String? clientRequestId,
  }) async {
    final tx = await repository.createTransaction(
      accountId: accountId,
      categoryId: categoryId,
      amountCents: amountCents,
      type: type,
      merchantName: merchantName,
      description: description,
      date: date,
      source: source,
      receiptScanId: receiptScanId,
      receiptGroup: receiptGroup,
      clientRequestId: clientRequestId,
    );
    await _prepend(tx);
  }

  /// Xác nhận nháp: gỡ khỏi danh sách nháp rồi báo dữ liệu đổi (số dư/báo cáo thay đổi).
  Future<void> confirmDraft(String id, {String? categoryId}) async {
    await repository.confirmDraft(id, categoryId: categoryId);
    if (!mounted) return;
    state = AsyncValue.data(
      (state.value ?? const <TransactionEntity>[])
          .where((t) => t.id != id)
          .toList(),
    );
    await onDataChanged?.call();
  }

  Future<void> saveDraft({
    required String id,
    required String accountId,
    String? categoryId,
    required BigInt amountCents,
    required TransactionType type,
    required DateTime date,
    String? merchantName,
    String description = '',
    String? toAccountId,
  }) async {
    final saved = await repository.updateDraft(
      id: id,
      accountId: accountId,
      categoryId: categoryId,
      amountCents: amountCents,
      type: type,
      date: date,
      merchantName: merchantName,
      description: description,
      toAccountId: toAccountId,
    );
    if (!mounted) return;
    state = AsyncValue.data([
      for (final t in state.value ?? const <TransactionEntity>[])
        t.id == id ? saved : t,
    ]);
  }

  /// Chia sẻ giao dịch vào nhóm. BE trả 204 (không có body) nên tự cập nhật state local bằng [TransactionEntity.withGroupId].
  Future<void> shareToGroup({
    required String id,
    required String groupId,
    String? groupCategoryId,
  }) async {
    await repository.shareTransaction(
      id: id,
      groupId: groupId,
      groupCategoryId: groupCategoryId,
    );
    if (!mounted) return;
    state = AsyncValue.data([
      for (final t in state.value ?? const <TransactionEntity>[])
        t.id == id ? t.withGroupId(groupId) : t,
    ]);
  }

  /// Bỏ chia sẻ giao dịch khỏi nhóm.
  Future<void> unshareFromGroup(String id) async {
    await repository.unshareTransaction(id);
    if (!mounted) return;
    state = AsyncValue.data([
      for (final t in state.value ?? const <TransactionEntity>[])
        t.id == id ? t.withGroupId(null) : t,
    ]);
  }

  /// Xoá vĩnh viễn một giao dịch: gọi API trước, chỉ gỡ khỏi state/báo đổi dữ liệu khi server xoá
  /// thành công, để lỗi (nếu có) được ném lên cho màn gọi xử lý thay vì báo thành công giả.
  Future<void> deleteTransaction(String id) async {
    await repository.deleteTransaction(id);
    if (!mounted) return;
    state = AsyncValue.data(
      (state.value ?? const <TransactionEntity>[])
          .where((t) => t.id != id)
          .toList(),
    );
    await onDataChanged?.call();
  }

  Future<void> transferInternal({
    required BigInt amountCents,
    required String fromAccountId,
    required String toAccountId,
    String description = '',
    required DateTime date,
  }) async {
    final tx = await repository.transferInternal(
      amountCents: amountCents,
      fromAccountId: fromAccountId,
      toAccountId: toAccountId,
      description: description,
      date: date,
    );
    await _prepend(tx);
  }
}
