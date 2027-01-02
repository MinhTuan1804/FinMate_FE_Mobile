import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:finmate/features/subscriptions/data/subscriptions_repository.dart';
import 'package:finmate/features/subscriptions/domain/subscriptions.dart';
import 'package:finmate/features/subscriptions/presentation/screens/sepay_checkout_screen.dart';

final subscriptionPlansProvider = FutureProvider.autoDispose<List<SubscriptionPlanEntity>>(
  (ref) => ref.watch(subscriptionsRepositoryProvider).listPlans(),
);

final mySubscriptionProvider = FutureProvider.autoDispose<MySubscriptionEntity>(
  (ref) => ref.watch(subscriptionsRepositoryProvider).getMine(),
);

final subscriptionOrdersProvider = FutureProvider.autoDispose<List<SubscriptionOrderEntity>>(
  (ref) => ref.watch(subscriptionsRepositoryProvider).listOrders(),
);

/// Tạo liên kết web checkout theo yêu cầu bấm nút (không tự gọi khi mở màn, khác các provider đọc ở trên).
final webSessionActionProvider =
    Provider.autoDispose<Future<WebSessionLinkEntity> Function({String? planId})>(
  (ref) => ({String? planId}) => ref.read(subscriptionsRepositoryProvider).createWebSession(planId: planId),
);

/// Mở trang SePay trong app, trả 'success' | 'error' | 'cancel', hoặc null khi người dùng đóng giữa chừng. Test thay được.
final sepayCheckoutOpenerProvider = Provider<Future<String?> Function(BuildContext, CheckoutFormEntity)>(
  (ref) => (context, form) => Navigator.of(context, rootNavigator: true)
      .push<String>(MaterialPageRoute(builder: (_) => SepayCheckoutScreen(form: form))),
);
