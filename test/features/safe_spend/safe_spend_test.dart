import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:finmate/features/finance_methods/domain/finance_method.dart';
import 'package:finmate/features/finance_methods/presentation/controllers/finance_methods_controller.dart';
import 'package:finmate/features/planning/presentation/controllers/planning_controller.dart';
import 'package:finmate/features/safe_spend/data/cost_declaration_repository.dart';
import 'package:finmate/features/safe_spend/domain/safe_spend.dart';
import 'package:finmate/features/safe_spend/presentation/screens/cost_setup_screen.dart';
import 'package:finmate/features/safe_spend/presentation/widgets/safe_spend_breakdown_sheet.dart';

Map<String, dynamic> safeSpendJson([Map<String, dynamic> changes = const {}]) => {
      'status': 'plan',
      'todayCents': 216666,
      'groups': {'debt': 'declared', 'fixed': 'declared', 'irregular': 'declared', 'saving': 'declared'},
      'missingGroups': <String>[],
      'incomeCents': 17000000,
      'debtCents': 2000000,
      'fixedCents': 5000000,
      'irregularCents': 500000,
      'savingCents': 3000000,
      'freeCents': 6500000,
      'poolCents': 6500000,
      'livingSpentCents': 1200000,
      'daysInMonth': 30,
      'daysLeft': 20,
      'cashCapCents': 900000,
      'daysToIncome': 12,
      'binding': 'plan',
      'enoughHistory': false,
      'limitedByBudget': false,
      'expectedSavingCents': 4500000,
      'expectedSavingIsReference': true,
      'warnings': <String>[],
      ...changes,
    };

SpendableEntity spendableWith(Map<String, dynamic> safe, {int? safeToday, String? basis}) => SpendableEntity.fromJson({
      'goalMode': null,
      'incomeCents': 17000000,
      'spentCents': 0,
      'goalSetAsideCents': 0,
      'spendableCents': 17000000,
      'goals': <dynamic>[],
      'safeTodayCents': safeToday,
      'safeTodayBasis': basis ?? safe['status'],
      'safeSpend': safe,
    });

class _FakeDeclarations implements CostDeclarationRepository {
  List<String>? confirmed;
  BigInt? savingAmount;

  @override
  Future<CostDeclarationEntity> get() async => const CostDeclarationEntity(
        groups: {'debt': 'unknown', 'fixed': 'unknown', 'irregular': 'unknown', 'saving': 'unknown'},
        savingAmountCents: null,
      );

