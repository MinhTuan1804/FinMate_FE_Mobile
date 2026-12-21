import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:finmate/core/network/api_exceptions.dart';
import 'package:finmate/core/theme/glass/glass_colors.dart';
import 'package:finmate/core/theme/glass/glass_radius.dart';
import 'package:finmate/core/theme/glass/glass_typography.dart';
import 'package:finmate/features/assistant/data/agent_memory_repository.dart';
import 'package:finmate/features/assistant/domain/agent_memory.dart';
import 'package:finmate/core/widgets/async_action_builder.dart';
import 'package:finmate/shared/widgets/glass/glass_background.dart';
import 'package:finmate/shared/widgets/glass/glass_card.dart';
import 'package:finmate/shared/widgets/glass/glass_dialog.dart';
import 'package:finmate/shared/widgets/glass/glass_text_field.dart';

/// Màu nhãn của từng sở thích theo Figma E3 (nền nhãn, chữ nhãn, chấm), lấy từ các tông GlassColors.
typedef _PillStyle = ({Color bg, Color fg, Color dot});

_PillStyle _pillStyleFor(String key) => switch (key) {
  'preferred_method' => (
    bg: GlassColors.accentSkyBlue.withValues(alpha: 0.18),
    fg: GlassColors.slateAnchor,
    dot: GlassColors.accentSkyBlue,
  ),
  'eating_out_weekends' => (
    bg: GlassColors.accentDustyRose.withValues(alpha: 0.22),
    fg: GlassColors.accentDustyRose,
    dot: GlassColors.accentDustyRose,
  ),
  'notification_quiet_hours' => (
    bg: GlassColors.accentSkyBlue.withValues(alpha: 0.28),
    fg: GlassColors.slateAnchor,
    dot: GlassColors.accentSkyBlue,
  ),
  _ => (
    bg: GlassColors.glassFill,
    fg: GlassColors.textSecondary,
    dot: GlassColors.textMuted,
  ),
};

/// Màn E3: Bộ nhớ AI (khớp Figma). BE chỉ cho đặt 4 sở thích ([agentMemorySlots]); người dùng xem, sửa, xóa từng mục hoặc xóa hết.
/// Ô tìm kiếm lọc trên 4 sở thích; chip Tất cả/Đã đặt/Chưa đặt thay cho tab Thu nhập/Chi tiêu/Quy tắc vì BE chưa phân loại.
/// Nguồn ghi nhớ trong Figma được thay bằng ngày cập nhật thật; độ tin cậy chưa có dữ liệu nên không hiển thị.
class AiMemoryScreen extends ConsumerStatefulWidget {
  const AiMemoryScreen({super.key});

  @override
  ConsumerState<AiMemoryScreen> createState() => _AiMemoryScreenState();
}

enum _Filter { all, set, unset }

class _AiMemoryScreenState extends ConsumerState<AiMemoryScreen> {
  String _query = '';
  _Filter _filter = _Filter.all;

  /// Khớp ô tìm kiếm (theo tên hoặc nội dung, không phân biệt hoa thường) và chip lọc đang chọn.
  bool _matches(String title, AgentMemoryEntry? entry) {
    final q = _query.trim().toLowerCase();
    if (q.isNotEmpty &&
        !title.toLowerCase().contains(q) &&
        !(entry?.value.toLowerCase().contains(q) ?? false)) {
      return false;
    }
    return switch (_filter) {
      _Filter.all => true,
      _Filter.set => entry != null,
      _Filter.unset => entry == null,
    };
  }

