import '../../accounts/domain/financial_account.dart';
import '../../transactions/domain/entities/transaction_entity.dart';

/// So tên không phân biệt hoa thường và dấu: người dùng gõ "thu cung" vẫn khớp nhóm "Thú cưng".
String foldName(String text) {
  const from = 'àáảãạăằắẳẵặâầấẩẫậèéẻẽẹêềếểễệìíỉĩịòóỏõọôồốổỗộơờớởỡợùúủũụưừứửữựỳýỷỹỵđ';
  const to = 'aaaaaaaaaaaaaaaaaeeeeeeeeeeeiiiiiooooooooooooooooouuuuuuuuuuuyyyyyd';
  final buffer = StringBuffer();
  for (final unit in text.toLowerCase().trim().runes) {
    final char = String.fromCharCode(unit);
    final index = from.indexOf(char);
    buffer.write(index < 0 ? char : to[index]);
  }
  return buffer.toString().replaceAll(RegExp(r'\s+'), ' ');
}

/// Tên khớp khi bằng nhau hoặc chứa nhau sau khi bỏ dấu.
bool nameMatches(String candidate, String said) {
  final a = foldName(candidate);
  final b = foldName(said);
  return b.isNotEmpty && a.isNotEmpty && (a == b || a.contains(b) || b.contains(a));
}

/// Ví khớp tên [said]: trùng tên đầy đủ (bỏ dấu) thắng; không có thì các ví có tên chứa nhau.
List<FinancialAccount> _walletsNamed(List<FinancialAccount> accounts, String said) {
  final exact = accounts.where((a) => foldName(a.name) == foldName(said)).toList();
  return exact.isNotEmpty ? exact : accounts.where((a) => nameMatches(a.name, said)).toList();
}

/// Hai ví của lệnh chuyển "từ [from] sang [to]": mỗi đầu phải khớp đúng một ví và hai ví khác nhau; không thì [problem] là câu nói rõ vì sao, không chọn gì.
({FinancialAccount? from, FinancialAccount? to, String? problem}) pickWallets(List<FinancialAccount> accounts, String from, String to) {
  String? problem(String said, List<FinancialAccount> found) => found.isEmpty
      ? 'Mình không thấy ví nào tên "$said".'
      : found.length > 1
          ? 'Mình thấy ${found.length} ví khớp "$said": ${found.map((a) => a.name).join(', ')}. Bạn nói rõ hơn giúp mình nhé.'
          : null;
  final source = _walletsNamed(accounts, from);
  final target = _walletsNamed(accounts, to);
  final why = problem(from, source) ?? problem(to, target);
  if (why != null) return (from: null, to: null, problem: why);
  if (source.single.id == target.single.id) return (from: null, to: null, problem: 'Ví chuyển đi và ví nhận là một. Bạn nói rõ hai ví khác nhau giúp mình nhé.');
  return (from: source.single, to: target.single, problem: null);
}

/// Giao dịch có mô tả hoặc tên nơi bán khớp [said].
List<TransactionEntity> matchTransactions(List<TransactionEntity> items, String said) =>
    items.where((t) => nameMatches(t.description, said) || nameMatches(t.merchantName ?? '', said)).toList();
