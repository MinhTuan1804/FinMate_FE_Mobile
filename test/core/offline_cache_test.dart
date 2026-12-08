import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:finmate/core/config/app_config_repository.dart';
import 'package:finmate/core/database/app_database.dart';
import 'package:finmate/features/auth/data/auth_repository.dart';
import 'package:finmate/core/network/api_client.dart';
import 'package:finmate/core/network/api_exceptions.dart';
import 'package:finmate/core/network/offline_route_guard.dart';
import 'package:finmate/core/network/token_storage.dart';

class _MemoryStore implements AppConfigStore {
  String? value;
  @override
  Future<String?> read() async => value;
  @override
  Future<void> write(String raw) async => value = raw;
}

/// Đăng nhập trả token, còn /users/me luôn lỗi mạng
class _LoginThenOffline implements HttpClientAdapter {
  @override
  Future<ResponseBody> fetch(RequestOptions o, Stream<Uint8List>? _, Future<void>? __) async {
    if (o.path.endsWith('/auth/login')) {
      return ResponseBody.fromString(
        jsonEncode({'success': true, 'data': {'accessToken': 'a', 'refreshToken': 'r'}}),
        200,
        headers: {Headers.contentTypeHeader: [Headers.jsonContentType]},
      );
    }
    throw DioException(requestOptions: o, type: DioExceptionType.connectionError);
  }

  @override
  void close({bool force = false}) {}
}

class _Adapter implements HttpClientAdapter {
  bool online = true;
  bool slow = false;
  /// Mã lỗi của đường hầm/cổng khi server tắt (trang HTML)
  int? gatewayStatus;

  @override
  Future<ResponseBody> fetch(RequestOptions o, Stream<Uint8List>? _, Future<void>? __) async {
    if (!online) throw DioException(requestOptions: o, type: DioExceptionType.connectionError);
    if (slow) throw DioException(requestOptions: o, type: DioExceptionType.receiveTimeout);
    if (gatewayStatus case final status?) {
      return ResponseBody.fromString('<html>offline</html>', status, headers: {
        Headers.contentTypeHeader: ['text/html'],
        if (status == 404) 'ngrok-error-code': ['ERR_NGROK_3200'],
      });
    }
    return ResponseBody.fromString(
      jsonEncode({'success': true, 'data': {'path': o.uri.toString()}}),
      200,
      headers: {Headers.contentTypeHeader: [Headers.jsonContentType]},
    );
  }

  @override
  void close({bool force = false}) {}
}