  void _toast(BuildContext context, String message) =>
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(message), behavior: SnackBarBehavior.floating),
      );

  Future<void> _edit(
    BuildContext context,
    WidgetRef ref,
    AgentMemorySlot slot,
    String? current,
  ) async {
    final value = await showDialog<String>(
      context: context,
      builder: (_) => _EditDialog(slot: slot, initial: current ?? ''),
    );
    if (value == null || !context.mounted) return;
    try {
      await ref.read(agentMemoryRepositoryProvider).put(slot.key, value);
      ref.invalidate(agentMemoryProvider);
      if (context.mounted) _toast(context, 'Đã lưu ghi nhớ.');
    } on Object catch (e) {
      if (context.mounted) _toast(context, errorMessage(e));
    }
  }

  /// "Thêm ghi nhớ": BE chỉ nhận 4 khóa nên chọn trong các sở thích chưa đặt rồi nhập giá trị.
  Future<void> _add(
    BuildContext context,
    WidgetRef ref,
    List<AgentMemorySlot> free,
  ) async {
    final slot = await showModalBottomSheet<AgentMemorySlot>(
      context: context,
      showDragHandle: true,
      builder: (sheet) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Padding(
              padding: const EdgeInsets.all(20),
              child: Text(
                'Chọn sở thích muốn thêm',
                style: GlassTypography.headlineSm(),
              ),
            ),
            for (final s in free)
              ListTile(
                minTileHeight: 52,
                title: Text(s.label, style: GlassTypography.bodyLg()),
                onTap: () => Navigator.pop(sheet, s),
              ),
          ],
        ),
      ),
    );
    if (slot == null || !context.mounted) return;
    await _edit(context, ref, slot, null);
  }

  Future<void> _delete(BuildContext context, WidgetRef ref, String key) async {
    try {
      await ref.read(agentMemoryRepositoryProvider).delete(key);
      ref.invalidate(agentMemoryProvider);
      if (context.mounted) {
        _toast(context, 'Đã xóa ghi nhớ này khỏi bộ nhớ AI.');
      }
    } on Object catch (e) {
      if (context.mounted) _toast(context, errorMessage(e));
    }
  }

  Future<void> _clearAll(BuildContext context, WidgetRef ref) async {
    final confirmed = await GlassDialog.confirm(
      context,
      title: 'Xóa toàn bộ bộ nhớ AI?',
      message:
          'Trợ lý AI FinMate sẽ quên mọi sở thích và ngữ cảnh trò chuyện của bạn. Hành động này không thể hoàn tác.',
      confirmLabel: 'Xóa hết',
      cancelLabel: 'Giữ lại',
      isDanger: true,
    );
    if (confirmed != true || !context.mounted) return;
    try {
      await ref.read(agentMemoryRepositoryProvider).deleteAll();
      ref.invalidate(agentMemoryProvider);
      if (context.mounted) _toast(context, 'Đã xóa sạch bộ nhớ AI.');
    } on Object catch (e) {
      if (context.mounted) _toast(context, errorMessage(e));
    }
  }

  @override
  Widget build(BuildContext context) {
    final memory = ref.watch(agentMemoryProvider);
    final hasAny = memory.valueOrNull?.isNotEmpty ?? false;
    return GlassBackground(
      child: Scaffold(
        backgroundColor: Colors.transparent,
        appBar: AppBar(
          backgroundColor: Colors.transparent,
          elevation: 0,
          title: Text('Bộ nhớ FinMate AI', style: GlassTypography.headlineMd()),
          centerTitle: true,
          leading: IconButton(
            icon: Icon(LucideIcons.arrowLeft, color: GlassColors.textPrimary),
            tooltip: 'Quay lại',
            onPressed: () => context.pop(),
          ),
          actions: [
            if (hasAny)
              Tooltip(
                message: 'Xóa toàn bộ',
                child: AsyncActionBuilder(
                  onPressed: () => _clearAll(context, ref),
                  builder: (_, onTap, running) => TextButton.icon(
                    onPressed: onTap,
                    icon: running
                        ? const ButtonLoadingIndicator(size: 16)
                        : Icon(LucideIcons.trash2, size: 14, color: GlassColors.danger),
                    label: Text(
                      'Xóa tất cả',
                      style: GlassTypography.bodySm(color: GlassColors.danger),
                    ),
                  ),
                ),
              ),
          ],
        ),
        body: SafeArea(
          child: RefreshIndicator(
            onRefresh: () async => ref.refresh(agentMemoryProvider.future),
            child: memory.when(
              loading: () => const Center(child: CircularProgressIndicator()),
              error: (e, _) => ListView(
                padding: const EdgeInsets.all(24),
                children: [
                  const SizedBox(height: 24),
                  Text(
                    errorMessage(e),
                    textAlign: TextAlign.center,
                    style: GlassTypography.bodyLg(),
                  ),
                  const SizedBox(height: 16),
                  Center(
                    child: OutlinedButton(
                      onPressed: () => ref.invalidate(agentMemoryProvider),
                      child: const Text('Thử lại'),
                    ),
                  ),
                ],
              ),
              data: (entries) => _content(context, ref, entries),
            ),
          ),
        ),
      ),
    );
  }

  Widget _content(
    BuildContext context,
    WidgetRef ref,
    List<AgentMemoryEntry> entries,
  ) {
    final byKey = {for (final e in entries) e.key: e};
    final known = {for (final s in agentMemorySlots) s.key};
    final unknown = entries.where((e) => !known.contains(e.key));
    final free = [
      for (final s in agentMemorySlots)
        if (!byKey.containsKey(s.key)) s,
    ];
    return ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 40),
      children: [
        _banner(context, entries.isEmpty),
        const SizedBox(height: 16),
        _searchBar(context),
        const SizedBox(height: 8),
        _filterChips(
          context,
          all: agentMemorySlots.length + unknown.length,
          set: entries.length,
          unset: free.length,
        ),
        const SizedBox(height: 12),
        for (final slot in agentMemorySlots)
          if (_matches(slot.label, byKey[slot.key]))
            _card(
              context,
              ref,
              memoryKey: slot.key,
              title: slot.label,
              entry: byKey[slot.key],
              onEdit: () => _edit(context, ref, slot, byKey[slot.key]?.value),
            ),
        for (final e in unknown)
          if (_matches(e.key, e))
            _card(context, ref, memoryKey: e.key, title: e.key, entry: e),
        if (![
          for (final s in agentMemorySlots)
            if (_matches(s.label, byKey[s.key])) s,
          for (final e in unknown)
            if (_matches(e.key, e)) e,
        ].isNotEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 24),
            child: Text(
              'Không có ghi nhớ phù hợp.',
              textAlign: TextAlign.center,
              style: GlassTypography.bodyLg(),
            ),
          ),
        if (free.isNotEmpty) ...[
          const SizedBox(height: 4),
          _addButton(context, () => _add(context, ref, free)),
        ],
        const SizedBox(height: 24),
        const Center(child: _FooterNote()),
      ],
    );
  }

  Widget _searchBar(BuildContext context) {
    return GlassTextField(
      key: const ValueKey('memory-search'),
      hintText: 'Tìm kiếm thông tin đã lưu...',
      prefixIcon: LucideIcons.search,
      textInputAction: TextInputAction.search,
      onChanged: (v) => setState(() => _query = v),
    );
  }

  Widget _filterChips(
    BuildContext context, {
    required int all,
    required int set,
    required int unset,
  }) {
    Widget chip(_Filter f, String label) {
      final selected = _filter == f;
      return Padding(
        padding: const EdgeInsets.only(right: 8),
        child: GestureDetector(
          key: ValueKey('memory-filter-${f.name}'),
          onTap: () => setState(() => _filter = f),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
            decoration: BoxDecoration(
              color: selected ? GlassColors.activeFill : GlassColors.glassFill,
              borderRadius: GlassRadius.roundedPill,
              border: Border.all(
                color: selected ? GlassColors.activeBorder : GlassColors.glassBorder,
              ),
            ),
            child: Text(
              label,
              style: GlassTypography.bodySm(
                color: selected ? GlassColors.activeFg : GlassColors.textSecondary,
              ).copyWith(fontWeight: FontWeight.w600),
            ),
          ),
        ),
      );
    }

    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(
        children: [
          chip(_Filter.all, 'Tất cả ($all)'),
          chip(_Filter.set, 'Đã đặt ($set)'),
          chip(_Filter.unset, 'Chưa đặt ($unset)'),
        ],
      ),
    );
  }

  Widget _banner(BuildContext context, bool empty) {
    return GlassCard(
      level: 2,
      padding: const EdgeInsets.all(18),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 40,
            height: 40,
            decoration: BoxDecoration(
              color: GlassColors.accentSkyBlue.withValues(alpha: 0.25),
              shape: BoxShape.circle,
            ),
            child: Icon(
              LucideIcons.brain,
              size: 20,
              color: GlassColors.slateAnchor,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Tự động học & ghi nhớ',
                  style: GlassTypography.headlineSm(),
                ),
                const SizedBox(height: 4),
                Text(
                  empty
                      ? 'Bộ nhớ AI đang trống. Thêm sở thích để AI tư vấn đúng ý bạn hơn.'
                      : 'AI chỉ dùng những gì bạn đặt ở đây. Bạn có toàn quyền sửa hoặc xóa.',
                  style: GlassTypography.bodyMd(),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _card(
    BuildContext context,
    WidgetRef ref, {
    required String memoryKey,
    required String title,
    AgentMemoryEntry? entry,
    VoidCallback? onEdit,
  }) {
    final pill = _pillStyleFor(memoryKey);
    final updated = entry == null
        ? 'Chưa có ghi nhớ'
        : 'Cập nhật ${DateFormat('dd/MM/yyyy').format(entry.updatedAt)}';
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: GlassCard(
        level: 1,
        padding: const EdgeInsets.fromLTRB(16, 14, 8, 6),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Flexible(
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 10,
                                vertical: 2,
                              ),
                              decoration: BoxDecoration(
                                color: pill.bg,
                                borderRadius: GlassRadius.roundedPill,
                              ),
                              child: Text(
                                title,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: GlassTypography.labelCaps(color: pill.fg),
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Container(
                            width: 6,
                            height: 6,
                            decoration: BoxDecoration(
                              color: pill.dot,
                              shape: BoxShape.circle,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 6),
                      Text(
                        entry?.value ?? 'Chưa đặt',
                        style: GlassTypography.bodyMd(
                          color: entry == null
                              ? GlassColors.textMuted
                              : GlassColors.textPrimary,
                        ).copyWith(fontWeight: FontWeight.w500, fontSize: 14, height: 1.4),
                      ),
                    ],
                  ),
                ),
                if (entry != null)
                  IconButton(
                    icon: const Icon(LucideIcons.trash2, size: 16),
                    color: GlassColors.textMuted,
                    tooltip: 'Xóa: $title',
                    onPressed: () => _delete(context, ref, memoryKey),
                  ),
              ],
            ),
            Divider(height: 12, color: GlassColors.glassBorder),
            Row(
              children: [
                Icon(
                  LucideIcons.clock,
                  size: 12,
                  color: GlassColors.textSecondary,
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    updated,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: GlassTypography.bodySm(color: GlassColors.textSecondary),
                  ),
                ),
                if (onEdit != null)
                  IconButton(
                    icon: Icon(
                      entry == null ? LucideIcons.plus : LucideIcons.pencil,
                      size: 16,
                    ),
                    color: GlassColors.textSecondary,
                    tooltip: entry == null ? 'Thêm: $title' : 'Sửa: $title',
                    onPressed: onEdit,
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _addButton(BuildContext context, VoidCallback onPressed) {
    return OutlinedButton.icon(
      onPressed: onPressed,
      icon: const Icon(LucideIcons.circlePlus, size: 18),
      label: const FittedBox(fit: BoxFit.scaleDown, child: Text('Thêm ghi nhớ', maxLines: 1)),
      style: OutlinedButton.styleFrom(
        minimumSize: const Size.fromHeight(56),
        shape: const StadiumBorder(),
        backgroundColor: GlassColors.glassFill,
        foregroundColor: GlassColors.textPrimary,
        side: BorderSide(color: GlassColors.glassBorder),
        textStyle: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
      ),
    );
  }
}

class _FooterNote extends StatelessWidget {
  const _FooterNote();

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 5),
      decoration: BoxDecoration(
        color: GlassColors.glassFill,
        borderRadius: GlassRadius.roundedPill,
        border: Border.all(color: GlassColors.glassBorder),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            LucideIcons.shieldCheck,
            size: 12,
            color: GlassColors.textMuted,
          ),
          const SizedBox(width: 6),
          Text(
            'Dữ liệu ghi nhớ của bạn',
            style: GlassTypography.bodySm(),
          ),
        ],
      ),
    );
  }
}

