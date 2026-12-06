import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:finmate/core/native/notification_bridge.dart';
import 'package:finmate/features/accounts/data/accounts_repository.dart';
import 'package:finmate/features/accounts/domain/financial_account.dart';
import 'package:finmate/features/accounts/presentation/controllers/accounts_controller.dart';
import 'package:finmate/features/auth/presentation/controllers/auth_controller.dart';
import 'package:finmate/features/notifications/data/notification_filter_repository.dart';
import 'package:finmate/features/notifications/presentation/notification_capture_scope.dart';
import 'package:finmate/features/planning/data/planning_repository.dart';
import 'package:finmate/features/planning/presentation/controllers/planning_controller.dart';
import '../../fixtures/fixture.dart';

class _FakeBridge extends NotificationBridge {
  final List<List<String>> pushed = [];
  int flushes = 0;
  bool sessionExpired = false;
  int clears = 0;
  final List<(List<String>, List<String>)> filters = [];
  bool? expiredFlagWhenCleared; // giá trị sessionExpiredProvider tại lúc clearSession được gọi
  bool Function()? readExpiredFlag;

  @override
  Future<void> clearSession() async {
    clears++;
    expiredFlagWhenCleared = readExpiredFlag?.call();
  }

  @override
  Future<void> setMonitoredPackages(List<String> packages) async => pushed.add(packages);

  @override
  Future<void> setNotificationFilter({required List<String> nonFinancialMarkers, required List<String> financialMarkers}) async =>
      filters.add((nonFinancialMarkers, financialMarkers));

  @override
  Future<void> flushQueue() async => flushes++;

  @override
  Future<bool> consumeSessionExpired() async {
    final v = sessionExpired;
    sessionExpired = false;
    return v;
  }

  @override
  Future<bool> isNotificationAccessEnabled() async => true;
}

class _FakeFilterRepo extends NotificationFilterRepository {
  _FakeFilterRepo(this.result) : super(apiClient: testApiClient(RouteAdapter((o) => respondFixture('accounts'))));

  final Object? result; // NotificationFilterMarkers | null | Exception
  int fetches = 0;

  @override
  Future<NotificationFilterMarkers?> fetch() async {
    fetches++;
    final r = result;
    if (r is Exception) throw r;
    return r as NotificationFilterMarkers?;
  }
}

// Không đụng mạng: danh sách tài khoản do test đặt trực tiếp.
class _StubAccounts extends AccountsController {
  _StubAccounts() : super(repository: AccountsRepository(apiClient: testApiClient(RouteAdapter((o) => respondFixture('accounts')))), enabled: false);

  void emit(List<FinancialAccount> list) => state = AsyncValue.data(list);
  void emitState(AsyncValue<List<FinancialAccount>> v) => state = v;

  // Issue D (2026-11-13): scope giờ cũng gọi load()/loadPlanningData() sau mỗi lần flushQueue
  // thành công — test này chỉ quan tâm việc đẩy gói xuống native theo accounts.emit(...), không
  // cần tải thật lại qua mạng (và không có responder nào chờ sẵn cho nó).
  @override
  Future<void> load() async {}
}

class _StubPlanning extends PlanningController {
  _StubPlanning() : super(repository: PlanningRepository(apiClient: testApiClient(RouteAdapter((o) => respondFixture('accounts')))), enabled: false);

  @override
  Future<void> loadPlanningData({bool silent = false}) async {}
}

FinancialAccount _acc(String id, {String? pkg, bool monitored = true}) => FinancialAccount(
      id: id,
      type: AccountType.bank,
      name: id,
      packageName: pkg,
      isMonitored: monitored,
      balanceCents: BigInt.zero,
    );

