import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:finmate/core/format/money.dart';
import 'package:finmate/core/network/api_exceptions.dart';
import 'package:finmate/shared/widgets/glass/glass_error_snackbar.dart';
import 'package:finmate/core/theme/app_colors.dart';
import 'package:finmate/core/theme/app_spacing.dart';
import 'package:finmate/core/theme/app_typography.dart';
import 'package:finmate/core/widgets/glass/liquid_glass.dart';
import 'package:finmate/features/categories/domain/category.dart';
import 'package:finmate/features/categories/presentation/categories_provider.dart';
import 'package:finmate/features/categories/presentation/category_colors.dart';
import 'package:finmate/features/categories/presentation/category_icons.dart';
import 'package:finmate/features/planning/presentation/controllers/planning_controller.dart';

enum _Tab { all, custom }

/// Màn H12: Danh mục thu & chi (theo Figma). Danh sách thật từ API, gom thành "Danh mục hệ thống" và "Danh mục của bạn";
/// hạn mức hiển thị là hạn mức ngân sách tháng thật của danh mục (nếu đã đặt). Chỉ danh mục tự tạo sửa/xóa được.
/// Tab Chi tiêu/Thu nhập và nhóm cha trong Figma chưa có ở BE nên thay bằng tab Tất cả/Tự tạo.
class CategoryManagementScreen extends ConsumerStatefulWidget {
  const CategoryManagementScreen({super.key});

  @override
  ConsumerState<CategoryManagementScreen> createState() => _CategoryManagementScreenState();
}

class _CategoryManagementScreenState extends ConsumerState<CategoryManagementScreen> {
  _Tab _tab = _Tab.all;
  String _query = '';
  String _kind = 'expense';

  void _openForm([Category? editing]) => context.push('/profile/categories/form', extra: editing);

  /// Danh mục hệ thống dùng chung nên không sửa tên/biểu tượng; chỉ đặt hạn mức tháng riêng của người dùng (ngân sách theo danh mục).
  /// Ẩn/hiện danh mục hệ thống chỉ cho riêng người dùng này (giao dịch cũ giữ nguyên danh mục).
  Future<void> _setHidden(Category c, bool hidden) async {
    final messenger = ScaffoldMessenger.of(context);
    try {
      await ref.read(categoriesControllerProvider).setHidden(c.id, hidden: hidden);
    } catch (e) {
      showAppErrorSnackBar(messenger, e);
    }
  }

  Future<void> _confirmDelete(Category c) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (dialog) => AlertDialog(
        title: Text('Xóa "${c.name}"?'),
        content: const Text('Danh mục sẽ bị xóa. Hành động này không thể hoàn tác.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(dialog, false), child: const Text('Giữ lại')),
          TextButton(
            key: const ValueKey('confirm-delete-category'),
            onPressed: () => Navigator.pop(dialog, true),
            style: TextButton.styleFrom(foregroundColor: AppColors.dangerFg),
            child: const Text('Xóa'),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    final messenger = ScaffoldMessenger.of(context);
    try {
      await ref.read(categoriesControllerProvider).delete(c.id);
      messenger.showSnackBar(const SnackBar(content: Text('Đã xóa danh mục.')));
    } catch (e) {
      showAppErrorSnackBar(messenger, e);
    }
  }

  Future<void> _editLimit(Category c, BigInt? current) async {
    final messenger = ScaffoldMessenger.of(context);
    final limit = await showDialog<BigInt>(context: context, builder: (_) => _LimitDialog(name: c.name, current: current));
    if (limit == null) return;
    try {
      await ref.read(planningControllerProvider.notifier).createOrUpdateBudget(categoryId: c.id, limitAmountCents: limit);
    } catch (e) {
      showAppErrorSnackBar(messenger, e);
    }
  }

  @override
  Widget build(BuildContext context) {
    final async = ref.watch(allCategoriesProvider);
    final planning = ref.watch(planningControllerProvider).valueOrNull;
    final budgets = planning?.categoryBudgets ?? const [];
    final limits = {for (final b in budgets) if (b.categoryId != null) b.categoryId!: b.limitAmountCents};
    final overallLimit = planning?.overallBudget?.limitAmountCents;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Danh mục thu & chi'),
        centerTitle: true,
        leading: Padding(
          padding: const EdgeInsets.all(8),
          child: LiquidGlassIconButton(icon: LucideIcons.arrowLeft, size: 40, tooltip: 'Quay lại', onPressed: () => context.pop()),
        ),
        actions: [
          IconButton(key: const ValueKey('add-category-top'), tooltip: 'Thêm danh mục', icon: const Icon(LucideIcons.plus), onPressed: _openForm),
        ],
      ),
      body: AmbientGlassBackground(
        child: RefreshIndicator(
          onRefresh: () async => ref.refresh(allCategoriesProvider.future),
          child: async.when(
            loading: () => const Center(child: CircularProgressIndicator()),
            error: (e, _) => ListView(
              padding: const EdgeInsets.all(AppSpacing.xxl),
              children: [
                const SizedBox(height: AppSpacing.xxl),
                Text(errorMessage(e), textAlign: TextAlign.center, style: AppTypography.body(context)),
                const SizedBox(height: AppSpacing.lg),
                Center(child: OutlinedButton(onPressed: () => ref.invalidate(allCategoriesProvider), child: const Text('Thử lại'))),
              ],
            ),
            data: (categories) => _content(context, categories, limits, overallLimit),
          ),
        ),
      ),
    );
  }

