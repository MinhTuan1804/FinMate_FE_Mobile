import 'package:finmate/core/format/money.dart';

/// Gửi làm `parentCategoryId` khi sửa danh mục để BỎ nhóm cha (backend: Guid rỗng = bỏ; null = giữ nguyên)
const kNoParentId = '00000000-0000-0000-0000-000000000000';

/// Danh mục giao dịch (GET /categories)
class Category {
  final String id;
  final String name;
  final String slug;
  final String iconName;
  final bool isSystem;

  /// `#RRGGBB` hoặc null (app dùng màu mặc định)
  final String? color;

  /// 'expense' hoặc 'income'
  final String kind;

  /// Nhóm cha: luôn là một danh mục hệ thống
  final String? parentCategoryId;

  /// Hạn mức ngân sách GỢI Ý mỗi tháng (đồng); chỉ để hiển thị, không phải ngân sách
  final BigInt? suggestedBudgetCents;
  final bool isFavorite;

  /// Người dùng đã ẩn danh mục hệ thống này (chỉ có khi tải kèm danh mục đã ẩn)
  final bool isHidden;

  const Category({
    required this.id,
    required this.name,
    required this.slug,
    this.iconName = '',
    this.isSystem = true,
    this.color,
    this.kind = 'expense',
    this.parentCategoryId,
    this.suggestedBudgetCents,
    this.isFavorite = false,
    this.isHidden = false,
  });

  factory Category.fromJson(Map<String, dynamic> json) => Category(
        id: json['id'] as String,
        name: json['name'] as String? ?? '',
        slug: json['slug'] as String? ?? '',
        iconName: json['iconName'] as String? ?? '',
        isSystem: json['isSystem'] as bool? ?? true,
        color: json['color'] as String?,
        kind: json['kind'] as String? ?? 'expense',
        parentCategoryId: json['parentCategoryId'] as String?,
        suggestedBudgetCents: json['suggestedBudgetCents'] == null ? null : parseCents(json['suggestedBudgetCents']),
        isFavorite: json['isFavorite'] as bool? ?? false,
        isHidden: json['isHidden'] as bool? ?? false,
      );
}

/// Một màu trong bảng màu danh mục (cấu hình hệ thống, admin đổi được)
class CategoryColorOption {
  final String key;
  final String hex;
  final String name;

  const CategoryColorOption({required this.key, required this.hex, required this.name});

  factory CategoryColorOption.fromJson(Map<String, dynamic> json) => CategoryColorOption(
        key: json['key'] as String? ?? '',
        hex: json['hex'] as String? ?? '',
        name: json['name'] as String? ?? '',
      );
}

/// GET /categories/options: bảng màu cho màn thêm/sửa danh mục
class CategoryOptions {
  final List<CategoryColorOption> palette;

  const CategoryOptions(this.palette);

  factory CategoryOptions.fromJson(Map<String, dynamic> json) => CategoryOptions([
        for (final e in (json['palette'] as List? ?? const [])) CategoryColorOption.fromJson(e as Map<String, dynamic>),
      ]);

  /// Dùng khi chưa tải được từ server (mất mạng, server cũ): trùng bảng màu mặc định của backend
  static const fallback = CategoryOptions([
    CategoryColorOption(key: 'coral', hex: '#F4A5A5', name: 'Hồng san hô'),
    CategoryColorOption(key: 'honey', hex: '#F0C8A0', name: 'Cam mật ong'),
    CategoryColorOption(key: 'sky', hex: '#8FB3E0', name: 'Xanh trời'),
    CategoryColorOption(key: 'blush', hex: '#E5AFC4', name: 'Hồng phấn'),
    CategoryColorOption(key: 'mint', hex: '#8EDDB4', name: 'Xanh bạc hà'),
    CategoryColorOption(key: 'lavender', hex: '#D5CBF5', name: 'Tím oải hương'),
    CategoryColorOption(key: 'navy', hex: '#4B5F8F', name: 'Xanh navy'),
    CategoryColorOption(key: 'butter', hex: '#F5E27E', name: 'Vàng bơ'),
  ]);
}

/// Danh mục để chọn khi ghi giao dịch/khoản định kỳ: chỉ loại [kind] ('expense' hoặc 'income'), nhóm cha rồi các mục con ngay dưới
/// (depth 1). Vay/mượn (`loan`) dùng cho cả thu lẫn chi; [keepId] (danh mục đang được chọn) luôn có mặt để không mất giá trị khi sửa.
List<({Category category, int depth})> categoriesForKind(List<Category> all, String kind, {String? keepId}) {
  bool fits(Category c) => c.kind == kind || c.slug == 'loan' || c.id == keepId;
  final items = all.where(fits).toList();
  final ids = {for (final c in items) c.id};
  final roots = items.where((c) => c.parentCategoryId == null || !ids.contains(c.parentCategoryId));
  return [
    for (final r in roots) ...[
      (category: r, depth: 0),
      for (final c in items.where((c) => c.parentCategoryId == r.id)) (category: c, depth: 1),
    ],
  ];
}

/// Giữ [id] khi danh mục đó dùng được cho loại [kind] (cùng loại hoặc Vay/mượn), không thì null: gọi khi người dùng đổi thu ↔ chi.
String? categoryIdIfKind(List<Category> all, String? id, String kind) {
  final c = all.where((c) => c.id == id).firstOrNull;
  return c != null && (c.kind == kind || c.slug == 'loan') ? id : null;
}