  @override
  Future<void> save(List<String> confirmed, BigInt? savingAmountCents) async {
    this.confirmed = confirmed;
    savingAmount = savingAmountCents;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

Future<void> _pumpSetup(WidgetTester tester, _FakeDeclarations declarations, {String? next}) async {
  tester.view.physicalSize = const Size(800, 2400);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final router = GoRouter(initialLocation: '/cost-setup', routes: [
    GoRoute(path: '/cost-setup', builder: (_, __) => CostSetupScreen(next: next)),
    GoRoute(path: '/home', builder: (_, __) => const Text('trang chủ')),
    GoRoute(path: '/finance-methods', builder: (_, __) => const Text('gợi ý cách quản lý')),
  ]);
  await tester.pumpWidget(ProviderScope(
    overrides: [
      costDeclarationRepositoryProvider.overrideWithValue(declarations),
      spendableProvider.overrideWith((ref) async => spendableWith(safeSpendJson({
            'status': 'incomplete',
            'debtCents': 0,
            'irregularCents': 0,
            'savingCents': 0,
            'missingGroups': ['debt', 'fixed', 'irregular', 'saving'],
          }))),
    ],
    child: MaterialApp.router(routerConfig: router),
  ));
  await tester.pumpAndSettle();
}

Future<void> _pumpBreakdown(WidgetTester tester, Map<String, dynamic> changes) async {
  tester.view.physicalSize = const Size(800, 2400);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(MaterialApp(
    home: Scaffold(body: SafeSpendBreakdown(data: SafeSpendEntity.fromJson(safeSpendJson(changes)))),
  ));
}

void main() {
  group('Màn khai các khoản chi', () {
    testWidgets('nhóm trống hỏi "Tôi không có", nhóm có dữ liệu hỏi "Danh sách đã đủ"; lưu đúng nhóm đã bật', (tester) async {
      final declarations = _FakeDeclarations();
      await _pumpSetup(tester, declarations);

      // Chỉ chi cố định có dữ liệu (5.000.000); ba nhóm còn lại trống.
      expect(find.text('Danh sách đã đủ'), findsOneWidget);
      expect(find.text('Tôi không có'), findsNWidgets(3));
      // Các nút thêm dữ liệu phải nhìn ra là nút
      expect(find.widgetWithText(OutlinedButton, 'Sổ vay'), findsOneWidget);
      expect(find.widgetWithText(OutlinedButton, 'Thêm trả góp'), findsOneWidget);

      await tester.tap(find.byKey(const ValueKey('cost-confirm-debt')));
      await tester.tap(find.byKey(const ValueKey('cost-confirm-fixed')));
      await tester.enterText(find.byKey(const ValueKey('cost-saving-amount')), '1.500.000');
      await tester.pump();
      await tester.tap(find.byKey(const ValueKey('cost-confirm-saving')));
      await tester.pump();
      await tester.tap(find.byKey(const ValueKey('cost-save')));
      await tester.pumpAndSettle();

      // "Khoản không đều" còn trống và chưa xác nhận: hỏi một lần; chọn "Tôi không có" thì ghi là không có rồi lưu.
      expect(find.byKey(const ValueKey('cost-unresolved-dialog')), findsOneWidget);
      expect(find.textContaining('Khoản không đều'), findsWidgets);
      await tester.tap(find.byKey(const ValueKey('cost-unresolved-none')));
      await tester.pumpAndSettle();

      expect(declarations.confirmed, ['debt', 'fixed', 'irregular', 'saving']);
      expect(declarations.savingAmount, BigInt.from(1500000));
      expect(find.text('trang chủ'), findsOneWidget);
    });

    testWidgets('lưu khi còn nhóm trống: chọn "Quay lại thêm" thì không lưu gì', (tester) async {
      final declarations = _FakeDeclarations();
      await _pumpSetup(tester, declarations);

      await tester.tap(find.byKey(const ValueKey('cost-save')));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('cost-unresolved-dialog')), findsOneWidget);
      await tester.tap(find.text('Quay lại thêm'));
      await tester.pumpAndSettle();

      expect(declarations.confirmed, isNull);
      expect(find.text('trang chủ'), findsNothing);
    });

    testWidgets('"Để sau" không lưu gì và về trang chủ; sau khảo sát thì đi tiếp sang gợi ý cách quản lý', (tester) async {
      final declarations = _FakeDeclarations();
      await _pumpSetup(tester, declarations);
      await tester.tap(find.text('Để sau'));
      await tester.pumpAndSettle();

      expect(declarations.confirmed, isNull);
      expect(find.text('trang chủ'), findsOneWidget);

      await tester.pumpWidget(const SizedBox());
      await _pumpSetup(tester, declarations, next: '/finance-methods');
      await tester.tap(find.text('Để sau'));
      await tester.pumpAndSettle();

      expect(find.text('gợi ý cách quản lý'), findsOneWidget);
    });
  });

