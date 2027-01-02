import 'dart:async';
import 'dart:convert';
import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart' show ValueNotifier, kReleaseMode;
import 'package:finmate/core/network/api_exceptions.dart';
import 'package:finmate/core/network/api_response.dart';
import 'package:finmate/core/network/auth_interceptor.dart';
import 'package:finmate/core/network/token_storage.dart';

/// Nơi giữ bản trả về của lệnh GET để mở lại khi mất mạng (database của người đang đăng nhập)
abstract class ResponseCache {
  Future<String?> cachedResponse(String key);
  Future<void> saveResponse(String key, String body);
  /// Các khoá đã lưu bắt đầu bằng [prefix], mới lưu nhất trước
  Future<List<String>> cachedKeys(String prefix, {required int limit});
}

/// Central HTTP API Client cho ứng dụng FinMate
class ApiClient {
  final Dio dio;
  final ITokenStorage tokenStorage;

  /// Gắn khi có người đăng nhập (xem `databaseProvider`); null = không lưu, không đọc bản lưu
  ResponseCache? responseCache;

  /// Đồng hồ cho bản lưu theo ngày; test đổi được
  DateTime Function() now = DateTime.now;

  /// Gọi một lần khi một lệnh thành công ngay sau lúc mất mạng (vd. gửi hàng đợi đồng bộ)
  void Function()? onBackOnline;

  /// true từ lần gọi đầu tiên bị lỗi mạng tới lần gọi thành công kế tiếp; giao diện nghe để báo "đang ngoại tuyến"
  final ValueNotifier<bool> offline = ValueNotifier(false);

  // Mặc định trỏ tới tunnel ngrok. Ghi đè khi cần:
  // --dart-define=API_BASE_URL=http://10.0.2.2:8080
  static const String defaultBaseUrl = String.fromEnvironment(
    'API_BASE_URL',
    // Bản release không có mặc định: phải truyền --dart-define=API_BASE_URL, không để lộ dữ liệu qua đường hầm của máy dev.
    defaultValue: kReleaseMode ? '' : 'https://finlike-lorrie-refreshfully.ngrok-free.dev',
  );

  ApiClient({
    String baseUrl = defaultBaseUrl,
    required this.tokenStorage,
    void Function()? onSessionExpired,
    void Function()? onAccountLocked,
    Dio? customDio,
  }) : dio = customDio ??
            Dio(BaseOptions(
              baseUrl: baseUrl,
              connectTimeout: const Duration(seconds: 15),
              receiveTimeout: const Duration(seconds: 15),
              headers: {
                'Content-Type': 'application/json',
                'Accept': 'application/json',
                // Bỏ qua trang cảnh báo HTML của ngrok bản free (vô hại với backend thật)
                'ngrok-skip-browser-warning': 'true',
              },
            )) {
    dio.interceptors.add(AuthInterceptor(
      dio: dio,
      tokenStorage: tokenStorage,
      onSessionExpired: onSessionExpired,
      onAccountLocked: onAccountLocked,
    ));
  }

  /// Tải lại những bản đã lưu dưới [prefix] (vd. báo cáo) sau khi dữ liệu đổi, để lần mất mạng sau không xem số cũ.
  Future<void> refreshCached(String prefix) async {
    final cache = responseCache;
    if (cache == null || offline.value) return;
    try {
      for (final key in await cache.cachedKeys(prefix, limit: 12)) {
        final uri = Uri.parse(key);
        await get(uri.path, queryParameters: uri.queryParameters.isEmpty ? null : uri.queryParameters, fromJsonT: (json) => json);
      }
    } catch (_) {} // làm mới nền: lỗi thì giữ bản cũ
  }

