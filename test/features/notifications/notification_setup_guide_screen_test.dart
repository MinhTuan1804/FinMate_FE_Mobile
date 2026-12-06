import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:finmate/features/notifications/presentation/screens/notification_setup_guide_screen.dart';
import 'package:finmate/features/onboarding/presentation/screens/notification_permission_screen.dart';

const _channel = MethodChannel('com.finmate.app/notifications');

/// `enabled` = quyền đọc thông báo mà phía Android báo; `calls` ghi lại lệnh đã gọi.
Future<void> _pump(WidgetTester tester, Widget home, {required bool enabled, List<String>? calls}) async {
  tester.view.physicalSize = const Size(800, 3000);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(_channel, (call) async {
    calls?.add(call.method);
    return call.method == 'isNotificationAccessEnabled' ? enabled : null;
  });
  addTearDown(() => TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(_channel, null));
  final router = GoRouter(routes: [
    GoRoute(path: '/', builder: (_, __) => home),
    GoRoute(path: '/notification-guide', builder: (_, __) => const NotificationSetupGuideScreen()),
    GoRoute(path: '/battery-guide', builder: (_, __) => const Scaffold(body: Text('Trang pin'))),
  ]);
  await tester.pumpWidget(MaterialApp.router(routerConfig: router));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('có đủ 4 bước và phần kiểm tra', (tester) async {
    await _pump(tester, const NotificationSetupGuideScreen(), enabled: false);

    for (final title in [
      'Bước 1: Cho phép FinMate đọc thông báo',
      'Bước 2: Công tắc bị mờ hoặc báo "Cài đặt bị hạn chế"',
      'Bước 3: Bật thông báo ở app ngân hàng hoặc ví',
      'Bước 4: Giữ FinMate chạy nền',
      'Kiểm tra đã hoạt động chưa',
    ]) {
      expect(find.text(title), findsOneWidget, reason: title);
    }
    expect(find.textContaining('Cho phép cài đặt bị hạn chế'), findsOneWidget);
    // phần quan trọng được nhấn mạnh: hai ô cảnh báo (bước 2, bước 3) và chữ in đậm không để lộ dấu **
    expect(find.byKey(const ValueKey('guide-callout')), findsNWidgets(2));
    expect(find.textContaining('**'), findsNothing);
  });

  testWidgets('hiện đúng trạng thái quyền: chưa bật rồi đã bật', (tester) async {
    await _pump(tester, const NotificationSetupGuideScreen(), enabled: false);
    expect(find.textContaining('chưa bật'), findsOneWidget);

    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(_channel, (call) async => call.method == 'isNotificationAccessEnabled' ? true : null);
    await tester.tap(find.byKey(const ValueKey('guide-recheck')));
    await tester.pumpAndSettle();
    expect(find.textContaining('đã bật'), findsOneWidget);
  });

  testWidgets('nút mở cài đặt gọi sang Android; nút pin mở trang pin', (tester) async {
    final calls = <String>[];
    await _pump(tester, const NotificationSetupGuideScreen(), enabled: false, calls: calls);

    await tester.ensureVisible(find.byKey(const ValueKey('guide-open-access-settings')));
    await tester.tap(find.byKey(const ValueKey('guide-open-access-settings')));
    await tester.pumpAndSettle();
    expect(calls, contains('openNotificationAccessSettings'));

    await tester.ensureVisible(find.byKey(const ValueKey('guide-open-battery-guide')));
    await tester.tap(find.byKey(const ValueKey('guide-open-battery-guide')));
    await tester.pumpAndSettle();
    expect(find.text('Trang pin'), findsOneWidget);
  });

  testWidgets('màn xin quyền có lối vào hướng dẫn', (tester) async {
    await _pump(tester, const NotificationPermissionScreen(), enabled: false);

    await tester.ensureVisible(find.byKey(const ValueKey('notif-permission-guide')));
    await tester.tap(find.byKey(const ValueKey('notif-permission-guide')));
    await tester.pumpAndSettle();
    expect(find.text('Bật đọc thông báo ngân hàng'), findsOneWidget);
  });
}