  group('Bảng cách tính', () {
    // Có số rồi thì thẻ không còn nút khai: đây là đường duy nhất quay lại sửa 4 câu
    testWidgets('"Sửa các khoản" đóng bảng và mở lại màn khai', (tester) async {
      tester.view.physicalSize = const Size(800, 2400);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final router = GoRouter(routes: [
        GoRoute(
          path: '/',
          builder: (_, __) => Scaffold(
            body: Builder(
              builder: (context) => TextButton(
                onPressed: () => showSafeSpendBreakdown(context, SafeSpendEntity.fromJson(safeSpendJson())),
                child: const Text('mở bảng'),
              ),
            ),
          ),
        ),
        GoRoute(path: '/cost-setup', builder: (_, __) => const Scaffold(body: Text('màn khai'))),
      ]);
      await tester.pumpWidget(MaterialApp.router(routerConfig: router));
      await tester.tap(find.text('mở bảng'));
      await tester.pumpAndSettle();

      await tester.tap(find.widgetWithText(OutlinedButton, 'Sửa các khoản'));
      await tester.pumpAndSettle();
      expect(find.text('màn khai'), findsOneWidget);

      router.pop();
      await tester.pumpAndSettle();
      expect(find.text('Cách tính chi an toàn'), findsNothing, reason: 'bảng mang số cũ phải đóng lại');
    });

    testWidgets('hiện đủ các khoản, số ngày, mức đang chặn và tiết kiệm dự kiến (tham khảo)', (tester) async {
      await _pumpBreakdown(tester, const {});

      for (final amount in ['17.000.000', '2.000.000', '5.000.000', '500.000', '3.000.000', '6.500.000', '1.200.000', '900.000']) {
        expect(find.textContaining('$amount ₫'), findsWidgets, reason: amount);
      }
      expect(find.textContaining('20 / 30 ngày'), findsOneWidget);
      // BR-SAFE-12: luật chia đều áp dụng cho mọi người, bảng phải nói ra kể cả khi đã đủ dữ liệu
      expect(find.text('Mỗi ngày không vượt quá phần chia đều cho cả tháng.'), findsOneWidget);
      expect(find.text('Đang tính theo phần tiền tự do chia theo ngày'), findsOneWidget);
      expect(find.text('Dự kiến để dành 4.500.000 ₫ (tham khảo)'), findsOneWidget);
      expect(find.textContaining('ít hơn mức bạn định để dành'), findsNothing);
    });

    testWidgets('bị chặn bởi số dư, để dành dự kiến thấp hơn kế hoạch, và không đoán được thì không hiện', (tester) async {
      await _pumpBreakdown(tester, const {'binding': 'cash', 'expectedSavingCents': 2000000, 'expectedSavingIsReference': false});

      expect(find.text('Đang giới hạn theo số dư trong ví'), findsOneWidget);
      expect(find.text('Dự kiến để dành 2.000.000 ₫'), findsOneWidget);
      expect(find.textContaining('ít hơn mức bạn định để dành'), findsOneWidget);

      await _pumpBreakdown(tester, const {'expectedSavingCents': null});
      expect(find.textContaining('Dự kiến để dành'), findsNothing);

      // Không đặt mức để dành thì không so sánh: "ít hơn mức bạn định để dành (0 ₫)" là câu vô nghĩa
      await tester.pumpWidget(const SizedBox());
      await _pumpBreakdown(tester, const {'savingCents': 0, 'expectedSavingCents': -1803000});
      expect(find.textContaining('Dự kiến thiếu 1.803.000 ₫'), findsOneWidget);
      expect(find.textContaining('ít hơn mức bạn định để dành'), findsNothing);
    });

    testWidgets('thiếu tiền thì nêu khoản lớn nhất; thiếu vì ngân sách thì nói rõ', (tester) async {
      await _pumpBreakdown(tester, const {
        'status': 'shortfall', 'todayCents': null, 'fixedCents': 20000000, 'freeCents': -8500000, 'poolCents': -8500000, 'binding': 'shortfall',
      });
      expect(find.text('Khoản lớn nhất: chi cố định 20.000.000 ₫'), findsOneWidget);

      await _pumpBreakdown(tester, const {
        'status': 'shortfall', 'todayCents': null, 'poolCents': -500000, 'binding': 'shortfall', 'limitedByBudget': true,
      });
      expect(find.text('Ngân sách bạn đặt không đủ cho các khoản bắt buộc.'), findsOneWidget);
    });
  });

  group('Ngân sách và Kế hoạch', () {
    Future<BigInt?> limit(WidgetTester tester, SpendableEntity spendable) async {
      BigInt? value;
      await tester.pumpWidget(const SizedBox());
      await tester.pumpWidget(ProviderScope(
        overrides: [spendableProvider.overrideWith((ref) async => spendable)],
        child: Consumer(builder: (_, ref, __) {
          value = effectiveDailySafeLimit(ref);
          return const SizedBox();
        }),
      ));
      await tester.pumpAndSettle();
      return value;
    }

    testWidgets('chỉ dùng số của server, không tự tính lại khi server không đưa số', (tester) async {
      expect(await limit(tester, spendableWith(safeSpendJson(), safeToday: 216666)), BigInt.from(216666));
      expect(await limit(tester, spendableWith(safeSpendJson(), safeToday: -5000)), BigInt.zero);
      expect(await limit(tester, spendableWith(safeSpendJson({'status': 'incomplete'}))), isNull);
    });
  });
}
