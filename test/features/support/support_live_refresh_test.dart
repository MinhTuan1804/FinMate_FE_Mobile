import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:finmate/features/auth/presentation/controllers/auth_controller.dart';
import 'package:finmate/features/devices/data/push_messaging.dart';
import 'package:finmate/features/support/presentation/controllers/support_controller.dart';
import 'package:finmate/features/support/presentation/screens/support_ticket_detail_screen.dart';
import '../../fixtures/fixture.dart';

const _ticketId = 'aaaaaaaa-0000-0000-0000-000000000001';

/// Phản hồi của BE đổi theo thời gian: lần đầu 1 tin nhắn, sau khi [replied] = true thì có thêm trả lời của staff.
class _Backend {
  bool replied = false;
  bool failing = false;

  RouteAdapter adapter() => RouteAdapter((o) {
        if (failing) return respondJson({'success': false, 'data': null, 'error': {'code': 'X', 'message': 'x'}}, status: 500);
        if (o.path.contains('/access-requests')) return respondFixture('support_access_requests_empty');
        if (o.path.endsWith('/support/tickets')) return respondFixture('support_tickets_list');
        return respondFixture(replied ? 'support_ticket_detail_with_reply' : 'support_ticket_detail');
      });
}

ProviderContainer _container(_Backend backend) {
  final container = ProviderContainer(overrides: [apiClientProvider.overrideWithValue(testApiClient(backend.adapter()))]);
  addTearDown(container.dispose);
  return container;
}

void main() {
  group('làm mới chi tiết ca khi có thay đổi từ phía vận hành', () {
    test('refresh() giữ dữ liệu cũ trong lúc tải rồi cập nhật tin nhắn mới', () async {
      final backend = _Backend();
      final container = _container(backend);
      final sub = container.listen(ticketDetailControllerProvider(_ticketId), (_, __) {});
      final states = <bool>[]; // true = đang ở trạng thái loading
      container.listen(ticketDetailControllerProvider(_ticketId), (_, next) => states.add(next.isLoading));
      final controller = container.read(ticketDetailControllerProvider(_ticketId).notifier);
      await controller.load();
      expect(sub.read().value!.messages, hasLength(1));
      states.clear();

      backend.replied = true;
      await controller.refresh();

      expect(sub.read().value!.messages, hasLength(2));
      expect(states, isNot(contains(true)), reason: 'làm mới ngầm không được nháy vòng xoay thay nội dung');
    });

    test('refresh() lỗi mạng thì giữ nguyên dữ liệu đang hiện', () async {
      final backend = _Backend();
      final container = _container(backend);
      final sub = container.listen(ticketDetailControllerProvider(_ticketId), (_, __) {});
      await container.read(ticketDetailControllerProvider(_ticketId).notifier).load();

      backend.failing = true;
      await container.read(ticketDetailControllerProvider(_ticketId).notifier).refresh();

      expect(sub.read().hasValue, isTrue);
      expect(sub.read().value!.messages, hasLength(1));
    });

    test('yêu cầu xem dữ liệu mới hiện ra sau refresh() mà không cần mở lại ca', () async {
      final backend = _Backend();
      final adapter = RouteAdapter((o) {
        if (o.path.contains('/access-requests')) {
          return respondFixture(backend.replied ? 'support_access_requests' : 'support_access_requests_empty');
        }
        return respondFixture('support_ticket_detail');
      });
      final container = ProviderContainer(overrides: [apiClientProvider.overrideWithValue(testApiClient(adapter))]);
      addTearDown(container.dispose);
      final sub = container.listen(accessRequestsControllerProvider(_ticketId), (_, __) {});
      await container.read(accessRequestsControllerProvider(_ticketId).notifier).load();
      expect(sub.read().value, isEmpty);

      backend.replied = true;
      await container.read(accessRequestsControllerProvider(_ticketId).notifier).refresh();

      expect(sub.read().value, isNotEmpty);
    });
  });

  group('push hỗ trợ làm mới các màn đang mở', () {
    test('isSupportPush nhận đúng hai loại push hỗ trợ', () {
      expect(isSupportPush({'action': 'support_ticket', 'ticketId': 't'}), isTrue);
      expect(isSupportPush({'action': 'support_access_request', 'ticketId': 't'}), isTrue);
      expect(isSupportPush({'type': 'support_ticket'}), isTrue);
      expect(isSupportPush({'action': 'budget_alert'}), isFalse);
      expect(isSupportPush({}), isFalse);
    });

    test('push hỗ trợ tải lại ca đang mở; push loại khác thì không', () async {
      final backend = _Backend();
      final container = _container(backend);
      final trigger = Provider.family<void, Map<String, dynamic>>((ref, data) => refreshSupportFromPush(ref, data));
      final sub = container.listen(ticketDetailControllerProvider(_ticketId), (_, __) {});
      await container.read(ticketDetailControllerProvider(_ticketId).notifier).load();
      expect(sub.read().value!.messages, hasLength(1));

      backend.replied = true;
      container.read(trigger({'action': 'budget_alert'}));
      await Future<void>.delayed(const Duration(milliseconds: 50));
      expect(sub.read().value!.messages, hasLength(1), reason: 'push không phải hỗ trợ thì không gọi lại BE');

      container.read(trigger({'action': 'support_ticket', 'ticketId': _ticketId}));
      await Future<void>.delayed(const Duration(milliseconds: 50));
      expect(sub.read().value!.messages, hasLength(2));
    });

    test('push hỗ trợ cho ca chưa mở thì không tạo yêu cầu thừa', () async {
      final backend = _Backend();
      final adapter = backend.adapter();
      final container = ProviderContainer(overrides: [apiClientProvider.overrideWithValue(testApiClient(adapter))]);
      addTearDown(container.dispose);
      final trigger = Provider.family<void, Map<String, dynamic>>((ref, data) => refreshSupportFromPush(ref, data));

      container.read(trigger({'action': 'support_ticket', 'ticketId': _ticketId}));
      await Future<void>.delayed(const Duration(milliseconds: 50));

      expect(adapter.requests, isEmpty);
    });
  });

  testWidgets('mở lại app (resumed) tải lại ca đang xem', (tester) async {
    final backend = _Backend();
    tester.view.physicalSize = const Size(800, 2600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(ProviderScope(
      overrides: [apiClientProvider.overrideWithValue(testApiClient(backend.adapter()))],
      child: const MaterialApp(home: SupportTicketDetailScreen(ticketId: _ticketId)),
    ));
    await tester.pumpAndSettle();
    final before = fixtureData('support_ticket_detail')['messages'] as List;
    final after = fixtureData('support_ticket_detail_with_reply')['messages'] as List;
    final newBody = (after.last as Map)['body'] as String;
    expect(find.text(newBody), findsNothing);
    expect(after.length, before.length + 1);

    backend.replied = true;
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pumpAndSettle();

    expect(find.text(newBody), findsOneWidget);
  });
}