class _EditDialog extends StatefulWidget {
  const _EditDialog({required this.slot, required this.initial});

  final AgentMemorySlot slot;
  final String initial;

  @override
  State<_EditDialog> createState() => _EditDialogState();
}

class _EditDialogState extends State<_EditDialog> {
  late final _controller = TextEditingController(text: widget.initial);

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return GlassDialogShell(
      title: widget.slot.label,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          TextField(
            controller: _controller,
            autofocus: true,
            maxLength: agentMemoryMaxLength,
            maxLines: 3,
            minLines: 1,
            style: GlassTypography.bodyLg(),
            decoration: InputDecoration(
              hintText: widget.slot.hint,
              hintStyle: GlassTypography.bodyLg(color: GlassColors.textMuted),
              filled: true,
              fillColor: GlassColors.fieldFill,
              border: OutlineInputBorder(
                borderRadius: GlassRadius.roundedInput,
                borderSide: BorderSide(color: GlassColors.fieldBorder, width: 1.5),
              ),
              enabledBorder: OutlineInputBorder(
                borderRadius: GlassRadius.roundedInput,
                borderSide: BorderSide(color: GlassColors.fieldBorder, width: 1.5),
              ),
              focusedBorder: OutlineInputBorder(
                borderRadius: GlassRadius.roundedInput,
                borderSide: const BorderSide(color: GlassColors.accentSkyBlue, width: 1.5),
              ),
            ),
            onChanged: (_) => setState(() {}),
          ),
          const SizedBox(height: 20),
          Row(
            children: [
              Expanded(
                child: OutlinedButton(
                  onPressed: () => Navigator.pop(context),
                  child: const Text('Hủy'),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: FilledButton(
                  onPressed: _controller.text.trim().isEmpty
                      ? null
                      : () => Navigator.pop(context, _controller.text.trim()),
                  child: const Text('Lưu'),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
