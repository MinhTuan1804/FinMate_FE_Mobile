import 'dart:async';
import 'dart:convert';

import 'package:finmate/core/config/app_config_repository.dart';
import 'package:finmate/core/network/api_client.dart';
import 'package:finmate/core/network/api_exceptions.dart';
import 'package:finmate/core/network/token_storage.dart';
import 'package:finmate/features/auth/domain/entities/consent.dart';
import 'package:finmate/features/auth/domain/entities/user_profile.dart';

abstract class IAuthRepository {
  Future<UserProfile> login({required String email, required String password});
  Future<void> register({required String email, required String password, required String displayName});

  /// Trả về true nếu server cấp token khi xác thực thành công (đã lưu vào TokenStorage)
  Future<bool> verifyEmail({required String email, required String code});
  Future<void> resendVerification({required String email});

  /// POST /auth/forgot-password: luôn trả 204 dù email có tồn tại hay không (chống dò email)
  Future<void> forgotPassword({required String email});

  /// POST /auth/reset-password: sai email/mã sẽ ném lỗi, màn hình xử lý hiển thị lại
  Future<void> resetPassword({required String email, required String code, required String newPassword});
  Future<UserProfile> googleLogin({required String idToken});
  Future<UserProfile> getMe();
  /// PATCH /users/me; [monthlyIncomeCents] null nghĩa là giữ nguyên
  Future<UserProfile> updateProfile({required String displayName, int? monthlyIncomeCents});

  /// POST /users/me/consents: ghi đồng ý với đúng phiên bản câu chữ app đang hiển thị (server 409 nếu đã khác)
  /// [version] là bắt buộc với [ConsentKind.terms]: số phiên bản của văn bản máy chủ mà người dùng vừa đọc.
  Future<UserProfile> acceptConsent(ConsentKind kind, {int? version});

  /// DELETE /users/me/consents/{kind}: rút lại đồng ý AI hoặc đồng ý đóng góp dữ liệu (rút đóng góp thì server xóa dữ liệu đã đóng góp)
  Future<UserProfile> withdrawConsent(ConsentKind kind);
  Future<void> updateNotificationPrefs(NotificationPrefs prefs);
  Future<void> logout();

  /// POST /auth/logout-all: thu hồi refresh token của MỌI thiết bị (kể cả thiết bị này), rồi xóa token cục bộ.
  Future<void> logoutAllDevices();

  /// POST /auth/change-password: BE thu hồi mọi phiên cũ nên token cục bộ bị xóa theo, người dùng phải đăng nhập lại.
  Future<void> changePassword({required String currentPassword, required String newPassword});

  /// POST /auth/account/deletion-otp: gửi mã 6 số qua email cho tài khoản không có mật khẩu (chỉ Google).
  Future<void> requestAccountDeletionOtp();

  /// DELETE /auth/account: BE khóa tài khoản ngay, xóa hẳn dữ liệu vào ngày trả về (`scheduledHardDeleteAt`, theo cấu hình server).
  /// Xác thực bằng [password] hoặc, với tài khoản chỉ có Google, [otp]. Token cục bộ bị xóa theo.
  Future<DateTime?> deleteAccount({String? password, String? otp});
  Future<bool> isAuthenticated();
}

class AuthRepository implements IAuthRepository {
  final ApiClient apiClient;
  final ITokenStorage tokenStorage;

  /// Hồ sơ lần cuối tải được, cho [getMe] lúc mất mạng; null = không lưu
  final AppConfigStore? profileStore;

  AuthRepository({
    required this.apiClient,
    required this.tokenStorage,
    this.profileStore,
  });

  @override
  Future<UserProfile> login({required String email, required String password}) async {
    final response = await apiClient.post(
      '/api/v1/auth/login',
      data: {'email': email, 'password': password},
      fromJsonT: (json) => json as Map<String, dynamic>,
    );

    final data = response.data!;
    if (data['mustChangePassword'] == true) {
      // Mật khẩu tạm từ email mời: máy chủ chỉ cho đổi mật khẩu, nên lưu token để gọi đổi và chưa tải hồ sơ
      _forgetProfile();
      await tokenStorage.saveTokens(accessToken: data['accessToken'] as String, refreshToken: data['refreshToken'] as String);
      throw ApiException(message: 'Bạn cần đổi mật khẩu tạm trước khi dùng tiếp.', code: 'AUTH_PASSWORD_CHANGE_REQUIRED', statusCode: 403);
    }
    return _saveTokensAndLoadProfile(data);
  }