void main() {
  late _Adapter adapter;
  late ApiClient api;
  late AppDatabase db;

  setUp(() {
    adapter = _Adapter();
    final dio = Dio(BaseOptions(baseUrl: 'http://x'))..httpClientAdapter = adapter;
    api = ApiClient(tokenStorage: InMemoryTokenStorage(), customDio: dio);
    db = AppDatabase.forTesting(NativeDatabase.memory());
    api.responseCache = db;
  });
  tearDown(() => db.close());

  Future<Object?> get(String path, {bool cache = true}) async =>
      (await api.get(path, queryParameters: {'a': 1}, cacheOffline: cache, fromJsonT: (j) => j)).data;

  test('mất mạng trả bản lưu lần trước; chưa từng lưu hoặc tắt lưu thì vẫn báo lỗi mạng', () async {
    final online = await get('/api/v1/accounts');
    adapter.online = false;
    expect(await get('/api/v1/accounts'), online);
    await expectLater(get('/api/v1/categories'), throwsA(isA<NetworkException>()));
    await expectLater(get('/api/v1/accounts', cache: false), throwsA(isA<NetworkException>()));
  });

  test('đăng xuất (clearAll) xóa bản lưu', () async {
    await get('/api/v1/accounts');
    await db.clearAll();
    adapter.online = false;
    await expectLater(get('/api/v1/accounts'), throwsA(isA<NetworkException>()));
  });

  test('có mạng lại gọi onBackOnline đúng một lần, bản lưu không tính là có mạng', () async {
    var calls = 0;
    api.onBackOnline = () => calls++;
    await get('/api/v1/accounts');
    adapter.online = false;
    await get('/api/v1/accounts');
    expect(calls, 0);
    adapter.online = true;
    await get('/api/v1/accounts');
    await get('/api/v1/accounts');
    expect(calls, 1);
  });

  test('màn cần mạng: khớp đúng màn, màn con xem được thì không chặn', () {
    for (final p in ['/onboarding', '/finance-methods', '/forecast', '/groups/create', '/group-detail', '/qr-transfers/scan']) {
      expect(needsNetwork(p), isTrue, reason: p);
    }
    for (final p in ['/onboarding/notification-permission', '/finance-methods/my-methods', '/finance-methods/jar-detail', '/qr-transfers/history', '/home', '/transactions']) {
      expect(needsNetwork(p), isFalse, reason: p);
    }
  });

  test('máy chủ trả lời chậm (receiveTimeout) không bị coi là mất mạng', () async {
    adapter.slow = true;
    await expectLater(get('/api/v1/ai'), throwsA(isA<NetworkException>()));
    expect(api.offline.value, isFalse);
  });

  test('bản lưu hỏng: vẫn báo lỗi mạng, không ném lỗi đọc JSON', () async {
    await db.saveResponse('/api/v1/accounts?a=1', '{hỏng');
    adapter.online = false;
    await expectLater(get('/api/v1/accounts'), throwsA(isA<NetworkException>()));
  });

  test('đăng nhập người mới mà lấy hồ sơ lỗi mạng: báo lỗi, không trả hồ sơ người trước', () async {
    final store = _MemoryStore()..value = jsonEncode({'id': 'user-A', 'email': 'a@x.vn', 'displayName': 'A'});
    final dio = Dio(BaseOptions(baseUrl: 'http://x'))..httpClientAdapter = _LoginThenOffline();
    final repo = AuthRepository(
      apiClient: ApiClient(tokenStorage: InMemoryTokenStorage(), customDio: dio),
      tokenStorage: InMemoryTokenStorage(),
      profileStore: store,
    );
    await expectLater(repo.login(email: 'b@x.vn', password: 'p'), throwsA(isA<NetworkException>()));
    expect(store.value, isEmpty);
  });

  test('refreshCached tải lại bản đã lưu dưới tiền tố, kể cả tham số truy vấn', () async {
    await get('/api/v1/reports/period-summary');
    await get('/api/v1/accounts');
    await db.saveResponse('/api/v1/reports/period-summary?a=1', jsonEncode({'success': true, 'data': 'cũ'}));
    await api.refreshCached('/api/v1/reports/');
    adapter.online = false;
    expect(await get('/api/v1/reports/period-summary'), isNot('cũ'));
  });

  test('số chỉ đúng trong ngày (todayOnly): sang ngày khác không dùng bản lưu hôm trước', () async {
    Future<Object?> today() async => (await api.get('/api/v1/me/spendable', todayOnly: true, fromJsonT: (j) => j)).data;
    api.now = () => DateTime(2026, 12, 8, 23);
    final saved = await today();
    adapter.online = false;
    expect(await today(), saved);
    api.now = () => DateTime(2026, 12, 9, 1);
    await expectLater(today(), throwsA(isA<NetworkException>()));
  });

  test('server tắt (ngrok 404, 502..504): dùng bản lưu và đánh dấu ngoại tuyến; 404 thường thì không', () async {
    final saved = await get('/api/v1/accounts');
    for (final status in [404, 502, 503, 504]) {
      api.offline.value = false;
      adapter.gatewayStatus = status;
      expect(await get('/api/v1/accounts'), saved, reason: '$status');
      expect(api.offline.value, isTrue, reason: '$status');
      await expectLater(api.post('/api/v1/transactions', fromJsonT: (j) => j), throwsA(isA<NetworkException>()));
    }
  });
}

