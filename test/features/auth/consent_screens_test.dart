import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:finmate/shared/widgets/glass/glass_buttons.dart';
import 'package:finmate/features/auth/presentation/controllers/auth_controller.dart';
import 'package:finmate/features/auth/presentation/screens/training_consent_screen.dart';
import 'package:finmate/features/auth/presentation/screens/terms_consent_screen.dart';
import 'package:finmate/features/profile/data/legal_repository.dart';
import 'package:finmate/features/profile/domain/legal_document.dart';
import 'consent_fakes.dart';

/// Màn đồng ý: điều khoản chung (bắt buộc để vào app, đã gồm việc gửi tên món cho AI) và đóng góp dữ liệu huấn luyện (riêng, tùy chọn).
void main() {
  Future<void> pump(WidgetTester tester, ConsentRepo repo, Widget home) async {
    tester.view.physicalSize = const Size(800, 2400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final auth = AuthController(repository: repo);
    await auth.checkAuthStatus(); // như app thật: hồ sơ đã nạp xong trước khi người dùng thấy màn nào
    await tester.pumpWidget(ProviderScope(
      overrides: [authControllerProvider.overrideWith((ref) => auth)],
      child: MaterialApp(home: home),
    ));
    await tester.pumpAndSettle();
  }

  /// Văn bản do "máy chủ" trả: Chính sách có mục đầu là tóm tắt do admin soạn. [served] = false: máy chủ không trả văn bản nào.
  LegalDocument docFor(String kind) => LegalDocument(
        version: 7,
        updatedAt: null,
        sections: kind == 'privacy'
            ? const [
                LegalSection(title: 'Tóm tắt', body: 'Nội dung tóm tắt do admin soạn.'),
                LegalSection(title: '1. Dữ liệu gửi cho bên thứ ba', body: 'Nội dung bên thứ ba do admin soạn.'),
              ]
            : const [LegalSection(title: '1. Về dịch vụ', body: 'Nội dung điều khoản do admin soạn.')],
      );

  Future<void> pumpTerms(WidgetTester tester, ConsentRepo repo, {bool served = true}) async {
    tester.view.physicalSize = const Size(800, 3000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final auth = AuthController(repository: repo);
    await auth.checkAuthStatus();
    await tester.pumpWidget(ProviderScope(
      overrides: [
        authControllerProvider.overrideWith((ref) => auth),
        legalDocumentProvider.overrideWith((ref, kind) async => served ? docFor(kind) : null),
      ],
      child: const MaterialApp(home: TermsConsentScreen()),
    ));
    await tester.pumpAndSettle();
  }

  group('màn Điều khoản và Quyền riêng tư', () {
    testWidgets('hiện đúng văn bản máy chủ trả (Chính sách mở sẵn, Điều khoản gập); nút Đồng ý chỉ bấm được sau khi tick', (tester) async {
      final repo = ConsentRepo(consentTestUser());
      await pumpTerms(tester, repo);

      expect(find.text('Trước khi bắt đầu'), findsOneWidget);
      expect(find.text('Chính sách quyền riêng tư'), findsOneWidget);
      expect(find.text('Điều khoản sử dụng'), findsOneWidget);
      expect(find.text('Phiên bản 7'), findsNWidgets(2));
      expect(find.text('Nội dung tóm tắt do admin soạn.'), findsOneWidget, reason: 'mục đầu của Chính sách mở sẵn');
      expect(find.text('Nội dung điều khoản do admin soạn.'), findsNothing, reason: 'Điều khoản gập lại cho đến khi mở');

      await tester.tap(find.text('Điều khoản sử dụng'));
      await tester.pumpAndSettle();
      expect(find.text('Nội dung điều khoản do admin soạn.'), findsOneWidget);

      final button = find.widgetWithText(ElevatedButton, 'Đồng ý & Tiếp tục');
      expect(tester.widget<ElevatedButton>(button).onPressed, isNull);
      await tester.tap(find.byType(Checkbox));
      await tester.pump();
      expect(tester.widget<ElevatedButton>(button).onPressed, isNotNull);
    });

    testWidgets('không còn chữ chính sách viết cứng trong app', (tester) async {
      await pumpTerms(tester, ConsentRepo(consentTestUser()));

      for (final hardcoded in ['Không chia sẻ bên thứ ba', 'Bảo mật cấp ngân hàng', 'Google Cloud Vision', 'Gemini', 'OpenRouter', 'xóa sau 90 ngày']) {
        expect(find.textContaining(hardcoded), findsNothing, reason: hardcoded);
      }
    });

    testWidgets('đồng ý gửi đúng số phiên bản của văn bản vừa hiển thị', (tester) async {
      final repo = ConsentRepo(consentTestUser());
      await pumpTerms(tester, repo);

      await tester.tap(find.byType(Checkbox));
      await tester.pump();
      await tester.tap(find.widgetWithText(ElevatedButton, 'Đồng ý & Tiếp tục'));
      await tester.pumpAndSettle();

      expect(repo.calls, ['accept:terms']);
      expect(repo.versions, [7]);
    });

    testWidgets('máy chủ không trả văn bản: báo lỗi, cho thử lại, không cho đồng ý khi chưa đọc được', (tester) async {
      final repo = ConsentRepo(consentTestUser());
      await pumpTerms(tester, repo, served: false);

      expect(find.byKey(const ValueKey('consent-load-error')), findsOneWidget);
      expect(find.byKey(const ValueKey('consent-retry')), findsOneWidget);
      expect(tester.widget<Checkbox>(find.byType(Checkbox)).onChanged, isNull);
      expect(tester.widget<ElevatedButton>(find.widgetWithText(ElevatedButton, 'Đồng ý & Tiếp tục')).onPressed, isNull);
      expect(repo.calls, isEmpty);
    });

    testWidgets('công tắc đóng góp dữ liệu mặc định tắt: tick Đồng ý chỉ ghi điều khoản, không ghi training', (tester) async {
      final repo = ConsentRepo(consentTestUser());
      await pumpTerms(tester, repo);

      expect(tester.widget<Switch>(find.byKey(const ValueKey('training-switch'))).value, isFalse);
      await tester.tap(find.byType(Checkbox));
      await tester.pump();
      await tester.tap(find.widgetWithText(ElevatedButton, 'Đồng ý & Tiếp tục'));
      await tester.pumpAndSettle();

      expect(repo.calls, ['accept:terms']);
      expect(repo.user.aiConsentGranted, isTrue); // server tự bật AI khi đồng ý Điều khoản
      expect(repo.user.trainingConsentGranted, isFalse);
    });

    testWidgets('người dùng tự bật công tắc đóng góp dữ liệu rồi Đồng ý: ghi điều khoản trước, rồi training', (tester) async {
      final repo = ConsentRepo(consentTestUser());
      await pumpTerms(tester, repo);

      await tester.tap(find.byKey(const ValueKey('training-switch')));
      await tester.tap(find.byType(Checkbox));
      await tester.pump();
      await tester.tap(find.widgetWithText(ElevatedButton, 'Đồng ý & Tiếp tục'));
      await tester.pumpAndSettle();

      expect(repo.calls, ['accept:terms', 'accept:training']);
      expect(repo.user.trainingConsentGranted, isTrue);
    });

    testWidgets('lỗi mạng: hiện lỗi, không coi là đã đồng ý, bấm lại được', (tester) async {
      final repo = ConsentRepo(consentTestUser())..failNext = true;
      await pumpTerms(tester, repo);
      await tester.tap(find.byType(Checkbox));
      await tester.pump();

      await tester.tap(find.widgetWithText(ElevatedButton, 'Đồng ý & Tiếp tục'));
      await tester.pumpAndSettle();

      expect(find.text('Không lưu được, thử lại nhé'), findsOneWidget);
      expect(repo.user.termsAccepted, isFalse);
      expect(tester.widget<ElevatedButton>(find.widgetWithText(ElevatedButton, 'Đồng ý & Tiếp tục')).onPressed, isNotNull);
    });
  });

  group('màn đồng ý đóng góp dữ liệu huấn luyện (ensureTrainingConsent)', () {
    bool? result;

    Widget host() => Consumer(
          builder: (context, ref, _) => Scaffold(
            body: Center(
              child: ElevatedButton(
                onPressed: () async => result = await ensureTrainingConsent(context, ref),
                child: const Text('bật'),
              ),
            ),
          ),
        );

    Future<void> open(WidgetTester tester, ConsentRepo repo) async {
      await pump(tester, repo, host());
      await tester.tap(find.text('bật'));
      await tester.pumpAndSettle();
    }

    setUp(() => result = null);

    testWidgets('đã đồng ý rồi: trả true ngay, không hiện màn', (tester) async {
      await pump(tester, ConsentRepo(consentTestUser(terms: true, training: true)), host());

      await tester.tap(find.text('bật'));
      await tester.pumpAndSettle();

      expect(result, isTrue);
      expect(find.text('Đóng góp dữ liệu để cải thiện phân loại'), findsNothing);
    });

    testWidgets('nói thật những gì được lưu, không lưu, ở đâu, bao lâu và cách rút lại', (tester) async {
      await open(tester, ConsentRepo(consentTestUser(terms: true)));

      expect(find.text('Đóng góp dữ liệu để cải thiện phân loại'), findsOneWidget);
      expect(find.textContaining('đã ẩn số điện thoại, số tài khoản, email và địa chỉ'), findsOneWidget);
      expect(find.textContaining('ảnh hóa đơn, âm thanh'), findsOneWidget);
      expect(find.textContaining('có thể còn sót'), findsOneWidget); // nói thật rằng tên người chưa được ẩn hết
      expect(find.textContaining('vẫn nối được về tài khoản của bạn'), findsOneWidget);
      expect(find.textContaining('không chia sẻ cho bên thứ ba'), findsOneWidget);
      expect(find.textContaining('bị xóa sau 7 ngày'), findsOneWidget);
      expect(find.textContaining('dữ liệu bạn đã đóng góp sẽ bị xóa'), findsOneWidget);
      expect(tester.widget<GlassPrimaryButton>(find.widgetWithText(GlassPrimaryButton, 'Đồng ý và tiếp tục')).onPressed, isNull); // phải tick trước
    });

    testWidgets('tick rồi đồng ý: ghi đồng ý training và trả true', (tester) async {
      final repo = ConsentRepo(consentTestUser(terms: true));
      await open(tester, repo);

      await tester.tap(find.byType(Checkbox));
      await tester.pump();
      await tester.tap(find.widgetWithText(GlassPrimaryButton, 'Đồng ý và tiếp tục'));
      await tester.pumpAndSettle();

      expect(repo.calls, ['accept:training']);
      expect(result, isTrue);
    });

    testWidgets('"Để sau": trả false và không ghi gì', (tester) async {
      final repo = ConsentRepo(consentTestUser(terms: true));
      await open(tester, repo);

      await tester.tap(find.text('Để sau'));
      await tester.pumpAndSettle();

      expect(result, isFalse);
      expect(repo.calls, isEmpty);
    });

    testWidgets('lỗi mạng khi ghi: ở lại màn, hiện lỗi, chưa coi là đã đồng ý', (tester) async {
      final repo = ConsentRepo(consentTestUser(terms: true))..failNext = true;
      await open(tester, repo);
      await tester.tap(find.byType(Checkbox));
      await tester.pump();

      await tester.tap(find.widgetWithText(GlassPrimaryButton, 'Đồng ý và tiếp tục'));
      await tester.pumpAndSettle();

      expect(find.text('Không lưu được, thử lại nhé'), findsOneWidget);
      expect(result, isNull);
      expect(repo.user.trainingConsentGranted, isFalse);
    });
  });
}