  /// Backend chỉ trả token khi đăng nhập; hồ sơ lấy riêng từ users/me
  Future<UserProfile> _saveTokensAndLoadProfile(Map<String, dynamic> data) async {
    // Phiên mới: bỏ hồ sơ của người dùng trước, để getMe lỗi mạng không trả nhầm hồ sơ người khác
    _forgetProfile();
    await tokenStorage.saveTokens(
      accessToken: data['accessToken'] as String,
      refreshToken: data['refreshToken'] as String,
    );
    return getMe();
  }

  @override
  Future<void> register({
    required String email,
    required String password,
    required String displayName,
  }) async {
    await apiClient.post(
      '/api/v1/auth/register',
      data: {'email': email, 'password': password, 'displayName': displayName},
      fromJsonT: (json) => json,
    );
  }

  @override
  Future<bool> verifyEmail({required String email, required String code}) async {
    final response = await apiClient.post(
      '/api/v1/auth/verify-email',
      data: {'email': email, 'code': code},
      fromJsonT: (json) => json,
    );

    // Swagger không mô tả response: nếu server trả token thì đăng nhập luôn
    final data = response.data;
    if (data is Map<String, dynamic>) {
      final accessToken = data['accessToken'];
      final refreshToken = data['refreshToken'];
      if (accessToken is String && accessToken.isNotEmpty && refreshToken is String && refreshToken.isNotEmpty) {
        _forgetProfile();
        await tokenStorage.saveTokens(accessToken: accessToken, refreshToken: refreshToken);
        return true;
      }
    }
    return false;
  }

  @override
  Future<void> resendVerification({required String email}) async {
    await apiClient.post(
      '/api/v1/auth/resend-verification',
      data: {'email': email},
      fromJsonT: (json) => json,
    );
  }

  @override
  Future<void> forgotPassword({required String email}) async {
    await apiClient.post(
      '/api/v1/auth/forgot-password',
      data: {'email': email},
      fromJsonT: (json) => json,
    );
  }

  @override
  Future<void> resetPassword({required String email, required String code, required String newPassword}) async {
    await apiClient.post(
      '/api/v1/auth/reset-password',
      data: {'email': email, 'code': code, 'newPassword': newPassword},
      fromJsonT: (json) => json,
    );
  }

  @override
  Future<UserProfile> googleLogin({required String idToken}) async {
    final response = await apiClient.post(
      '/api/v1/auth/google',
      data: {'idToken': idToken},
      fromJsonT: (json) => json as Map<String, dynamic>,
    );

    return _saveTokensAndLoadProfile(response.data!);
  }

  /// Mất mạng hay server lỗi tạm (500, 429) thì trả hồ sơ lần trước (lưu ở [profileStore]) để người còn token vẫn vào được app; không có bản lưu thì ném lỗi như cũ.
  /// Chỉ được gọi khi đã có token, nên bản lưu của người đã đăng xuất không bao giờ được dùng.
  @override
  Future<UserProfile> getMe() async {
    try {
      Object? raw;
      final response = await apiClient.get(
        '/api/v1/users/me',
        cacheOffline: false,
        fromJsonT: (json) {
          raw = json;
          return UserProfile.fromJson(json as Map<String, dynamic>);
        },
      );
      // Bản lưu chỉ dùng khi mất mạng: ghi chạy nền, không bắt người dùng chờ đĩa
      unawaited(_writeProfile(jsonEncode(raw)));
      return response.data!;
    } on ApiException catch (e) {
      // Chỉ 401/403 mới là hết quyền; lỗi khác không được biến người còn token thành chưa đăng nhập
      if (e.statusCode == 401 || e.statusCode == 403) rethrow;
      await _profileWrites; // lệnh xoá/ghi đang chờ phải xong trước khi đọc
      final cached = await profileStore?.read();
      if (cached == null || cached.isEmpty) rethrow;
      return UserProfile.fromJson(jsonDecode(cached) as Map<String, dynamic>);
    }
  }

