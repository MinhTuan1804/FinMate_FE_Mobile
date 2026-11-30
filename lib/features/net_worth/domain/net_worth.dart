import 'package:finmate/core/format/money.dart';

DateTime? _date(Object? value) => value == null ? null : DateTime.parse(value as String);

List<T> _list<T>(Object? json, T Function(Map<String, dynamic> item) fromJson) =>
    [for (final item in json as List? ?? const []) fromJson(item as Map<String, dynamic>)];

/// Một dòng đơn giản: ví (số dư) hoặc khoản cho vay (gốc còn phải thu).
class NetWorthLine {
  final String id;
  final String name;
  final BigInt amountCents;
  final String? counterparty;
  final DateTime? dueDate;

  const NetWorthLine({required this.id, required this.name, required this.amountCents, this.counterparty, this.dueDate});
}

class NetWorthLoanDebt {
  final NetWorthLine line;

  /// false = trùng với một khoản trả góp nên server không cộng vào tổng nợ.
  final bool counted;
  final String? duplicateOfRecurringItemId;

  const NetWorthLoanDebt({required this.line, required this.counted, this.duplicateOfRecurringItemId});
}

class NetWorthInstallment {
  final String id;
  final String name;
  final BigInt amountCents;
  final int remainingPeriods;
  final BigInt remainingCents;
  final bool paused;

  const NetWorthInstallment({
    required this.id,
    required this.name,
    required this.amountCents,
    required this.remainingPeriods,
    required this.remainingCents,
    required this.paused,
  });
}

NetWorthLine _loan(Map<String, dynamic> json) => NetWorthLine(
      id: json['loanId'] as String,
      name: json['title'] as String? ?? '',
      amountCents: parseCents(json['remainingCents']),
      counterparty: json['counterparty'] as String?,
      dueDate: _date(json['dueDate']),
    );

/// Tài sản ròng (GET /me/net-worth). Mọi số do server tính; app chỉ hiển thị.
class NetWorthEntity {
  final BigInt walletsCents;
  final BigInt receivablesCents;
  final BigInt totalAssetsCents;
  final BigInt loanDebtCents;
  final BigInt installmentDebtCents;
  final BigInt totalLiabilitiesCents;
  final BigInt netWorthCents;
  final List<NetWorthLine> wallets;
  final List<NetWorthLine> receivables;
  final List<NetWorthLoanDebt> loanDebts;
  final List<NetWorthInstallment> installmentDebts;
  final List<String> warnings;

  const NetWorthEntity({
    required this.walletsCents,
    required this.receivablesCents,
    required this.totalAssetsCents,
    required this.loanDebtCents,
    required this.installmentDebtCents,
    required this.totalLiabilitiesCents,
    required this.netWorthCents,
    required this.wallets,
    required this.receivables,
    required this.loanDebts,
    required this.installmentDebts,
    required this.warnings,
  });

  bool get isEmpty => wallets.isEmpty && receivables.isEmpty && loanDebts.isEmpty && installmentDebts.isEmpty;

  bool get hasDuplicateDebt => warnings.contains('possible_duplicate_debt');

  String? installmentName(String? id) => installmentDebts.where((i) => i.id == id).firstOrNull?.name;

  factory NetWorthEntity.fromJson(Map<String, dynamic> json) => NetWorthEntity(
        walletsCents: parseCents(json['walletsCents']),
        receivablesCents: parseCents(json['receivablesCents']),
        totalAssetsCents: parseCents(json['totalAssetsCents']),
        loanDebtCents: parseCents(json['loanDebtCents']),
        installmentDebtCents: parseCents(json['installmentDebtCents']),
        totalLiabilitiesCents: parseCents(json['totalLiabilitiesCents']),
        netWorthCents: parseCents(json['netWorthCents']),
        wallets: _list(
          json['wallets'],
          (w) => NetWorthLine(id: w['id'] as String, name: w['name'] as String? ?? '', amountCents: parseCents(w['balanceCents'])),
        ),
        receivables: _list(json['receivables'], _loan),
        loanDebts: _list(
          json['loanDebts'],
          (l) => NetWorthLoanDebt(
            line: _loan(l),
            counted: l['counted'] as bool? ?? true,
            duplicateOfRecurringItemId: l['duplicateOfRecurringItemId'] as String?,
          ),
        ),
        installmentDebts: _list(
          json['installmentDebts'],
          (i) => NetWorthInstallment(
            id: i['recurringItemId'] as String,
            name: i['name'] as String? ?? '',
            amountCents: parseCents(i['amountCents']),
            remainingPeriods: i['remainingPeriods'] as int? ?? 0,
            remainingCents: parseCents(i['remainingCents']),
            paused: i['status'] == 'paused',
          ),
        ),
        warnings: [...(json['warnings'] as List? ?? const []).cast<String>()],
      );
}
