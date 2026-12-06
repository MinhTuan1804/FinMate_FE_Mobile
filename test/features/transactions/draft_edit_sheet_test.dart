import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:finmate/features/categories/presentation/categories_provider.dart';
import 'package:finmate/features/transactions/domain/entities/transaction_entity.dart';
import 'package:finmate/features/transactions/presentation/widgets/draft_edit_sheet.dart';

/// Nháp từ thông báo ngân hàng mà ai-service không tìm được tên đối tác (ghi chú "tra no" không phải tên): ô đối tác để trống và gợi ý "Chưa rõ".
TransactionEntity _draft({String? merchant}) => TransactionEntity(
      id: 'd1',
      amountCents: BigInt.from(2000),
      type: TransactionType.income,
      merchantName: merchant,
      description: 'tra no',
      date: DateTime(2026, 12, 4, 22, 51),
      accountId: 'a1',
      status: TransactionStatus.draft,
    );

Future<void> _pump(WidgetTester tester, TransactionEntity draft) async {
  tester.view.physicalSize = const Size(900, 3000);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(ProviderScope(
    overrides: [categoriesProvider.overrideWith((ref) async => const [])],
    child: MaterialApp(home: Scaffold(body: SingleChildScrollView(child: DraftEditSheet(draft: draft)))),
  ));
  await tester.pump();
}

void main() {
  testWidgets('đối tác trống thì ô hiện gợi ý "Chưa rõ" và ghi chú vẫn là "tra no"', (tester) async {
    await _pump(tester, _draft());

    final partner = tester.widget<TextField>(find.widgetWithText(TextField, 'Cửa hàng / đối tác').first);
    expect(partner.decoration?.hintText, 'Chưa rõ');
    expect(partner.controller?.text, isEmpty);
    expect(find.widgetWithText(TextField, 'tra no'), findsOneWidget);
  });

  testWidgets('có tên đối tác thì hiện tên đó, ô vẫn có gợi ý nhưng không che tên', (tester) async {
    await _pump(tester, _draft(merchant: 'LE MINH TUAN'));

    expect(find.widgetWithText(TextField, 'LE MINH TUAN'), findsOneWidget);
  });
}