  Widget _content(BuildContext context, List<Category> everything, Map<String, BigInt> limits, BigInt? overallLimit) {
    final all = everything.where((c) => !c.isHidden && c.kind == _kind).toList();
    final custom = all.where((c) => !c.isSystem).toList();
    final q = _query.trim().toLowerCase();
    bool match(Category c) => q.isEmpty || c.name.toLowerCase().contains(q);
    final system = _tab == _Tab.custom ? <Category>[] : all.where((c) => c.isSystem && match(c)).toList();
    final mine = custom.where(match).toList();
    final hidden = _tab == _Tab.custom ? <Category>[] : everything.where((c) => c.isHidden && c.kind == _kind && match(c)).toList();

    return ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
      children: [
        if (overallLimit != null) ...[
          _overallBudgetSummary(context, overallLimit, limits),
          const SizedBox(height: 12),
        ],
        Container(
          padding: const EdgeInsets.all(4),
          decoration: BoxDecoration(color: AppColors.inset(context, 0.5), borderRadius: AppSpacing.roundedPill),
          child: Row(
            children: [
              _tabButton('Tất cả (${all.length})', _Tab.all),
              _tabButton('Tự tạo (${custom.length})', _Tab.custom),
            ],
          ),
        ),
        const SizedBox(height: 12),
        TextField(
          key: const ValueKey('category-search'),
          onChanged: (v) => setState(() => _query = v),
          decoration: InputDecoration(
            hintText: 'Tìm kiếm danh mục...',
            prefixIcon: const Icon(LucideIcons.search, size: 16),
            filled: true,
            fillColor: AppColors.inset(context, 0.55),
            contentPadding: const EdgeInsets.symmetric(vertical: 12),
            border: OutlineInputBorder(borderRadius: AppSpacing.roundedPill, borderSide: BorderSide(color: AppColors.insetBorder(context))),
            enabledBorder: OutlineInputBorder(borderRadius: AppSpacing.roundedPill, borderSide: BorderSide(color: AppColors.insetBorder(context))),
          ),
        ),
        if (system.isEmpty && mine.isEmpty && hidden.isEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 40),
            child: Text(
              all.isEmpty ? 'Chưa có danh mục nào.' : (_tab == _Tab.custom && q.isEmpty ? 'Bạn chưa tạo danh mục nào. Bấm "Thêm danh mục mới" để tạo.' : 'Không tìm thấy danh mục phù hợp.'),
              textAlign: TextAlign.center,
              style: AppTypography.body(context),
            ),
          ),
        // Bộ chọn Chi tiêu / Thu nhập nằm dưới tiêu đề nhóm đầu tiên (ưu tiên "Danh mục hệ thống"), lọc cả ba nhóm.
        if (mine.isNotEmpty) ..._group(context, 'Danh mục của bạn', mine, limits, showKind: system.isEmpty),
        if (system.isNotEmpty) ..._group(context, 'Danh mục hệ thống', system, limits, showKind: true),
        if (hidden.isNotEmpty) ..._group(context, 'Đã ẩn', hidden, limits, showKind: system.isEmpty && mine.isEmpty),
        const SizedBox(height: 20),
        LiquidGlassPillButton(
          key: const ValueKey('add-category-bottom'),
          label: 'Thêm danh mục mới',
          icon: LucideIcons.plus,
          isFullWidth: true,
          onPressed: _openForm,
        ),
      ],
    );
  }

  /// Tổng ngân sách tháng (planningControllerProvider.overallBudget) và tổng đã phân bổ cho các
  /// danh mục — cùng nguồn budgets_screen.dart dùng — để không sửa hạn mức từng danh mục mà không
  /// biết còn bao nhiêu trong tổng.
  Widget _overallBudgetSummary(BuildContext context, BigInt overallLimit, Map<String, BigInt> limits) {
    final allocated = limits.values.fold(BigInt.zero, (sum, v) => sum + v);
    final remaining = overallLimit - allocated;
    return LiquidGlassCard(
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text('TỔNG NGÂN SÁCH THÁNG', style: AppTypography.sectionLabel(context)),
              Text(formatVnd(overallLimit), style: AppTypography.body(context).copyWith(fontWeight: FontWeight.w700)),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            remaining >= BigInt.zero
                ? 'Đã đặt hạn mức cho danh mục: ${formatVnd(allocated)} · Còn lại để phân bổ: ${formatVnd(remaining)}'
                : 'Đã đặt hạn mức cho danh mục: ${formatVnd(allocated)} · Vượt tổng ngân sách: ${formatVnd(-remaining)}',
            style: AppTypography.caption(context).copyWith(fontSize: 12),
          ),
        ],
      ),
    );
  }

  /// Cha đứng trước, con của nó ngay sau (thụt vào). Con mà cha không có trong danh sách (đang tìm kiếm / cha bị ẩn) vẫn hiện, đứng riêng.
  static List<Category> _treeOrder(List<Category> items) {
    final ids = {for (final c in items) c.id};
    final roots = items.where((c) => c.parentCategoryId == null || !ids.contains(c.parentCategoryId)).toList();
    return [
      for (final root in roots) ...[
        root,
        ...items.where((c) => c.parentCategoryId == root.id),
      ],
    ];
  }

  List<Widget> _group(BuildContext context, String title, List<Category> unordered, Map<String, BigInt> limits, {bool showKind = false}) {
    final items = _treeOrder(unordered);
    final ids = {for (final c in items) c.id};
    final childCount = <String, int>{};
    for (final c in items) {
      final pid = c.parentCategoryId;
      if (pid != null && ids.contains(pid)) childCount[pid] = (childCount[pid] ?? 0) + 1;
    }
    final searching = _query.trim().isNotEmpty;
    bool isChild(Category c) => c.parentCategoryId != null && ids.contains(c.parentCategoryId);
    final divider = Divider(height: 1, color: AppColors.textMuted(context).withValues(alpha: 0.18));
    Widget rowOf(Category c, {bool collapsed = false, VoidCallback? onToggle}) {
      final row = _row(context, c, limits[c.id], isChild: isChild(c), childCount: childCount[c.id] ?? 0, collapsed: collapsed, onToggle: onToggle);
      if (c.isSystem) return row;
      return Dismissible(
        key: ValueKey('dismiss-${c.id}'),
        direction: DismissDirection.endToStart,
        background: Container(
          color: AppColors.danger, // nền có icon trắng: dùng đỏ đậm, không phải đỏ sáng dành cho chữ
          alignment: Alignment.centerRight,
          padding: const EdgeInsets.only(right: 20),
          child: const Icon(LucideIcons.trash2, color: Colors.white),
        ),
        // Xóa xong danh sách tự tải lại nên luôn trả false, tránh Dismissible tự gỡ dòng trước khi server xác nhận.
        confirmDismiss: (_) async {
          await _confirmDelete(c);
          return false;
        },
        child: row,
      );
    }

    // Mỗi danh mục cha cùng các con là một khối tự giữ trạng thái thu gọn: bấm chỉ dựng lại khối đó (không dựng lại cả màn).
    final blocks = <Widget>[];
    for (var i = 0; i < items.length;) {
      final root = items[i++];
      final kids = <Category>[];
      while (i < items.length && isChild(items[i]) && items[i].parentCategoryId == root.id) {
        kids.add(items[i++]);
      }
      final first = blocks.isEmpty;
      blocks.add(_CollapsibleBlock(
        key: ValueKey('block-${root.id}'),
        parentBuilder: (collapsed, toggle) => Column(children: [
          if (!first) divider,
          rowOf(root, collapsed: collapsed, onToggle: kids.isEmpty || searching ? null : toggle),
        ]),
        forceOpen: searching,
        children: [for (final k in kids) Column(children: [divider, rowOf(k)])],
      ));
    }
    return [
      Padding(
        padding: const EdgeInsets.fromLTRB(4, 20, 4, 10),
        child: Row(
          children: [
            Expanded(child: Text(title, style: AppTypography.h2(context).copyWith(fontSize: 18, fontWeight: FontWeight.w700))),
            Text('${items.length} DANH MỤC', style: AppTypography.sectionLabel(context)),
          ],
        ),
      ),
      if (showKind)
        Padding(
          padding: const EdgeInsets.only(bottom: 10),
          child: SegmentedButton<String>(
            key: const ValueKey('category-kind'),
            segments: const [
              ButtonSegment(value: 'expense', label: Text('Chi tiêu')),
              ButtonSegment(value: 'income', label: Text('Thu nhập')),
            ],
            selected: {_kind},
            onSelectionChanged: (v) => setState(() => _kind = v.first),
          ),
        ),
      LiquidGlassCard(padding: EdgeInsets.zero, child: Column(children: blocks)),
    ];
  }

  Widget _row(BuildContext context, Category c, BigInt? limit, {bool isChild = false, int childCount = 0, bool collapsed = false, VoidCallback? onToggle}) {
    final editable = !c.isSystem;
    final limitText = limit != null
        ? 'Hạn mức: ${formatVnd(limit)}/tháng'
        // Hạn mức thật (ngân sách) ưu tiên; chưa có thì hiện hạn mức GỢI Ý người dùng đã nhập lúc tạo danh mục.
        : (c.suggestedBudgetCents == null ? null : 'Hạn mức gợi ý: ${formatVnd(c.suggestedBudgetCents!)}/tháng');
    final sub = [if (childCount > 0) '$childCount danh mục con', if (limitText != null) limitText].join(' · ');
    final tile = InkWell(
      key: ValueKey('category-${c.id}'),
      onTap: editable ? () => _openForm(c) : (c.isHidden ? null : () => _editLimit(c, limit)),
      child: Padding(
        padding: EdgeInsets.fromLTRB(isChild ? 12 : 14, isChild ? 8 : 12, 14, isChild ? 8 : 12),
        child: Row(
          children: [
            Container(
              width: isChild ? 36 : 44,
              height: isChild ? 36 : 44,
              decoration: BoxDecoration(color: (parseHexColor(c.color) ?? AppColors.secondary).withValues(alpha: parseHexColor(c.color) == null ? 0.18 : 0.35), borderRadius: BorderRadius.circular(12)),
              child: Icon(categoryIconFor(c.slug, c.iconName), size: isChild ? 17 : 20, color: parseHexColor(c.color) == null ? AppColors.slateOn(context) : AppColors.textPrimary(context)),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(c.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: AppTypography.body(context).copyWith(fontWeight: isChild ? FontWeight.w500 : FontWeight.w700, fontSize: isChild ? 14 : 15)),
                  if (sub.isNotEmpty) ...[
                    const SizedBox(height: 2),
                    Text(sub, style: AppTypography.caption(context).copyWith(fontSize: 12)),
                  ],
                ],
              ),
            ),
            Icon(editable ? LucideIcons.chevronRight : LucideIcons.pencil, size: 18, color: AppColors.textMuted(context)),
            // "Khác" là chỗ rơi cuối của phân loại nên không ẩn được.
            if (!editable && (c.isHidden || c.slug != 'other'))
              IconButton(
                key: ValueKey('${c.isHidden ? 'show' : 'hide'}-category-${c.id}'),
                tooltip: c.isHidden ? 'Hiện lại' : 'Ẩn danh mục này',
                visualDensity: VisualDensity.compact,
                icon: Icon(c.isHidden ? LucideIcons.eye : LucideIcons.eyeOff, size: 18, color: AppColors.textMuted(context)),
                onPressed: () => _setHidden(c, !c.isHidden),
              ),
            if (onToggle != null)
              IconButton(
                key: ValueKey('toggle-category-${c.id}'),
                tooltip: collapsed ? 'Mở danh mục con' : 'Thu gọn danh mục con',
                visualDensity: VisualDensity.compact,
                icon: Icon(collapsed ? LucideIcons.chevronDown : LucideIcons.chevronUp, size: 20, color: AppColors.textPrimary(context)),
                onPressed: onToggle,
              ),
          ],
        ),
      ),
    );
    if (!isChild) return tile;
    // Danh mục con: thụt vào, có vạch dọc nối với cha và nền nhạt hơn để phân biệt với cha.
    return Container(
      margin: const EdgeInsets.only(left: 30),
      decoration: BoxDecoration(
        color: AppColors.inset(context, 0.25),
        border: Border(left: BorderSide(color: AppColors.textMuted(context).withValues(alpha: 0.45), width: 2)),
      ),
      child: tile,
    );
  }

  Widget _tabButton(String label, _Tab tab) {
    final selected = _tab == tab;
    return Expanded(
      child: Semantics(
        button: true,
        selected: selected,
        child: GestureDetector(
          onTap: () => setState(() => _tab = tab),
          child: Container(
            padding: const EdgeInsets.symmetric(vertical: 10),
            decoration: BoxDecoration(color: selected ? AppColors.activeFill(context) : Colors.transparent, borderRadius: AppSpacing.roundedPill),
            child: Text(
              label,
              textAlign: TextAlign.center,
              style: TextStyle(color: selected ? AppColors.activeFg(context) : AppColors.textPrimary(context), fontWeight: selected ? FontWeight.w700 : FontWeight.w500, fontSize: 13),
            ),
          ),
        ),
      ),
    );
  }
}

