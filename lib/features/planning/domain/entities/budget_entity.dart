import 'package:flutter/material.dart';
import 'package:finmate/core/format/money.dart';
import 'package:finmate/core/theme/app_colors.dart';

/// Ngưỡng cảnh báo (phần trăm). Chỉ dùng [fallbackThresholds] khi chưa tải được ngưỡng thật.
typedef BudgetThresholds = ({int t1, int t2});

const BudgetThresholds fallbackThresholds = (t1: 70, t2: 90);

enum BudgetStatusLevel {
  safe, // < T1
  warning, // T1 .. < T2
  danger, // >= T2
}

/// Ngân sách tháng: categoryId == null là ngân sách tổng, ngược lại là ngân sách của một danh mục
class BudgetEntity {
  final String id;
  final String? categoryId;
  final String category;
  final BigInt limitAmountCents;
  final BigInt spentAmountCents;
  final int month;
  final int year;

  const BudgetEntity({
    required this.id,
    this.categoryId,
    required this.category,
    required this.limitAmountCents,
    required this.spentAmountCents,
    required this.month,
    required this.year,
  });

  /// Đọc từ GET /budgets (totalBudget hoặc một phần tử của categoryBudgets)
  factory BudgetEntity.fromJson(Map<String, dynamic> json, {required int month, required int year}) {
    return BudgetEntity(
      id: (json['budgetId'] ?? json['id']) as String,
      categoryId: json['categoryId'] as String?,
      category: json['categoryName'] as String? ?? 'Tổng thể',
      limitAmountCents: parseCents(json['limitCents']),
      spentAmountCents: parseCents(json['spentCents']),
      month: month,
      year: year,
    );
  }

  bool get isTotal => categoryId == null;

  /// Tỷ lệ phần trăm chi tiêu hiện tại
  double get spendingPercentage {
    if (limitAmountCents <= BigInt.zero) return 0.0;
    final percentage = (spentAmountCents.toInt() / limitAmountCents.toInt()) * 100.0;
    return double.parse(percentage.toStringAsFixed(1));
  }

  /// Số tiền còn lại trong ngân sách
  BigInt get remainingAmountCents {
    final remaining = limitAmountCents - spentAmountCents;
    return remaining > BigInt.zero ? remaining : BigInt.zero;
  }

  /// Đã chi tiêu vượt quá ngân sách
  bool get isOverspent => spentAmountCents > limitAmountCents;

  /// Mức của ngân sách theo ngưỡng T1/T2 đang áp cho người dùng (phương pháp → cá nhân → hệ thống, do server quyết)
  BudgetStatusLevel levelFor(BudgetThresholds thresholds) {
    if (spendingPercentage >= thresholds.t2) return BudgetStatusLevel.danger;
    if (spendingPercentage >= thresholds.t1) return BudgetStatusLevel.warning;
    return BudgetStatusLevel.safe;
  }

  /// Màu của đồng hồ đo ngân sách theo cùng ngưỡng với [levelFor]
  Color colorFor(BudgetThresholds thresholds) => switch (levelFor(thresholds)) {
        BudgetStatusLevel.danger => AppColors.dangerFg,
        BudgetStatusLevel.warning => AppColors.warningFg,
        BudgetStatusLevel.safe => AppColors.safeFg,
      };

  /// Gợi ý giới hạn chi tiêu an toàn hàng ngày (BR-50): còn lại / số ngày còn lại
  BigInt dailySafeSpendingLimit({required int daysRemaining}) {
    if (daysRemaining <= 0 || limitAmountCents <= spentAmountCents) return BigInt.zero;
    return (limitAmountCents - spentAmountCents) ~/ BigInt.from(daysRemaining);
  }

  String get formattedLimit => formatVnd(limitAmountCents);
  String get formattedSpent => formatVnd(spentAmountCents);
  String get formattedRemaining => formatVnd(remainingAmountCents);
}
