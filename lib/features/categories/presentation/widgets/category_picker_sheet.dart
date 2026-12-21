import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:finmate/core/theme/glass/glass_colors.dart';
import 'package:finmate/core/theme/glass/glass_radius.dart';
import 'package:finmate/core/theme/glass/glass_typography.dart';
import 'package:finmate/features/categories/domain/category.dart';
import 'package:finmate/features/categories/presentation/category_colors.dart';
import 'package:finmate/features/categories/presentation/category_icons.dart';
import 'package:finmate/shared/widgets/glass/glass_card.dart';
import 'package:finmate/shared/widgets/glass/glass_text_field.dart';

/// Kết quả chọn danh mục: `categoryId == null` nghĩa là người dùng bấm mục "không chọn"/"chưa phân
/// loại", KHÁC với sheet đóng mà không chọn gì (vuốt xuống/bấm back) — trường hợp đó [show] trả về
/// `null` hẳn (không có [CategoryPickerResult] nào), để nơi gọi không vô tình xóa lựa chọn cũ.
class CategoryPickerResult {
  final String? categoryId;
  const CategoryPickerResult(this.categoryId);
}

/// Bottom sheet kính (Glass) dùng chung để chọn 1 danh mục — thay cho mỗi màn tự viết
/// `DropdownMenuItem`/`ListTile` riêng (create_transaction_bottom_sheet, draft_edit_sheet,
/// recurring_form_screen...). Luôn lọc theo [kind] khi được truyền vào, để không hiện nhầm danh mục
/// Thu nhập trong màn hình đang nhập Chi tiêu hoặc ngược lại.
class CategoryPickerSheet {
  CategoryPickerSheet._();

  /// [kind]: 'expense' | 'income' | null (không lọc). [selectedId]: id đang chọn, để đánh dấu đúng
  /// mục trong danh sách. [noSelectionLabel]: nhãn mục đầu danh sách khi [allowNoSelection] = true
  /// (ngữ cảnh khác nhau dùng nhãn khác nhau, vd "Chưa phân loại" hay "Không chọn").
  static Future<CategoryPickerResult?> show(
    BuildContext context, {
    required List<Category> categories,
    String? kind,
    String? selectedId,
    bool allowNoSelection = true,
    String noSelectionLabel = 'Không chọn',
    String title = 'Chọn danh mục',
  }) {
    final filtered = kind == null ? categories : categories.where((c) => c.kind == kind).toList();
    return showModalBottomSheet<CategoryPickerResult>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: Colors.transparent,
      builder: (_) => _CategoryPickerSheetBody(
        categories: filtered,
        selectedId: selectedId,
        allowNoSelection: allowNoSelection,
        noSelectionLabel: noSelectionLabel,
        title: title,
      ),
    );
  }
}

class _CategoryPickerSheetBody extends StatefulWidget {
  final List<Category> categories;
  final String? selectedId;
  final bool allowNoSelection;
  final String noSelectionLabel;
  final String title;

  const _CategoryPickerSheetBody({
    required this.categories,
    required this.selectedId,
    required this.allowNoSelection,
    required this.noSelectionLabel,
    required this.title,
  });

  @override
  State<_CategoryPickerSheetBody> createState() => _CategoryPickerSheetBodyState();
}

class _CategoryPickerSheetBodyState extends State<_CategoryPickerSheetBody> {
  final _search = TextEditingController();

