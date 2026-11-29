import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:finmate/features/planning/presentation/widgets/loan_interest_dialog.dart';

/// BR-23: gắn một giao dịch ngân hàng có sẵn vào khoản vay thì hỏi phần lãi nằm trong số đó.
void main() {
  late BigInt? result;
  late bool closed;

  Future<void> open(WidgetTester tester) async {
    result = null;
    closed = false;
    await tester.pumpWidget(const SizedBox());
    await tester.pumpWidget(MaterialApp(
      home: Builder(
        builder: (context) => TextButton(
          onPressed: () async {
            result = await askLoanInterest(context, amountCents: BigInt.from(1200000), loanTitle: 'Vay mua xe');
            closed = true;
          },
          child: const Text('mở'),
        ),
      ),
    ));
    await tester.tap(find.text('mở'));
    await tester.pumpAndSettle();
  }

  testWidgets('để trống thì không có lãi; nhập thì trả đúng số; Hủy thì không gắn', (tester) async {
    await open(tester);
    await tester.tap(find.byKey(const ValueKey('loan-interest-confirm')));
    await tester.pumpAndSettle();
    expect((closed, result), (true, BigInt.zero));

    await open(tester);
    await tester.enterText(find.byKey(const ValueKey('loan-interest-field')), '200000');
    await tester.tap(find.byKey(const ValueKey('loan-interest-confirm')));
    await tester.pumpAndSettle();
    expect((closed, result), (true, BigInt.from(200000)));

    await open(tester);
    await tester.tap(find.text('Hủy'));
    await tester.pumpAndSettle();
    expect((closed, result), (true, null));
  });

  testWidgets('tiền lãi phải nhỏ hơn số tiền của giao dịch', (tester) async {
    await open(tester);
    await tester.enterText(find.byKey(const ValueKey('loan-interest-field')), '1200000');
    await tester.tap(find.byKey(const ValueKey('loan-interest-confirm')));
    await tester.pumpAndSettle();

    expect(find.text('Tiền lãi phải nhỏ hơn số tiền của giao dịch.'), findsOneWidget);
    expect(closed, isFalse);
  });
}