  /// GET; có mạng thì lưu bản trả về, mất mạng thì trả bản lưu lần trước (nếu có) thay vì ném [NetworkException].
  /// [cacheOffline] = false cho chỗ tự lo phần offline (vd. danh sách giao dịch đọc SQLite có cả giao dịch chưa đồng bộ).
  /// [todayOnly] cho số chỉ đúng trong ngày (đã chi hôm nay, mức chi an toàn): bản lưu của ngày khác coi như không có.
  Future<ApiResponse<T>> get<T>(
    String path, {
    Map<String, dynamic>? queryParameters,
    bool cacheOffline = true,
    bool todayOnly = false,
    required T Function(dynamic json) fromJsonT,
  }) async {
    final cache = cacheOffline ? responseCache : null;
    var key = Uri(path: path, queryParameters: queryParameters?.map((k, v) => MapEntry(k, '$v'))).toString();
    if (todayOnly) {
      final day = now();
      key = '$key@${day.year}-${day.month}-${day.day}';
    }
    try {
      final response = await dio.get(path, queryParameters: queryParameters);
      final parsed = _parse(response, fromJsonT);
      final body = response.data;
      if (cache != null && body is Map) {
        // Lưu chạy nền: bản dự phòng không được làm chậm hay làm hỏng lệnh đã thành công
        unawaited(cache.saveResponse(key, jsonEncode(body)).catchError((Object _) {}));
      }
      return parsed;
    } on DioException catch (e) {
      final error = _handleError(e);
      if (error is NetworkException && cache != null) {
        // Bản lưu hỏng hoặc database đã đóng (vừa đổi người dùng) thì vẫn báo mất mạng như chưa có bản lưu
        try {
          final raw = await cache.cachedResponse(key);
          if (raw != null) {
            return _parse(Response(requestOptions: e.requestOptions, data: jsonDecode(raw), statusCode: 200), fromJsonT, fromCache: true);
          }
        } catch (_) {}
      }
      throw error;
    }
  }

  Future<ApiResponse<T>> post<T>(
    String path, {
    dynamic data,
    Map<String, dynamic>? queryParameters,
    // Chỉ cho lệnh biết là chậm (vd. AI chọn cách quản lý ~7 giây); lệnh thường giữ hạn chờ mặc định.
    Duration? receiveTimeout,
    Map<String, String>? headers,
    required T Function(dynamic json) fromJsonT,
  }) async {
    try {
      final response = await dio.post(
        path,
        data: data,
        queryParameters: queryParameters,
        options: receiveTimeout == null && headers == null ? null : Options(receiveTimeout: receiveTimeout, headers: headers),
      );
      return _parse(response, fromJsonT);
    } on DioException catch (e) {
      throw _handleError(e);
    }
  }

  Future<ApiResponse<T>> put<T>(
    String path, {
    dynamic data,
    required T Function(dynamic json) fromJsonT,
  }) async {
    try {
      final response = await dio.put(path, data: data);
      return _parse(response, fromJsonT);
    } on DioException catch (e) {
      throw _handleError(e);
    }
  }

  Future<ApiResponse<T>> patch<T>(
    String path, {
    dynamic data,
    required T Function(dynamic json) fromJsonT,
  }) async {
    try {
      final response = await dio.patch(path, data: data);
      return _parse(response, fromJsonT);
    } on DioException catch (e) {
      throw _handleError(e);
    }
  }

  Future<void> delete(String path, {dynamic data}) async {
    try {
      await dio.delete(path, data: data);
    } on DioException catch (e) {
      throw _handleError(e);
    }
  }

  /// DELETE mà server trả dữ liệu (vd. `{revoked: n}`); [delete] bỏ qua thân phản hồi.
  Future<ApiResponse<T>> deleteWithResult<T>(
    String path, {
    dynamic data,
    required T Function(dynamic json) fromJsonT,
  }) async {
    try {
      final response = await dio.delete(path, data: data);
      return _parse(response, fromJsonT);
    } on DioException catch (e) {
      throw _handleError(e);
    }
  }

  Future<ApiResponse<T>> uploadFile<T>(
    String path, {
    required FormData formData,
    required T Function(dynamic json) fromJsonT,
  }) async {
    try {
      final response = await dio.post(
        path,
        data: formData,
        // OCR hóa đơn mất 5-35 giây (đo trên máy thật); chờ 15 giây như lệnh thường thì app báo "mất mạng" dù backend vẫn xử lý xong.
        options: Options(contentType: 'multipart/form-data', receiveTimeout: const Duration(seconds: 90), sendTimeout: const Duration(seconds: 60)),
      );
      return _parse(response, fromJsonT);
    } on DioException catch (e) {
      throw _handleError(e);
    }
  }

