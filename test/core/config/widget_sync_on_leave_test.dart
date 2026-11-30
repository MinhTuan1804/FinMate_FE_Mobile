import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:finmate/core/config/app_config.dart';
import 'package:finmate/core/config/app_config_controller.dart';
import 'package:finmate/core/config/app_config_gate.dart';

class _FakeController extends AppConfigController {
  @override
  AppConfig build() => const AppConfig();

  @override
  Future<void> refresh() async {}
}

void main() {
  // Widget chỉ nhìn thấy khi đã rời app: rời app là lúc đồng bộ, bất kể vừa sửa màn nào
  // (khoản định kỳ, 4 câu chi an toàn, sổ vay, thu nhập... trước đây không báo widget).
  testWidgets('rời app thì đồng bộ lại widget; còn đang dùng app thì không', (tester) async {
    final calls = <String>[];
    const channel = MethodChannel('com.finmate.app/widget_refresh');
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(channel, (call) async {
      calls.add(call.method);
      return null;
    });
    addTearDown(() => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(channel, null));

    await tester.pumpWidget(ProviderScope(
      overrides: [appConfigProvider.overrideWith(_FakeController.new)],
      child: const MaterialApp(home: AppConfigGate(child: SizedBox())),
    ));
    expect(calls, isEmpty);

    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    expect(calls, isEmpty, reason: 'kéo thanh thông báo xuống chưa phải rời app');
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
    await tester.pump();

    expect(calls, ['syncAllWidgets']);
  });
}
