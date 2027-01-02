import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:finmate/features/auth/presentation/controllers/auth_controller.dart';
import 'package:finmate/features/profile/presentation/screens/subscription_screen.dart';
import 'package:finmate/features/subscriptions/domain/subscriptions.dart';
import 'package:finmate/features/subscriptions/presentation/controllers/subscriptions_controller.dart';
import 'package:finmate/features/subscriptions/presentation/screens/sepay_checkout_screen.dart';
import '../../fixtures/fixture.dart';

const _form = CheckoutFormEntity(actionUrl: 'https://pay-sandbox.sepay.vn/v1/checkout/init', fields: {
  'merchant': 'M',
  'order_description': 'a "b" <c>',
  'success_url': 'https://api.finmate.info.vn/subscribe/result?invoice=FM1&status=success',
});

void main() {
  test('form giữ thứ tự trường và thoát ký tự HTML', () {
    final html = sepayFormHtml(_form);
    expect(html.indexOf('name="merchant"'), lessThan(html.indexOf('name="order_description"')));
    expect(html, contains('value="a &quot;b&quot; &lt;c&gt;"'));
  });

  test('chỉ địa chỉ quay về của SePay mới tính là kết thúc', () {
    expect(sepayReturnStatus('https://api.finmate.info.vn/subscribe/result?invoice=FM1&status=cancel', _form), 'cancel');
    expect(sepayReturnStatus('https://evil.example/subscribe/result?status=success', _form), isNull);
    expect(sepayReturnStatus('https://pay-sandbox.sepay.vn/v1/checkout', _form), isNull);
  });

  testWidgets('bấm mua: đổi mã, tạo đơn bằng phiên thanh toán rồi mở trang SePay', (tester) async {
    tester.view.physicalSize = const Size(390, 3000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final adapter = RouteAdapter((o) {
      if (o.path.contains('/plans')) return respondFixture('subscriptions_plans');
      if (o.path.contains('/orders')) return respondFixture('subscriptions_orders');
      if (o.path.contains('/web-session')) return respondFixture('subscriptions_web_session');
      if (o.path.contains('/billing/web/session')) {
        return respondJson({'success': true, 'data': {'sessionToken': 'tok', 'expiresAt': '2030-01-01T00:00:00Z'}});
      }
      if (o.path.contains('/billing/web/checkout')) {
        return respondJson({'success': true, 'data': {'actionUrl': _form.actionUrl, 'fields': _form.fields}});
      }
      return respondFixture('subscriptions_me');
    });
    CheckoutFormEntity? opened;
    await tester.pumpWidget(ProviderScope(
      overrides: [
        apiClientProvider.overrideWithValue(testApiClient(adapter)),
        sepayCheckoutOpenerProvider.overrideWithValue((context, form) async {
          opened = form;
          return 'cancel';
        }),
      ],
      child: const MaterialApp(home: SubscriptionScreen()),
    ));
    await tester.pumpAndSettle();

    await tester.tap(find.byWidgetPredicate((w) => w.key is ValueKey<String> && (w.key! as ValueKey<String>).value.startsWith('buy-')).first);
    await tester.pumpAndSettle();

    expect(opened?.actionUrl, _form.actionUrl);
    expect(adapter.to('/billing/web/session').single.data, {'code': 'abc123'});
    final order = adapter.to('/billing/web/checkout').single;
    expect(order.headers['X-Billing-Session'], 'tok');
    expect((order.data as Map)['cycle'], 'Yearly');
    expect(find.text('Bạn đã hủy thanh toán.'), findsOneWidget);
  });
}
