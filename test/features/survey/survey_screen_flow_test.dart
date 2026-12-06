import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:finmate/features/auth/domain/entities/user_profile.dart';
import 'package:finmate/features/auth/presentation/controllers/auth_controller.dart';
import 'package:finmate/features/survey/presentation/screens/survey_screen.dart';
import '../../fixtures/fixture.dart';
import '../auth/consent_fakes.dart';

/// Chuỗi thiết lập tài khoản mới: thu nhập đã khai ở bước thiết lập được điền sẵn vào khảo sát, từng nhóm số liệu có lời giải thích,
/// và màn nằm trong chuỗi có nhãn "Bước 3/4".
Map<String, dynamic> _survey({String status = 'pending', List<Map<String, dynamic>> answers = const []}) => {
      'success': true,
      'error': null,
      'meta': null,
      'data': {
        'status': status,
        'completedAt': status == 'completed' ? '2026-12-01T00:00:00Z' : null,
        'answers': answers,
        'questions': [
          {
            'code': 'income_amount',
            'group': 'money',
            'text': 'Mỗi tháng bạn thực nhận khoảng bao nhiêu?',
            'showIf': null,
            'answerType': 'amount',
            'planRole': 'income',
            'options': [],
          },
          {
            'code': 'fixed_housing',
            'group': 'money',
            'text': 'Tiền nhà hoặc tiền thuê trọ mỗi tháng',
            'showIf': null,
            'answerType': 'amount',
            'planRole': 'fixed',
            'options': [],
          },
          {
            'code': 'savings_balance',
            'group': 'money',
            'text': 'Hiện bạn đã có bao nhiêu tiền tiết kiệm?',
            'showIf': null,
            'answerType': 'amount',
            'planRole': 'savings_balance',
            'options': [],
          },
        ],
      },
    };

Future<void> _pump(WidgetTester tester, {int? profileIncome, String status = 'pending', List<Map<String, dynamic>> answers = const [], bool pushed = false}) async {
  tester.view.physicalSize = const Size(800, 3000);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final user = UserProfile(
    id: 'u1',
    email: 'probe@example.com',
    displayName: 'Probe',
    monthlyIncomeCents: profileIncome,
    isEmailVerified: true,
    notificationPrefs: NotificationPrefs.defaultPrefs(),
    createdAt: DateTime(2026),
    termsAccepted: true,
  );
  final auth = AuthController(repository: ConsentRepo(user));
  await auth.checkAuthStatus();
  final adapter = RouteAdapter((o) => respondJson(_survey(status: status, answers: answers)));
  final router = GoRouter(routes: [
    GoRoute(
      path: '/',
      builder: (c, _) => pushed
          ? Scaffold(body: TextButton(onPressed: () => c.push('/survey'), child: const Text('mở')))
          : const SurveyScreen(),
    ),
    GoRoute(path: '/survey', builder: (_, __) => const SurveyScreen()),
  ]);
  await tester.pumpWidget(ProviderScope(
    overrides: [apiClientProvider.overrideWithValue(testApiClient(adapter)), authControllerProvider.overrideWith((ref) => auth)],
    child: MaterialApp.router(routerConfig: router),
  ));
  await tester.pumpAndSettle();
  if (pushed) {
    await tester.tap(find.text('mở'));
    await tester.pumpAndSettle();
  }
}

void main() {
  group('Khảo sát trong chuỗi thiết lập', () {
    testWidgets('thu nhập đã khai ở bước thiết lập được điền sẵn, kèm dòng giải thích', (tester) async {
      await _pump(tester, profileIncome: 15000000);

      expect(find.text('15.000.000'), findsOneWidget);
      expect(find.byKey(const ValueKey('survey-income-prefilled')), findsOneWidget);
    });

    testWidgets('chưa khai thu nhập thì để trống, không có dòng giải thích', (tester) async {
      await _pump(tester, profileIncome: null);

      expect(find.byKey(const ValueKey('survey-income-prefilled')), findsNothing);
    });

    testWidgets('đã làm khảo sát rồi thì không điền đè lên câu trả lời', (tester) async {
      await _pump(tester, profileIncome: 15000000, status: 'completed', answers: [
        {'questionCode': 'income_amount', 'optionCode': null, 'amountVnd': 12000000},
      ]);

      expect(find.text('12.000.000'), findsOneWidget);
      expect(find.text('15.000.000'), findsNothing);
      expect(find.byKey(const ValueKey('survey-income-prefilled')), findsNothing);
    });

    testWidgets('sửa số được điền sẵn thì dòng giải thích biến mất', (tester) async {
      await _pump(tester, profileIncome: 15000000);

      await tester.enterText(find.descendant(of: find.byKey(const ValueKey('survey-amount-income_amount')), matching: find.byType(TextFormField)), '9000000');
      await tester.pumpAndSettle();

      expect(find.byKey(const ValueKey('survey-income-prefilled')), findsNothing);
    });

    testWidgets('mỗi nhóm số liệu có tên và lời giải thích', (tester) async {
      await _pump(tester, profileIncome: 15000000);

      for (final title in ['Thu nhập', 'Khoản cố định mỗi tháng', 'Tiền tiết kiệm hiện có']) {
        expect(find.text(title), findsOneWidget, reason: title);
      }
      expect(find.textContaining('ở bước sau bạn sẽ thêm từng khoản có ngày đến hạn'), findsOneWidget);
      expect(find.textContaining('Số muốn để dành thêm mỗi tháng'), findsOneWidget);
    });

    testWidgets('đi thẳng vào từ chuỗi thiết lập thì có nhãn Bước 3/4, mở từ Cá nhân thì không', (tester) async {
      await _pump(tester);
      expect(find.text('Bước 3/4 · Cách bạn quản lý tiền'), findsOneWidget);
    });

    testWidgets('mở bằng push (từ Cá nhân) không hiện nhãn bước', (tester) async {
      await _pump(tester, pushed: true);
      expect(find.byKey(const ValueKey('flow-step-label')), findsNothing);
    });
  });
}
