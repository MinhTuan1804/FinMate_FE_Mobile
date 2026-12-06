import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:finmate/core/theme/glass/glass_colors.dart';
import 'package:finmate/core/theme/glass/glass_typography.dart';
import 'package:finmate/features/categories/domain/category.dart';
import 'package:finmate/features/categories/presentation/category_icons.dart';

/// Bảng chọn danh mục theo loại [kind] ('expense' | 'income'): mỗi nhóm cha là một khối có biểu tượng, các mục con là chip bên dưới.
/// Trả `(id,)`; id null = bỏ chọn; null = đóng mà không chọn gì.
Future<(String?,)?> showCategoryPickerSheet(
  BuildContext context, {
  required List<Category> all,
  required String kind,
  String? selectedId,
}) {
  final rows = categoriesForKind(all, kind, keepId: selectedId);
  final groups = <({Category parent, List<Category> children})>[];
  for (final r in rows) {
    if (r.depth == 0) {
      groups.add((parent: r.category, children: <Category>[]));
    } else {
      groups.last.children.add(r.category);
    }
  }
  return showModalBottomSheet<(String?,)>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    builder: (ctx) => _Sheet(groups: groups, kind: kind, selectedId: selectedId),
  );
}

class _Sheet extends StatelessWidget {
  final List<({Category parent, List<Category> children})> groups;
  final String kind;
  final String? selectedId;
  const _Sheet({required this.groups, required this.kind, required this.selectedId});

  @override
  Widget build(BuildContext context) {
    final income = kind == 'income';
    final accent = income ? GlassColors.success : GlassColors.danger;
    return Container(
      constraints: BoxConstraints(maxHeight: MediaQuery.of(context).size.height * 0.82),
      decoration: BoxDecoration(
        color: GlassColors.canvasEnd,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
      ),
      child: SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Center(
              child: Container(
                margin: const EdgeInsets.only(top: 10, bottom: 6),
                width: 40,
                height: 4,
                decoration: BoxDecoration(color: GlassColors.textMuted.withValues(alpha: 0.4), borderRadius: BorderRadius.circular(2)),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 8, 20, 12),
              child: Row(
                children: [
                  Expanded(child: Text('Chọn danh mục', style: GlassTypography.headlineSm(color: GlassColors.textPrimary))),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                    decoration: BoxDecoration(color: accent.withValues(alpha: 0.14), borderRadius: BorderRadius.circular(20)),
                    child: Text(income ? 'Thu nhập' : 'Chi tiêu', style: TextStyle(color: accent, fontWeight: FontWeight.w700, fontSize: 13)),
                  ),
                ],
              ),
            ),
            Flexible(
              child: ListView(
                shrinkWrap: true,
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                children: [
                  _clearTile(context),
                  for (final g in groups) _group(context, g, accent),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _clearTile(BuildContext context) => Padding(
        padding: const EdgeInsets.only(bottom: 10),
        child: InkWell(
          borderRadius: BorderRadius.circular(16),
          onTap: () => Navigator.pop(context, (null,)),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
            decoration: _boxDecoration(selectedId == null),
            child: Row(
              children: [
                Icon(LucideIcons.circleOff, size: 20, color: GlassColors.textMuted),
                const SizedBox(width: 12),
                Expanded(child: Text('Không chọn danh mục', style: GlassTypography.bodyLg(color: GlassColors.textSecondary))),
                if (selectedId == null) Icon(LucideIcons.check, size: 18, color: GlassColors.ink),
              ],
            ),
          ),
        ),
      );

  BoxDecoration _boxDecoration(bool selected) => BoxDecoration(
        color: selected ? GlassColors.activeFill : GlassColors.fieldFill,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: selected ? GlassColors.activeBorder : GlassColors.fieldBorder),
      );

  Widget _group(BuildContext context, ({Category parent, List<Category> children}) g, Color accent) {
    final p = g.parent;
    final selected = p.id == selectedId;
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Container(
        decoration: _boxDecoration(selected),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            InkWell(
              borderRadius: BorderRadius.circular(16),
              onTap: () => Navigator.pop(context, (p.id,)),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
                child: Row(
                  children: [
                    Container(
                      width: 36,
                      height: 36,
                      decoration: BoxDecoration(color: accent.withValues(alpha: 0.14), shape: BoxShape.circle),
                      child: Icon(categoryIcon(p.slug), size: 18, color: accent),
                    ),
                    const SizedBox(width: 12),
                    Expanded(child: Text(p.name, style: GlassTypography.bodyLg(color: GlassColors.textPrimary).copyWith(fontWeight: FontWeight.w700))),
                    if (selected) Icon(LucideIcons.check, size: 18, color: GlassColors.ink),
                  ],
                ),
              ),
            ),
            if (g.children.isNotEmpty)
              Padding(
                padding: const EdgeInsets.fromLTRB(14, 0, 14, 14),
                child: Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (final c in g.children)
                      ChoiceChip(
                        label: Text(c.name),
                        avatar: Icon(categoryIcon(c.slug), size: 16),
                        selected: c.id == selectedId,
                        showCheckmark: false,
                        onSelected: (_) => Navigator.pop(context, (c.id,)),
                      ),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }
}
