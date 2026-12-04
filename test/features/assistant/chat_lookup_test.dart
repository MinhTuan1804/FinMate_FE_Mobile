import 'package:flutter_test/flutter_test.dart';
import 'package:finmate/features/accounts/domain/financial_account.dart';
import 'package:finmate/features/assistant/domain/chat_lookup.dart';
import 'package:finmate/features/transactions/domain/entities/transaction_entity.dart';

/// Tìm ví và giao dịch của CHÍNH người dùng theo tên trong câu lệnh chat: đúng một thì làm, không có hoặc nhiều thì nói rõ, không đoán.
void main() {
  FinancialAccount wallet(String id, String name) => FinancialAccount(id: id, type: AccountType.bank, name: name, balanceCents: BigInt.zero);

  final wallets = [wallet('cash', 'Tiền mặt'), wallet('vcb', 'Vietcombank'), wallet('vcb2', 'Vietcombank tiết kiệm'), wallet('momo', 'MoMo')];

  group('pickWallets', () {
    test('mỗi đầu khớp đúng một ví (không dấu vẫn khớp; trùng tên đầy đủ thắng tên chứa)', () {
      final picked = pickWallets(wallets, 'tien mat', 'Vietcombank');

      expect((picked.from?.id, picked.to?.id, picked.problem), ('cash', 'vcb', null));
    });

    test('không thấy ví thì nói tên, không chọn gì', () {
      final picked = pickWallets(wallets, 'Techcombank', 'MoMo');

      expect(picked.from, isNull);
      expect(picked.problem, contains('không thấy ví nào tên "Techcombank"'));
    });

    test('tên khớp nhiều ví thì liệt kê, không chọn gì', () {
      final picked = pickWallets(wallets, 'MoMo', 'viet');

      expect(picked.to, isNull);
      expect(picked.problem, allOf(contains('Vietcombank'), contains('Vietcombank tiết kiệm')));
    });

    test('hai đầu là một ví thì không chuyển', () {
      expect(pickWallets(wallets, 'MoMo', 'momo').problem, isNotNull);
    });
  });

  group('matchTransactions', () {
    TransactionEntity tx(String id, String description, {String? merchant}) => TransactionEntity(
          id: id,
          amountCents: BigInt.from(50000),
          type: TransactionType.expense,
          description: description,
          merchantName: merchant,
          date: DateTime(2026, 12, 2, 12),
          accountId: 'cash',
        );

    test('khớp theo mô tả hoặc tên nơi bán, không phân biệt dấu', () {
      final items = [tx('a', 'Ăn phở sáng'), tx('b', 'Cà phê', merchant: 'Highlands'), tx('c', 'Đổ xăng')];

      expect(matchTransactions(items, 'pho').map((t) => t.id), ['a']);
      expect(matchTransactions(items, 'highlands').map((t) => t.id), ['b']);
      expect(matchTransactions(items, 'trà sữa'), isEmpty);
    });
  });
}
