import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:finmate/core/network/api_client.dart';
import 'package:finmate/features/auth/presentation/controllers/auth_controller.dart' show apiClientProvider;

final notificationFilterRepositoryProvider = Provider<NotificationFilterRepository>(
  (ref) => NotificationFilterRepository(apiClient: ref.watch(apiClientProvider)),
);

/// Dấu hiệu để native loại thông báo chắc chắn không phải giao dịch trước khi gửi. Nguồn là từ vựng thông báo của AI Service
/// (admin sửa một chỗ); app chỉ chuyển tiếp xuống native, không tự giữ từ khóa nào.
class NotificationFilterMarkers {
  final List<String> nonFinancial;
  final List<String> financial;

  const NotificationFilterMarkers({required this.nonFinancial, required this.financial});

  factory NotificationFilterMarkers.fromJson(Map<String, dynamic> json) => NotificationFilterMarkers(
        nonFinancial: _strings(json['nonFinancialMarkers']),
        financial: _strings(json['financialMarkers']),
      );

  static List<String> _strings(Object? value) => value is List ? value.whereType<String>().toList() : const [];
}

class NotificationFilterRepository {
  final ApiClient apiClient;

  NotificationFilterRepository({required this.apiClient});

  /// Null khi không lấy được: caller giữ danh sách cũ ở native (chưa từng có thì native gửi hết thông báo như trước).
  Future<NotificationFilterMarkers?> fetch() async {
    final response = await apiClient.get(
      '/api/v1/notifications/filter-vocabulary',
      fromJsonT: (json) => NotificationFilterMarkers.fromJson(json as Map<String, dynamic>),
    );
    return response.data;
  }
}
