import 'package:finmate/features/qr_transfers/domain/bank_message.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('bỏ dấu tiếng Việt, giữ hoa thường', () {
    expect(toBankMessage('Tiền ăn trưa Đức'), 'Tien an trua Duc');
    expect(toBankMessage('ĐỖ ƯỚC'), 'DO UOC');
  });
  test('bỏ ký tự đặc biệt, gộp khoảng trắng', () {
    expect(toBankMessage('  cà phê - 50k!!  nhé '), 'ca phe 50k nhe');
    expect(toBankMessage('😀'), '');
  });
}