  /// Parse phản hồi chuẩn; nếu server trả về không phải JSON (HTML từ proxy/tunnel, lỗi 502...)
  /// thì ném ApiException thân thiện thay vì lỗi ép kiểu.
  ApiResponse<T> _parse<T>(Response response, T Function(dynamic json) fromJsonT, {bool fromCache = false}) {
    if (!fromCache && offline.value) {
      offline.value = false;
      onBackOnline?.call();
    }
    final body = response.data;
    // 204 No Content (ví dụ resend-verification) hoặc body rỗng: thành công, không có dữ liệu
    if (body == null || (body is String && body.trim().isEmpty)) return ApiResponse<T>();
    if (body is! Map<String, dynamic>) {
      throw ApiException(
        message: 'Máy chủ trả về dữ liệu không hợp lệ. Vui lòng thử lại sau.',
        code: 'INVALID_RESPONSE',
        statusCode: response.statusCode,
      );
    }
    try {
      final parsed = ApiResponse.fromJson(body, fromJsonT);
      return ApiResponse<T>(data: parsed.data, meta: parsed.meta, errors: parsed.errors, statusCode: response.statusCode);
    } on Object {
      throw ApiException(
        message: 'Không đọc được dữ liệu từ máy chủ. Vui lòng thử lại sau.',
        code: 'INVALID_RESPONSE',
        statusCode: response.statusCode,
      );
    }
  }

  /// Tải tệp nhị phân (CSV, ZIP). Lỗi BE vẫn là JSON nên được giải mã lại trước khi đổi thành [ApiException] như các lệnh khác.
  Future<List<int>> getBytes(String path, {Map<String, dynamic>? queryParameters}) async {
    try {
      final response = await dio.get<List<int>>(path, queryParameters: queryParameters, options: Options(responseType: ResponseType.bytes));
      return response.data ?? const [];
    } on DioException catch (e) {
      final body = e.response?.data;
      if (body is List<int>) {
        try {
          e.response!.data = jsonDecode(utf8.decode(body));
        } catch (_) {}
      }
      throw _handleError(e);
    }
  }

