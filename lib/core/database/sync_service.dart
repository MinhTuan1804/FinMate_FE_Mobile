import 'dart:convert';
import 'package:finmate/core/database/app_database.dart';
import 'package:finmate/core/network/api_client.dart';
import 'package:finmate/core/network/api_exceptions.dart';
import 'package:finmate/features/transactions/data/local_transaction_mapper.dart';
import 'package:finmate/features/transactions/domain/entities/transaction_entity.dart';

/// Giãn dần các lần tự gửi lại khi không tiến triển (máy chủ lỗi, đang chặn vì quá nhiều yêu cầu, giao dịch bị từ chối):
/// cách nhau 2, 4, 8 rồi tối đa [maxTicks] nhịp.
class RetryBackoff {
  RetryBackoff({this.maxTicks = 12});

  final int maxTicks;
  int _gap = 1, _skip = 0;

  /// Gọi mỗi nhịp; true = nhịp này được gửi
  bool ready() {
    if (_skip > 0) {
      _skip--;
      return false;
    }
    return true;
  }

  void result({required bool progressed}) {
    if (progressed) return reset();
    _gap = _gap * 2 > maxTicks ? maxTicks : _gap * 2;
    _skip = _gap - 1;
  }

  void reset() {
    _gap = 1;
    _skip = 0;
  }
}

/// Dịch vụ đồng bộ hàng đợi ghi ngoại tuyến lên Backend
class SyncService {
  /// Số lần server được phép từ chối trước khi giao dịch bị đánh dấu "failed"
  static const maxRetries = 5;

  final AppDatabase db;
  final ApiClient apiClient;

  SyncService({required this.db, required this.apiClient});

  /// Gửi tuần tự (FIFO) các bản ghi trong SyncQueue. Trả về số bản ghi đã đồng bộ.
  /// - Mất mạng: dừng ngay, không tính là thất bại.
  /// - Server từ chối: tăng retryCount; đủ [maxRetries] thì đánh dấu failed và bỏ qua từ đó.
  /// Chỉ một lượt chạy một lúc (gọi từ nhiều nơi: tải danh sách, lưu nháp, có mạng lại): lượt gọi sau dùng chung kết quả lượt đang chạy.
  static Future<int>? _running;
  static bool _again = false;

  Future<int> processQueue() {
    final running = _running;
    if (running != null) {
      _again = true; // mục vừa xếp thêm không nằm trong lượt đang chạy: chạy tiếp một lượt nữa
      return running;
    }
    return _running = _drain().whenComplete(() => _running = null);
  }

  /// Chờ lượt đồng bộ đang chạy (nếu có) xong, để biết chắc một mục đã gửi hay chưa
  static Future<void> idle() async {
    try {
      await _running;
    } catch (_) {}
  }

  Future<int> _drain() async {
    var total = 0;
    do {
      _again = false;
      total += await _process();
    } while (_again);
    return total;
  }

  /// Máy chủ từ chối chính giao dịch này (gửi lại cũng vậy). Lỗi còn lại (hết phiên, quá tải, lỗi máy chủ, đang xử lý,
  /// trang lỗi của đường hầm không kèm mã) là tạm thời.
  static bool _rejected(ApiException e) {
    final status = e.statusCode;
    if (status == 400 || status == 422) return true;
    return e.code != null && e.code != 'TRANSACTION_REQUEST_IN_PROGRESS' && const [403, 404, 409].contains(status);
  }

  Future<int> _process() async {
    final items = await db.getPendingSyncItems();
    var syncedCount = 0;

    for (final item in items) {
      if (item.retryCount >= maxRetries) continue;

      try {
        final payload = jsonDecode(item.payload) as Map<String, dynamic>;
        final response = await apiClient.post(item.endpoint, data: payload, fromJsonT: (json) => json);

        // Đọc phản hồi trước rồi mới đổi dòng tạm sang bản server trong một lần: phản hồi lỗi thì dòng tạm vẫn còn
        final data = response.data;
        final server = data is Map<String, dynamic> ? TransactionEntity.fromJson(data).copyWith(isSynced: true) : null;
        await db.transaction(() async {
          await db.removeSyncItem(item.id);
          await db.addSettling(item); // còn cộng tạm cho tới khi số của server được tải lại
          await db.deleteTransactionByClientRequestId(item.clientRequestId);
          if (server != null) await db.insertLocalTransaction(toCompanion(server));
        });
        syncedCount++;
      } on NetworkException {
        break;
      } on ApiException catch (e) {
        // Lỗi tạm: dừng lượt này, không tính vào số lần thử để giao dịch không bị đánh dấu lỗi oan
        // 500 có thể do chính mục này: để nó lại (không tính lần thử) và gửi tiếp, không chặn cả hàng đợi
        if (e.statusCode == 500) continue;
        if (!_rejected(e)) break;
        await db.saveSyncError(item.clientRequestId, e.message);
        await db.incrementRetryCount(item.id, item.retryCount);
        if (item.retryCount + 1 >= maxRetries) {
          await db.markSyncFailed(item.clientRequestId);
        }
      } catch (_) {
        await db.incrementRetryCount(item.id, item.retryCount);
        if (item.retryCount + 1 >= maxRetries) {
          await db.markSyncFailed(item.clientRequestId);
        }
      }
    }

    return syncedCount;
  }
}
