import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:finmate/core/network/api_client.dart';
import 'package:finmate/features/auth/presentation/controllers/auth_controller.dart';
import 'package:finmate/features/safe_spend/domain/safe_spend.dart';

final costDeclarationRepositoryProvider = Provider<CostDeclarationRepository>(
  (ref) => CostDeclarationRepository(apiClient: ref.watch(apiClientProvider)),
);

class CostDeclarationRepository {
  static const _path = '/api/v1/me/cost-declarations';

  final ApiClient apiClient;

  CostDeclarationRepository({required this.apiClient});

  Future<CostDeclarationEntity> get() async {
    final response = await apiClient.get(
      _path,
      fromJsonT: (json) => CostDeclarationEntity.fromJson(json as Map<String, dynamic>),
    );
    return response.data!;
  }

  /// Thay toàn bộ: nhóm không có trong [confirmed] trở về chưa xác nhận.
  Future<void> save(List<String> confirmed, BigInt? savingAmountCents) async {
    await apiClient.put(
      _path,
      data: {'confirmed': confirmed, 'savingAmountCents': savingAmountCents?.toInt()},
      fromJsonT: (json) => CostDeclarationEntity.fromJson(json as Map<String, dynamic>),
    );
  }
}