  @override
  Future<UserProfile> updateProfile({required String displayName, int? monthlyIncomeCents}) async {
    final response = await apiClient.patch(
      '/api/v1/users/me',
      data: {'displayName': displayName, 'monthlyIncomeCents': monthlyIncomeCents},
      fromJsonT: (json) => UserProfile.fromJson(json as Map<String, dynamic>),
    );
    return response.data!;
  }

  @override
  Future<UserProfile> acceptConsent(ConsentKind kind, {int? version}) async {
    // Điều khoản + Chính sách: phiên bản do Admin xuất bản ở máy chủ, nên lấy từ chính văn bản vừa hiển thị (không có số cứng trong app).
    final sent = kind == ConsentKind.terms ? version : ConsentVersions.of(kind);
    if (sent == null) throw ArgumentError('Đồng ý Điều khoản cần số phiên bản của văn bản đã hiển thị.');
    final response = await apiClient.post(
      '/api/v1/users/me/consents',
      data: {'kind': kind.name, 'version': sent},
      fromJsonT: (json) => UserProfile.fromJson(json as Map<String, dynamic>),
    );
    return response.data!;
  }

  @override
  Future<UserProfile> withdrawConsent(ConsentKind kind) async {
    await apiClient.delete('/api/v1/users/me/consents/${kind.name}');
    _forgetProfile(); // tải lại lỗi thì báo lỗi, không trả hồ sơ cũ còn đồng ý
    return getMe(); // ApiClient.delete không đọc phần thân; rút lại đồng ý hiếm nên thêm một lượt gọi là chấp nhận được
  }

  @override
  Future<void> updateNotificationPrefs(NotificationPrefs prefs) async {
    await apiClient.patch(
      '/api/v1/users/me/notification-prefs',
      data: prefs.toJson(),
      fromJsonT: (json) => json,
    );
  }

  @override
  Future<void> logout() async {
    final refreshToken = await tokenStorage.getRefreshToken();
    if (refreshToken != null) {
      try {
        await apiClient.post(
          '/api/v1/auth/logout',
          data: {'refreshToken': refreshToken},
          fromJsonT: (json) => json,
        );
      } catch (_) {
        // Tiếp tục xóa token cục bộ kể cả khi server trả lỗi
      }
    }
    await tokenStorage.clearTokens();
    _forgetProfile();
  }

  @override
  Future<void> logoutAllDevices() async {
    await apiClient.post('/api/v1/auth/logout-all', fromJsonT: (json) => json);
    await tokenStorage.clearTokens();
    _forgetProfile();
  }

  @override
  Future<void> changePassword({required String currentPassword, required String newPassword}) async {
    await apiClient.post(
      '/api/v1/auth/change-password',
      data: {'currentPassword': currentPassword, 'newPassword': newPassword},
      fromJsonT: (json) => json,
    );
    await tokenStorage.clearTokens();
    _forgetProfile();
  }

  @override
  Future<void> requestAccountDeletionOtp() async {
    await apiClient.post('/api/v1/auth/account/deletion-otp', fromJsonT: (json) => json);
  }

  @override
  Future<DateTime?> deleteAccount({String? password, String? otp}) async {
    final response = await apiClient.deleteWithResult<Map<String, dynamic>>(
      '/api/v1/auth/account',
      data: {if (password != null) 'password': password, if (otp != null) 'otp': otp},
      fromJsonT: (json) => json is Map<String, dynamic> ? json : <String, dynamic>{},
    );
    await tokenStorage.clearTokens();
    _forgetProfile();
    return DateTime.tryParse(response.data?['scheduledHardDeleteAt'] as String? ?? '');
  }

  @override
  Future<bool> isAuthenticated() => tokenStorage.hasAccessToken();

  /// Xoá hồ sơ lưu cho lúc mất mạng (thông tin cá nhân): khi phiên kết thúc hoặc trước khi mở phiên mới
  void _forgetProfile() => unawaited(_writeProfile(''));

  Future<void> _profileWrites = Future.value();

  /// Ghi lần lượt theo đúng thứ tự gọi: bản ghi nền cũ không được chạy sau lệnh xoá. Hồ sơ về muộn khi đã đăng xuất thì bỏ.
  Future<void> _writeProfile(String value) => _profileWrites = _profileWrites.then((_) async {
        if (value.isNotEmpty && !await tokenStorage.hasAccessToken()) return;
        await profileStore?.write(value);
      }).catchError((Object _) {});
}