  // Danh sách dài mới cần tìm kiếm; ít mục thì ô tìm kiếm chỉ chiếm chỗ không cần thiết.
  static const _searchThreshold = 8;

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final query = _search.text.trim().toLowerCase();
    final showSearch = widget.categories.length > _searchThreshold;
    final filtered = query.isEmpty
        ? widget.categories
        : widget.categories.where((c) => c.name.toLowerCase().contains(query)).toList();

    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
        child: SizedBox(
          width: double.infinity,
          height: MediaQuery.of(context).size.height * 0.75,
          child: GlassCard(
            level: 3,
            padding: const EdgeInsets.all(17),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Semantics(
                        header: true,
                        child: Text(widget.title, style: GlassTypography.headlineSm()),
                      ),
                    ),
                    IconButton(
                      tooltip: 'Đóng',
                      icon: Icon(LucideIcons.x, size: 20, color: GlassColors.textSecondary),
                      onPressed: () => Navigator.of(context).maybePop(),
                    ),
                  ],
                ),
                if (showSearch) ...[
                  const SizedBox(height: 4),
                  GlassTextField(
                    key: const ValueKey('category-picker-search'),
                    controller: _search,
                    hintText: 'Tìm danh mục...',
                    prefixIcon: LucideIcons.search,
                    onChanged: (_) => setState(() {}),
                  ),
                ],
                const SizedBox(height: 8),
                Expanded(
                  child: filtered.isEmpty
                      ? Center(
                          child: Text('Không tìm thấy danh mục nào.', style: GlassTypography.bodyMd()),
                        )
                      : ListView.separated(
                          itemCount: filtered.length + (widget.allowNoSelection ? 1 : 0),
                          separatorBuilder: (_, __) => Divider(height: 1, color: GlassColors.glassBorder),
                          itemBuilder: (_, index) {
                            if (widget.allowNoSelection && index == 0) {
                              return _row(
                                key: const ValueKey('category-picker-none'),
                                icon: LucideIcons.ban,
                                iconColor: GlassColors.textSecondary,
                                swatch: null,
                                label: widget.noSelectionLabel,
                                selected: widget.selectedId == null,
                                onTap: () => Navigator.of(context).pop(const CategoryPickerResult(null)),
                              );
                            }
                            final c = filtered[index - (widget.allowNoSelection ? 1 : 0)];
                            final swatch = parseHexColor(c.color);
                            return _row(
                              key: ValueKey('category-picker-option-${c.id}'),
                              icon: categoryIconFor(c.slug, c.iconName),
                              // Không dùng GlassColors.activeFg làm màu icon mặc định: ở dark mode nó trùng hệt
                              // accentSkyBlue (nguồn của nền mặc định cũ), khiến icon vô hình khi danh mục
                              // không có màu riêng (c.color == null, tức gần như mọi danh mục hệ thống).
                              iconColor: swatch ?? GlassColors.textPrimary,
                              swatch: swatch,
                              label: c.name,
                              selected: c.id == widget.selectedId,
                              onTap: () => Navigator.of(context).pop(CategoryPickerResult(c.id)),
                            );
                          },
                        ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _row({
    required Key key,
    required IconData icon,
    required Color iconColor,
    required Color? swatch,
    required String label,
    required bool selected,
    required VoidCallback onTap,
  }) {
    return Semantics(
      button: true,
      selected: selected,
      label: label,
      excludeSemantics: true,
      child: InkWell(
        key: key,
        onTap: onTap,
        borderRadius: GlassRadius.roundedInput,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 56),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 6),
            child: Row(
              children: [
                Container(
                  width: 36,
                  height: 36,
                  decoration: BoxDecoration(
                    // Khi không có màu riêng: nền trung tính (secondarySurface) thay vì activeFill ép alpha=1
                    // (vốn trùng màu accentSkyBlue với iconColor mặc định cũ, làm icon mất hẳn tương phản).
                    color: swatch == null ? GlassColors.secondarySurface : swatch.withValues(alpha: 0.18),
                    shape: BoxShape.circle,
                  ),
                  child: Icon(icon, size: 18, color: iconColor),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: GlassTypography.bodyMd(color: GlassColors.textPrimary).copyWith(fontWeight: FontWeight.w600),
                  ),
                ),
                if (selected) ...[
                  const SizedBox(width: 8),
                  Icon(LucideIcons.check, size: 18, color: GlassColors.activeFg),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}