void main() {
  test('monitoredPackagesOf_filters_unmonitored_blank_and_duplicates', () {
    final result = monitoredPackagesOf([
      _acc('a', pkg: 'com.VCB'),
      _acc('b', pkg: 'com.mbmobile', monitored: false),
      _acc('c', pkg: ''),
      _acc('d', pkg: '  '),
      _acc('e'),
      _acc('f', pkg: 'com.VCB'),
      _acc('g', pkg: 'vn.vnpay.vnpayewallet'),
    ]);

    expect(result, ['com.VCB', 'vn.vnpay.vnpayewallet']);
  });

  group('NotificationCaptureScope', () {
    final loaded = [_acc('a', pkg: 'com.VCB'), _acc('b', pkg: 'com.x', monitored: false), _acc('c')];

    // Mặc định: đã đăng nhập, danh sách đang tải (giống lúc khởi động thật). Controller `enabled: false` mặc định là data([]),
    // đúng cái trạng thái từng bị đẩy nhầm xuống native khi chưa đăng nhập.
    Future<(_FakeBridge, ProviderContainer, _StubAccounts)> mount(
      WidgetTester tester, {
      bool expired = false,
      String? userId = 'u1',
      AsyncValue<List<FinancialAccount>> initial = const AsyncValue.loading(),
      Object? filter = const NotificationFilterMarkers(nonFinancial: ['otp'], financial: ['gd:']),
    }) async {
      final bridge = _FakeBridge()..sessionExpired = expired;
      final filterRepo = _FakeFilterRepo(filter);
      final accounts = _StubAccounts()..emitState(initial);
      // Container dựng trước để fake đọc được sessionExpiredProvider ngay khi scope gọi clearSession.
      final container = ProviderContainer(overrides: [
        notificationBridgeProvider.overrideWithValue(bridge),
        notificationFilterRepositoryProvider.overrideWithValue(filterRepo),
        currentUserIdProvider.overrideWith((ref) => userId),
        accountsControllerProvider.overrideWith((ref) => accounts),
        planningControllerProvider.overrideWith((ref) => _StubPlanning()),
      ]);
      addTearDown(container.dispose);
      bridge.readExpiredFlag = () => container.read(sessionExpiredProvider);
      await tester.pumpWidget(UncontrolledProviderScope(
        container: container,
        child: const MaterialApp(home: NotificationCaptureScope(child: SizedBox())),
      ));
      await tester.pump();
      return (bridge, container, accounts);
    }

    testWidgets('pushes_filter_markers_from_server_to_native_on_start', (tester) async {
      final (bridge, _, _) = await mount(tester);
      await tester.pump();

      expect(bridge.filters.length, 1);
      expect(bridge.filters.single.$1, ['otp']);
      expect(bridge.filters.single.$2, ['gd:']);
    });

    testWidgets('keeps_old_filter_when_server_unreachable_or_signed_out', (tester) async {
      final (failed, _, _) = await mount(tester, filter: Exception('offline'));
      await tester.pump();
      final (unknown, _, _) = await mount(tester, filter: null);
      await tester.pump();
      final (signedOut, _, _) = await mount(tester, userId: null);
      await tester.pump();

      expect(failed.filters, isEmpty);
      expect(unknown.filters, isEmpty);
      expect(signedOut.filters, isEmpty);
    });

    testWidgets('pushes_packages_when_accounts_load', (tester) async {
      final (bridge, _, accounts) = await mount(tester);
      expect(bridge.pushed, isEmpty, reason: 'đang tải thì chưa đẩy');

      accounts.emit(loaded);
      await tester.pump();

      expect(bridge.pushed, [
        ['com.VCB', 'com.android.shell'] // test chạy ở chế độ debug nên có thêm gói adb
      ]);
    });

    testWidgets('does_not_push_while_loading_or_on_error', (tester) async {
      final (bridge, _, accounts) = await mount(tester);

      accounts.emitState(AsyncValue.error(Exception('offline'), StackTrace.empty));
      await tester.pump();
      accounts.emitState(const AsyncValue.loading());
      await tester.pump();

      expect(bridge.pushed, isEmpty);
    });

    testWidgets('does_not_push_when_signed_out', (tester) async {
      // Đăng xuất / khởi động khi chưa biết người dùng: controller phát data([]) nhưng đó không phải danh sách thật.
      final (bridge, _, accounts) = await mount(tester, userId: null, initial: const AsyncValue.data([]));

      accounts.emit(loaded);
      await tester.pump();

      expect(bridge.pushed, isEmpty);
    });

    testWidgets('pushes_empty_list_when_signed_in_user_has_loaded_empty_accounts', (tester) async {
      final (bridge, _, accounts) = await mount(tester);

      accounts.emit([_acc('a', pkg: 'com.x', monitored: false)]);
      await tester.pump();

      expect(bridge.pushed, [
        ['com.android.shell']
      ]);
    });

    testWidgets('flushes_queue_on_start_and_on_resume', (tester) async {
      final (bridge, _, _) = await mount(tester);
      expect(bridge.flushes, 1);

      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pump();

      expect(bridge.flushes, 2);
    });

    testWidgets('session_expired_flag_sets_sessionExpiredProvider', (tester) async {
      final (bridge, container, _) = await mount(tester, expired: true);

      expect(container.read(sessionExpiredProvider), isTrue);
      // Xóa phiên native (gói theo dõi, baseUrl cũ) TRƯỚC khi đặt cờ hết phiên.
      expect(bridge.clears, 1);
      expect(bridge.expiredFlagWhenCleared, isFalse);
    });
  });
}
