import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:finmate/core/network/api_client.dart';
import 'package:finmate/features/auth/presentation/controllers/auth_controller.dart';
import 'package:finmate/features/net_worth/domain/net_worth.dart';

/// autoDispose: server tính lúc đọc, mỗi lần mở màn là tải lại.
final netWorthProvider = FutureProvider.autoDispose<NetWorthEntity>((ref) async {
  final ApiClient apiClient = ref.watch(apiClientProvider);
  final response = await apiClient.get(
    '/api/v1/me/net-worth',
    fromJsonT: (json) => NetWorthEntity.fromJson(json as Map<String, dynamic>),
  );
  return response.data!;
});
