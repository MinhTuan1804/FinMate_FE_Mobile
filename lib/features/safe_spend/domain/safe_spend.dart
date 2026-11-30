import 'package:finmate/core/format/money.dart';

/// Bốn nhóm khoản trừ phải xác nhận trước khi có số "an toàn" (BR-SAFE-09). Mã trùng với backend.
const costGroupLabels = <String, String>{
  'debt': 'trả nợ',
  'fixed': 'chi cố định',
  'irregular': 'khoản không đều',
  'saving': 'tiết kiệm',
};

/// Chi an toàn và toàn bộ cách tính (`safeSpend` của GET /me/spendable). App chỉ hiển thị, không tự tính lại.
class SafeSpendEntity {
  /// `plan` (có số), `incomplete`, `shortfall`, `no_income`.
  final String status;
  final List<String> missingGroups;
  final BigInt incomeCents;
  final BigInt debtCents;
  final BigInt fixedCents;
  final BigInt irregularCents;
  final BigInt savingCents;
  final BigInt freeCents;
  final BigInt poolCents;
  final BigInt livingSpentCents;
  final int daysInMonth;
  final int daysLeft;
  final BigInt cashCapCents;
  final int daysToIncome;

  /// `plan`, `cash` (đang bị chặn bởi số dư), `shortfall`.
  final String binding;
  final bool enoughHistory;
  final bool limitedByBudget;
  final BigInt? expectedSavingCents;
  final bool expectedSavingIsReference;
  final List<String> warnings;
  final BigInt? monthRemainingCents;

  const SafeSpendEntity({
    this.monthRemainingCents,
    required this.status,
    required this.missingGroups,
    required this.incomeCents,
    required this.debtCents,
    required this.fixedCents,
    required this.irregularCents,
    required this.savingCents,
    required this.freeCents,
    required this.poolCents,
    required this.livingSpentCents,
    required this.daysInMonth,
    required this.daysLeft,
    required this.cashCapCents,
    required this.daysToIncome,
    required this.binding,
    required this.enoughHistory,
    required this.limitedByBudget,
    required this.expectedSavingCents,
    required this.expectedSavingIsReference,
    required this.warnings,
  });

  /// Số còn thiếu khi tháng không đủ cho các khoản bắt buộc (hoặc ngân sách không đủ).
  BigInt get shortfallCents => freeCents < BigInt.zero ? -freeCents : (poolCents < BigInt.zero ? -poolCents : BigInt.zero);

  Map<String, BigInt> get deductions => {
        'debt': debtCents,
        'fixed': fixedCents,
        'irregular': irregularCents,
        'saving': savingCents,
      };

  String get missingLabel => missingGroups.map((g) => costGroupLabels[g] ?? g).join(', ');

  /// BR-SAFE-27: dòng riêng cạnh mức của ngày. Null khi server không đưa số (bản cũ) hoặc tháng đã hết tiền.
  String? get monthRemainingLine => monthRemainingCents == null || monthRemainingCents! < BigInt.zero
      ? null
      : 'Còn lại của tháng: ${formatVnd(monthRemainingCents!)}';

  String get shortfallLine => 'Tháng này thiếu ${formatVnd(shortfallCents)} cho các khoản bắt buộc và tiết kiệm';

  factory SafeSpendEntity.fromJson(Map<String, dynamic> json) => SafeSpendEntity(
        status: json['status'] as String,
        missingGroups: (json['missingGroups'] as List? ?? const []).cast<String>(),
        incomeCents: parseCents(json['incomeCents']),
        debtCents: parseCents(json['debtCents']),
        fixedCents: parseCents(json['fixedCents']),
        irregularCents: parseCents(json['irregularCents']),
        savingCents: parseCents(json['savingCents']),
        freeCents: parseCents(json['freeCents']),
        poolCents: parseCents(json['poolCents']),
        livingSpentCents: parseCents(json['livingSpentCents']),
        daysInMonth: json['daysInMonth'] as int,
        daysLeft: json['daysLeft'] as int,
        cashCapCents: parseCents(json['cashCapCents']),
        daysToIncome: json['daysToIncome'] as int,
        binding: json['binding'] as String,
        enoughHistory: json['enoughHistory'] as bool? ?? false,
        limitedByBudget: json['limitedByBudget'] as bool? ?? false,
        expectedSavingCents: json['expectedSavingCents'] == null ? null : parseCents(json['expectedSavingCents']),
        expectedSavingIsReference: json['expectedSavingIsReference'] as bool? ?? false,
        warnings: (json['warnings'] as List? ?? const []).cast<String>(),
        monthRemainingCents: json['monthRemainingCents'] == null ? null : parseCents(json['monthRemainingCents']),
      );
}

/// GET /me/cost-declarations: trạng thái từng nhóm (`unknown`, `none`, `declared`).
class CostDeclarationEntity {
  final Map<String, String> groups;
  final BigInt? savingAmountCents;

  const CostDeclarationEntity({required this.groups, required this.savingAmountCents});

  bool isConfirmed(String group) => (groups[group] ?? 'unknown') != 'unknown';

  factory CostDeclarationEntity.fromJson(Map<String, dynamic> json) => CostDeclarationEntity(
        groups: (json['groups'] as Map<String, dynamic>).map((k, v) => MapEntry(k, v as String)),
        savingAmountCents: json['savingAmountCents'] == null ? null : parseCents(json['savingAmountCents']),
      );
}