class _LimitDialog extends StatefulWidget {
  final String name;
  final BigInt? current;
  const _LimitDialog({required this.name, required this.current});

  @override
  State<_LimitDialog> createState() => _LimitDialogState();
}

class _LimitDialogState extends State<_LimitDialog> {
  late final _amount = TextEditingController(text: widget.current == null ? '' : formatAmountDigits(widget.current!));
  String? _error;

  @override
  void dispose() {
    _amount.dispose();
    super.dispose();
  }

  void _submit() {
    final value = parseAmountInput(_amount.text);
    if (value == null) {
      setState(() => _error = 'Nhập số tiền lớn hơn 0');
    } else {
      Navigator.pop(context, value);
    }
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
        title: Text('Hạn mức "${widget.name}"'),
        content: TextField(
          key: const ValueKey('category-limit-input'),
          controller: _amount,
          keyboardType: TextInputType.number,
          inputFormatters: [ThousandsSeparatorInputFormatter()],
          autofocus: true,
          decoration: InputDecoration(labelText: 'Hạn mức mỗi tháng (VNĐ)', errorText: _error),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: const Text('Hủy')),
          ElevatedButton(key: const ValueKey('category-limit-save'), onPressed: _submit, child: const Text('Lưu')),
        ],
      );
}

/// Một danh mục cha + các con; con trượt gọn/mở bằng AnimatedSize. Đang tìm kiếm ([forceOpen]) thì luôn mở.
class _CollapsibleBlock extends StatefulWidget {
  const _CollapsibleBlock({super.key, required this.parentBuilder, required this.children, required this.forceOpen});

  final Widget Function(bool collapsed, VoidCallback toggle) parentBuilder;
  final List<Widget> children;
  final bool forceOpen;

  @override
  State<_CollapsibleBlock> createState() => _CollapsibleBlockState();
}

class _CollapsibleBlockState extends State<_CollapsibleBlock> {
  bool _collapsed = false;

  @override
  Widget build(BuildContext context) {
    final collapsed = _collapsed && !widget.forceOpen;
    return Column(
      children: [
        widget.parentBuilder(collapsed, () => setState(() => _collapsed = !_collapsed)),
        if (widget.children.isNotEmpty)
          ClipRect(
            child: AnimatedSize(
              duration: const Duration(milliseconds: 180),
              curve: Curves.easeOut,
              alignment: Alignment.topCenter,
              child: collapsed ? const SizedBox(width: double.infinity) : Column(children: widget.children),
            ),
          ),
      ],
    );
  }
}