  ApiException _handleError(DioException err) {
    if (err.type == DioExceptionType.connectionTimeout ||
        err.type == DioExceptionType.receiveTimeout ||
        err.type == DioExceptionType.connectionError) {
      // Hết hạn chờ phản hồi (AI, OCR chậm) là máy chủ chậm, không phải mất mạng: không bật trạng thái ngoại tuyến
      if (err.type != DioExceptionType.receiveTimeout) offline.value = true;
      return NetworkException();
    }

    final response = err.response;
    final status = response?.statusCode;
    final data = response?.data;

    // Server tắt nhưng đường hầm/cổng vẫn trả lời (trang endpoint-offline của ngrok, 502..504 không phải JSON của BE):
    // coi như ngoại tuyến để dùng bản lưu và xếp giao dịch vào hàng chờ. Cùng quy tắc với phần native (mapAnalyzeStatus).
    final gateway = status != null && status >= 502 && status <= 504 && data is! Map;
    final tunnelDown = status == 404 && response?.headers.value('ngrok-error-code') != null;
    if (gateway || tunnelDown) {
      offline.value = true;
      return NetworkException(message: 'Máy chủ đang gặp sự cố. Vui lòng thử lại sau.');
    }

    String? code;
    String? message;
    if (data is Map<String, dynamic>) {
      // Lỗi validation tự động của ASP.NET (ProblemDetails): errors là map {trường: [thông điệp]}
      final fieldErrors = data['errors'];
      if (fieldErrors is Map) {
        final first = fieldErrors.values.expand((v) => v is List ? v : [v]).firstOrNull;
        code = 'VALIDATION';
        message = first == null ? 'Dữ liệu không hợp lệ.' : 'Dữ liệu không hợp lệ: $first';
      } else {
        // Backend trả lỗi dạng {"error": {code, message}}; chấp nhận thêm dạng mảng {"errors": [...]}
        final errors = data['errors'];
        final firstError = errors is List && errors.isNotEmpty && errors.first is Map<String, dynamic>
            ? errors.first as Map<String, dynamic>
            : (data['error'] is Map<String, dynamic> ? data['error'] as Map<String, dynamic> : null);
        if (firstError != null) {
          code = firstError['code'] as String?;
          message = firstError['message'] as String? ?? 'Yêu cầu không hợp lệ.';
          // Lỗi validation: kèm thông điệp chi tiết của trường đầu tiên (details: [{field, message}])
          final details = firstError['details'];
          if (details is List && details.isNotEmpty && details.first is Map && (details.first as Map)['message'] is String) {
            message = '$message ${(details.first as Map)['message']}';
          }
        }
      }
    }

    if (status == 401) {
      // Đăng nhập sai thông tin không phải là "phiên hết hạn"
      if (err.requestOptions.path.contains('/auth/login')) {
        return ApiException(
          message: message ?? 'Email hoặc mật khẩu không chính xác.',
          code: code ?? 'INVALID_CREDENTIALS',
          statusCode: 401,
        );
      }
      // 401 nghiệp vụ (sai mật khẩu, sai mã xóa tài khoản, tài khoản bị khóa...) mang mã AUTH_*: giữ lời của server, không nói "hết phiên".
      if (code != null && code != 'UNAUTHORIZED') {
        return ApiException(
          message: code == 'AUTH_ACCOUNT_LOCKED' ? 'Tài khoản của bạn đã bị khóa. Vui lòng liên hệ hỗ trợ.' : (message ?? 'Yêu cầu không thành công.'),
          code: code,
          statusCode: 401,
        );
      }
      return UnauthorizedException();
    }

    if (status == 429) {
      final retryAfter = int.tryParse(response?.headers.value('retry-after') ?? '');
      final base = message ?? 'Bạn thao tác quá nhanh. Vui lòng thử lại sau.';
      final hint = RateLimitedException.hint(retryAfter);
      // RATE_LIMITED đã có câu "thử lại sau" chung: thay bằng số giây thật nếu có.
      final text = code == 'RATE_LIMITED' && hint.isNotEmpty ? 'Bạn thao tác quá nhanh. $hint' : (hint.isEmpty ? base : '$base $hint');
      return RateLimitedException(message: text, code: code, retryAfterSeconds: retryAfter);
    }

    if (status == 503 && code == 'CACHE_UNAVAILABLE') {
      return ApiException(message: 'Hệ thống đang bận. Vui lòng thử lại sau ít phút.', code: code, statusCode: 503);
    }

    if (status == 403) {
      return ForbiddenException(message: message ?? 'Bạn không có quyền thực hiện hành động này.', code: code);
    }

    if (status == 404) {
      return NotFoundException(message: message ?? 'Không tìm thấy dữ liệu yêu cầu.', code: code);
    }

    if (status == 409 && code == 'TRANSACTION_REQUEST_IN_PROGRESS') {
      return ConflictException(message: 'Yêu cầu này đang được xử lý. Thử lại sau giây lát.', code: code);
    }

    if (status == 409) {
      return ConflictException(message: message ?? 'Dữ liệu đã bị thay đổi hoặc xung đột. Vui lòng thử lại.', code: code);
    }

    if (status == 422) {
      return BusinessRuleException(code: code, message: message ?? 'Yêu cầu không hợp lệ.');
    }

    if (status == 400 && message != null) {
      return BusinessRuleException(code: code, message: message, statusCode: 400);
    }

    return ApiException(
      message: message ??
          (status != null && status >= 500
              ? 'Máy chủ đang gặp sự cố. Vui lòng thử lại sau.'
              : 'Yêu cầu không thành công. Vui lòng thử lại.'),
      code: code,
      statusCode: status,
    );
  }
}
