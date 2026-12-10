import 'package:flutter/material.dart';
import 'package:finmate/shared/widgets/clearable_text_field.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:finmate/core/format/money.dart';
import 'package:finmate/core/network/api_exceptions.dart';
import 'package:finmate/core/theme/glass/glass_colors.dart';
import 'package:finmate/core/theme/glass/glass_radius.dart';
import 'package:finmate/core/theme/glass/glass_typography.dart';
import 'package:finmate/features/accounts/presentation/controllers/accounts_controller.dart';
import 'package:finmate/features/categories/domain/category.dart';
import 'package:finmate/features/categories/presentation/categories_provider.dart';
import 'package:finmate/features/categories/presentation/category_picker_sheet.dart';
import 'package:finmate/features/recurring/domain/recurring_item.dart';
import 'package:finmate/features/recurring/presentation/controllers/recurring_items_controller.dart';
import 'package:finmate/shared/widgets/glass/glass_app_bar.dart';
import 'package:finmate/shared/widgets/glass/glass_background.dart';
import 'package:finmate/shared/widgets/glass/glass_badge.dart';
import 'package:finmate/shared/widgets/glass/glass_bottom_dock.dart';
import 'package:finmate/shared/widgets/glass/glass_buttons.dart';
import 'package:finmate/shared/widgets/glass/glass_card.dart';

/// Màn G8: tạo/sửa khoản định kỳ (thay RecurringFormDialog). Chiều tiền chỉ chọn lúc tạo (API không cho đổi).
/// Figma có "Hàng quý", "Nhắc trước 3 ngày" và "Tự động tạo giao dịch" nhưng BE chưa có trường tương ứng nên không hiển thị;
/// "Tạm dừng khoản này" ánh xạ sang pause/resume và chỉ hiện khi sửa khoản đang hoạt động/tạm dừng.
class RecurringFormScreen extends ConsumerStatefulWidget {
  const RecurringFormScreen({super.key, this.item});

  final RecurringItemEntity? item;

  @override
  ConsumerState<RecurringFormScreen> createState() => _RecurringFormScreenState();
}

class _RecurringFormScreenState extends ConsumerState<RecurringFormScreen> {
  late final _name = TextEditingController(text: widget.item?.name ?? '');
  late final _counterparty = TextEditingController(text: widget.item?.counterpartyKey ?? '');
  late final _amount = TextEditingController(text: widget.item == null ? '' : formatAmountDigits(widget.item!.amountCents));
  late RecurringDirection _direction = widget.item?.direction ?? RecurringDirection.outflow;
  late RecurringCadence _cadence = widget.item?.cadence ?? RecurringCadence.monthly;
  late DateTime? _nextDueDate = widget.item?.nextDueDate;
  late String? _categoryId = widget.item?.categoryId;
  late String? _accountId = widget.item?.financialAccountId;
  late bool _paused = widget.item?.status == RecurringStatus.paused;
  // Trả góp: chỉ nhập khi tạo mới (sửa kỳ cuối cần PATCH riêng, chưa làm ở màn này).
  final _total = TextEditingController();
  final _prepaid = TextEditingController();
  String? _error;
  bool _saving = false;

  bool get _isEdit => widget.item != null;
  bool get _canPause => widget.item?.status == RecurringStatus.active || widget.item?.status == RecurringStatus.paused;

  @override
  void dispose() {
    _name.dispose();
    _counterparty.dispose();
    _amount.dispose();
    _total.dispose();
    _prepaid.dispose();
    super.dispose();
  }

  Future<void> _pickDate() async {
    final now = DateTime.now();
    final earliest = DateTime(now.year - 1);
    final initial = _nextDueDate ?? now;
    final picked = await showDatePicker(
      context: context,
      initialDate: initial,
      // Khoản cũ có hạn trước mốc này: lùi mốc theo, nếu không showDatePicker báo lỗi initialDate < firstDate
      firstDate: initial.isBefore(earliest) ? initial : earliest,
      lastDate: DateTime(now.year + 5),
    );
    if (picked != null) setState(() => _nextDueDate = picked);
  }

  Future<void> _save() async {
    final name = _name.text.trim();
    final amount = parseAmountInput(_amount.text);
    final due = _nextDueDate;
    if (name.isEmpty) return setState(() => _error = 'Vui lòng nhập tên');
    if (amount == null) return setState(() => _error = 'Vui lòng nhập số tiền hợp lệ');
    if (due == null) return setState(() => _error = 'Vui lòng chọn ngày đến hạn tiếp theo');
    final total = int.tryParse(_total.text.trim());
    final prepaid = int.tryParse(_prepaid.text.trim());
    if (widget.item == null) {
      if (_total.text.trim().isNotEmpty && (total == null || total <= 0)) {
        return setState(() => _error = 'Tổng số kỳ phải là số lớn hơn 0');
      }
      if (_prepaid.text.trim().isNotEmpty && (prepaid == null || prepaid < 0 || (total != null && prepaid > total))) {
        return setState(() => _error = 'Số kỳ đã trả phải từ 0 đến tổng số kỳ');
      }
    }

    final messenger = ScaffoldMessenger.of(context);
    final navigator = Navigator.of(context);
    final controller = ref.read(recurringItemsControllerProvider.notifier);
    setState(() {
      _error = null;
      _saving = true;
    });
    try {
      final item = widget.item;
      if (item == null) {
        await controller.create(
          direction: _direction,
          name: name,
          counterpartyName: _counterparty.text.trim(),
          amountCents: amount,
          cadence: _cadence,
          nextDueDate: due,
          categoryId: _categoryId,
          financialAccountId: _accountId,
          totalOccurrences: total,
          prepaidOccurrences: prepaid,
        );
      } else {
        await controller.update(
          id: item.id,
          name: name,
          amountCents: amount,
          cadence: _cadence,
          nextDueDate: due,
          categoryId: _categoryId,
          financialAccountId: _accountId,
        );
        final wasPaused = item.status == RecurringStatus.paused;
        if (_canPause && _paused != wasPaused) {
          await (_paused ? controller.pause(item.id) : controller.resume(item.id));
        }
      }
      messenger.showSnackBar(SnackBar(content: Text(_isEdit ? 'Đã lưu khoản định kỳ.' : 'Đã tạo khoản định kỳ.')));
      if (mounted) {
        navigator.maybePop();
        setState(() => _saving = false);
      }
    } on Object catch (e) {
      messenger.showSnackBar(SnackBar(content: Text(errorMessage(e)), backgroundColor: GlassColors.danger));
      if (mounted) setState(() => _saving = false);
    }
  }

  /// Chọn nguồn thanh toán trong sheet cùng kiểu với sheet chọn danh mục; trả (id,) với id null = "không chọn"; null = đóng mà không chọn gì.
  Future<(String?,)?> _pickAccount(BuildContext context, List<(String, String)> options, String? current) {
    return showModalBottomSheet<(String?,)>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => Container(
        constraints: BoxConstraints(maxHeight: MediaQuery.of(ctx).size.height * 0.7),
        decoration: BoxDecoration(color: GlassColors.canvasEnd, borderRadius: const BorderRadius.vertical(top: Radius.circular(28))),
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
                child: Text('Chọn nguồn thanh toán', style: GlassTypography.headlineSm(color: GlassColors.textPrimary)),
              ),
              Flexible(
                child: ListView(
                  shrinkWrap: true,
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                  children: [
                    _SheetOption(icon: LucideIcons.circleOff, title: 'Không chọn', selected: current == null, onTap: () => Navigator.pop(ctx, (null,))),
                    for (final o in options) _SheetOption(icon: LucideIcons.wallet, title: o.$2, selected: o.$1 == current, onTap: () => Navigator.pop(ctx, (o.$1,))),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  InputDecoration _decoration({String? hint, String? suffix, Widget? prefix}) => InputDecoration(
        hintText: hint,
        suffixText: suffix,
        prefixIcon: prefix,
        filled: true,
        fillColor: GlassColors.fieldFill,
        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        border: OutlineInputBorder(borderRadius: GlassRadius.roundedInput, borderSide: BorderSide(color: GlassColors.fieldBorder)),
        enabledBorder: OutlineInputBorder(borderRadius: GlassRadius.roundedInput, borderSide: BorderSide(color: GlassColors.fieldBorder)),
        focusedBorder: OutlineInputBorder(borderRadius: GlassRadius.roundedInput, borderSide: BorderSide(color: GlassColors.ink, width: 1.5)),
      );

  Widget _label(String text) => Padding(
        padding: const EdgeInsets.only(bottom: 8),
        child: Text(text, style: GlassTypography.labelCaps(color: GlassColors.textSecondary)),
      );

  Widget _field(String label, Widget child) => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [_label(label), child]);

  @override
  Widget build(BuildContext context) {
    final categories = ref.watch(categoriesProvider).valueOrNull ?? const [];
    final accounts = ref.watch(accountsControllerProvider).valueOrNull ?? const [];
    final inflow = _direction == RecurringDirection.inflow;
    // Giá trị đã lưu có thể không còn trong danh sách (đã xóa/lọc): tránh DropdownButton assert.
    final categoryValue = categories.any((c) => c.id == _categoryId) ? _categoryId : null;
    final accountValue = accounts.any((a) => a.id == _accountId) ? _accountId : null;

    return GlassBackground(
      child: Scaffold(
        backgroundColor: Colors.transparent,
        appBar: glassAppBar(context, title: _isEdit ? 'Sửa chi phí định kỳ' : 'Thêm chi phí định kỳ'),
        body: SafeArea(
          child: Column(
            children: [
              Expanded(
                child: ListView(
                  padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
                  children: [
                    _amountCard(inflow),
                    const SizedBox(height: 14),
                    GlassCard(
                      padding: const EdgeInsets.all(20),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const _SectionHeader(icon: LucideIcons.pencilLine, title: 'Thông tin khoản', subtitle: 'Tên dễ nhớ để nhận ra khoản này trong danh sách.'),
                          const SizedBox(height: 16),
                          _field(
                            inflow ? 'TÊN KHOẢN THU' : 'TÊN KHOẢN CHI',
                            ClearableTextField(
                              key: const ValueKey('recurring-name'),
                              controller: _name,
                              textInputAction: TextInputAction.next,
                              style: GlassTypography.bodyLg(color: GlassColors.textPrimary),
                              decoration: _decoration(hint: 'Ví dụ: Tiền nhà, Lương tháng'),
                            ),
                          ),
                          if (!_isEdit) ...[
                            const SizedBox(height: 16),
                            _field(
                              'NGƯỜI NHẬN/TRẢ (TÙY CHỌN)',
                              ClearableTextField(
                                key: const ValueKey('recurring-counterparty'),
                                controller: _counterparty,
                                style: GlassTypography.bodyLg(color: GlassColors.textPrimary),
                                decoration: _decoration(hint: 'Ví dụ: Netflix'),
                              ),
                            ),
                          ],
                          if (categories.isNotEmpty) ...[
                            const SizedBox(height: 16),
                            _field(
                              'DANH MỤC (TÙY CHỌN)',
                              _PickerTile(
                                key: const ValueKey('recurring-category'),
                                icon: LucideIcons.tag,
                                title: categories.where((c) => c.id == categoryValue).map((c) => c.name).firstOrNull ?? 'Không chọn danh mục',
                                hasValue: categoryValue != null,
                                onTap: () async {
                                  final r = await showCategoryPickerSheet(context, all: categories, kind: _direction == RecurringDirection.inflow ? 'income' : 'expense', selectedId: categoryValue);
                                  if (r != null) setState(() => _categoryId = r.$1);
                                },
                              ),
                            ),
                          ],
                          if (accounts.isNotEmpty) ...[
                            const SizedBox(height: 16),
                            _field(
                              'NGUỒN THANH TOÁN MẶC ĐỊNH (TÙY CHỌN)',
                              _PickerTile(
                                key: const ValueKey('recurring-account'),
                                icon: LucideIcons.wallet,
                                title: accounts.where((a) => a.id == accountValue).map((a) => a.name).firstOrNull ?? 'Không chọn nguồn tiền',
                                hasValue: accountValue != null,
                                onTap: () async {
                                  final r = await _pickAccount(context, [for (final a in accounts) (a.id, a.name)], accountValue);
                                  if (r != null) setState(() => _accountId = r.$1);
                                },
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                    const SizedBox(height: 14),
                    GlassCard(
                      padding: const EdgeInsets.all(20),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const _SectionHeader(icon: LucideIcons.calendarClock, title: 'Lịch lặp lại', subtitle: 'Dự báo dùng lịch này để trừ hoặc cộng tiền đúng ngày.'),
                          const SizedBox(height: 16),
                          _label('CHU KỲ LẶP LẠI'),
                          // Một hàng, chia đều bề rộng để 3 chu kỳ không xuống dòng ở máy hẹp.
                          Row(
                            children: [
                              for (final c in RecurringCadence.values) ...[
                                if (c != RecurringCadence.values.first) const SizedBox(width: 8),
                                Expanded(
                                  child: _Chip(
                                    key: ValueKey('cadence-${c.name}'),
                                    label: c.label,
                                    selected: _cadence == c,
                                    expand: true,
                                    compact: true,
                                    onTap: () => setState(() => _cadence = c),
                                  ),
                                ),
                              ],
                            ],
                          ),
                          const SizedBox(height: 16),
                          _field(
                            'NGÀY ĐẾN HẠN TIẾP THEO',
                            _PickerTile(
                              key: const ValueKey('recurring-date'),
                              icon: LucideIcons.calendar,
                              title: _nextDueDate == null ? 'Chọn ngày' : DateFormat('dd/MM/yyyy').format(_nextDueDate!),
                              subtitle: 'Lặp ${_cadence.label.toLowerCase()}',
                              hasValue: _nextDueDate != null,
                              semanticLabel: 'Chọn ngày đến hạn tiếp theo',
                              onTap: _pickDate,
                            ),
                          ),
                        ],
                      ),
                    ),
                    if (!_isEdit) ...[
                      const SizedBox(height: 14),
                      GlassCard(
                        padding: const EdgeInsets.all(20),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const _SectionHeader(icon: LucideIcons.layers, title: 'Trả góp (tùy chọn)', subtitle: 'Để trống nếu khoản này lặp mãi.'),
                            const SizedBox(height: 16),
                            Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Expanded(
                                  child: _field(
                                    'TỔNG SỐ KỲ',
                                    ClearableTextField(
                                      key: const ValueKey('recurring-total'),
                                      controller: _total,
                                      keyboardType: TextInputType.number,
                                      style: GlassTypography.bodyLg(color: GlassColors.textPrimary),
                                      decoration: _decoration(hint: 'vd 12'),
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: _field(
                                    'ĐÃ TRẢ TRƯỚC',
                                    ClearableTextField(
                                      key: const ValueKey('recurring-prepaid'),
                                      controller: _prepaid,
                                      keyboardType: TextInputType.number,
                                      style: GlassTypography.bodyLg(color: GlassColors.textPrimary),
                                      decoration: _decoration(hint: 'vd 0'),
                                    ),
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 10),
                            Text('Có số kỳ thì dự báo ngừng trừ tiền sau kỳ cuối.', style: GlassTypography.bodySm()),
                          ],
                        ),
                      ),
                    ],
                    if (_isEdit && _canPause) ...[
                      const SizedBox(height: 14),
                      GlassCard(
                        padding: const EdgeInsets.fromLTRB(20, 12, 12, 12),
                        child: Material(
                          type: MaterialType.transparency,
                          child: SwitchListTile.adaptive(
                            key: const ValueKey('recurring-paused'),
                            contentPadding: EdgeInsets.zero,
                            title: Text('Tạm dừng khoản này', style: GlassTypography.bodyMd(color: GlassColors.textPrimary).copyWith(fontWeight: FontWeight.w600)),
                            subtitle: Text('Khoản tạm dừng không được tính vào dự báo.', style: GlassTypography.bodySm()),
                            value: _paused,
                            activeThumbColor: GlassColors.onInk,
                            activeTrackColor: GlassColors.ink,
                            onChanged: _saving ? null : (v) => setState(() => _paused = v),
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              // Ngoài ListView để lỗi luôn thấy được ngay trên nút Lưu, không bị cuộn khuất.
              if (_error != null)
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 8, 20, 8),
                  child: Semantics(
                    liveRegion: true,
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                      decoration: BoxDecoration(
                        color: GlassColors.danger.withValues(alpha: 0.12),
                        borderRadius: GlassRadius.roundedInput,
                        border: Border.all(color: GlassColors.danger.withValues(alpha: 0.4)),
                      ),
                      child: Row(
                        children: [
                          Icon(LucideIcons.circleAlert, size: 18, color: GlassColors.danger),
                          const SizedBox(width: 10),
                          Expanded(child: Text(_error!, style: GlassTypography.bodyMd(color: GlassColors.danger))),
                        ],
                      ),
                    ),
                  ),
                ),
              GlassBottomDock(
                actions: [
                  Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      GlassPrimaryButton(
                        key: const ValueKey('recurring-save'),
                        label: 'Lưu khoản định kỳ',
                        icon: LucideIcons.circleCheck,
                        loading: _saving,
                        onPressed: _save,
                      ),
                      const SizedBox(height: 4),
                      TextButton(
                        key: const ValueKey('recurring-cancel'),
                        style: TextButton.styleFrom(minimumSize: const Size.fromHeight(48)),
                        onPressed: _saving ? null : () => Navigator.of(context).maybePop(),
                        child: Text('Hủy bỏ', style: GlassTypography.bodyMd(color: GlassColors.textMuted)),
                      ),
                    ],
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  /// Thẻ đầu: loại khoản, chiều tiền (chỉ khi tạo) và số tiền cỡ lớn, cùng kiểu ô số tiền của màn ngân sách.
  Widget _amountCard(bool inflow) {
    final categories = ref.watch(categoriesProvider).valueOrNull ?? const <Category>[];
    return GlassCard(
      level: 2,
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Align(alignment: Alignment.centerLeft, child: GlassBadge(text: inflow ? 'KHOẢN THU CỐ ĐỊNH' : 'KHOẢN CHI CỐ ĐỊNH')),
          if (!_isEdit) ...[
            const SizedBox(height: 14),
            Row(
              children: [
                for (final d in RecurringDirection.values) ...[
                  if (d != RecurringDirection.values.first) const SizedBox(width: 8),
                  Expanded(
                    child: _Chip(
                      key: ValueKey('direction-${d.name}'),
                      label: d.label,
                      selected: _direction == d,
                      expand: true,
                      onTap: () => setState(() {
                        _direction = d;
                        _categoryId = categoryIdIfKind(categories, _categoryId, d == RecurringDirection.inflow ? 'income' : 'expense');
                      }),
                    ),
                  ),
                ],
              ],
            ),
          ],
          const SizedBox(height: 16),
          _label('SỐ TIỀN THANH TOÁN'),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
            decoration: BoxDecoration(
              color: GlassColors.fieldFill,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: GlassColors.fieldBorder),
            ),
            child: ClearableTextField(
              key: const ValueKey('recurring-amount'),
              controller: _amount,
              keyboardType: TextInputType.number,
              inputFormatters: [ThousandsSeparatorInputFormatter()],
              style: GlassTypography.displayHero().copyWith(fontSize: 26),
              cursorColor: GlassColors.slateAnchor,
              decoration: InputDecoration(
                border: InputBorder.none,
                hintText: '0',
                hintStyle: GlassTypography.displayHero(color: GlassColors.textMuted).copyWith(fontSize: 26),
                suffixText: '₫',
                suffixStyle: GlassTypography.displayHero(color: GlassColors.textSecondary).copyWith(fontSize: 26),
                semanticCounterText: 'Số tiền thanh toán (VNĐ)',
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Tiêu đề một nhóm trường: ô icon + tên nhóm + một dòng giải thích (cùng kiểu "Ngưỡng cảnh báo" ở màn ngân sách).
class _SectionHeader extends StatelessWidget {
  const _SectionHeader({required this.icon, required this.title, required this.subtitle});

  final IconData icon;
  final String title;
  final String subtitle;

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          width: 36,
          height: 36,
          decoration: BoxDecoration(color: GlassColors.activeFill, borderRadius: BorderRadius.circular(12)),
          child: Icon(icon, size: 18, color: GlassColors.activeFg),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Semantics(header: true, child: Text(title, style: GlassTypography.headlineSm())),
              const SizedBox(height: 2),
              Text(subtitle, style: GlassTypography.bodySm()),
            ],
          ),
        ),
      ],
    );
  }
}

/// Một dòng trong sheet chọn nguồn thanh toán, cùng kiểu dòng của sheet chọn danh mục.
class _SheetOption extends StatelessWidget {
  const _SheetOption({required this.icon, required this.title, required this.selected, required this.onTap});

  final IconData icon;
  final String title;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Semantics(
        button: true,
        selected: selected,
        label: title,
        child: InkWell(
          borderRadius: BorderRadius.circular(16),
          onTap: onTap,
          child: Container(
            constraints: const BoxConstraints(minHeight: 52),
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            decoration: BoxDecoration(
              color: selected ? GlassColors.activeFill : GlassColors.fieldFill,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: selected ? GlassColors.activeBorder : GlassColors.fieldBorder),
            ),
            child: Row(
              children: [
                Icon(icon, size: 20, color: selected ? GlassColors.activeFg : GlassColors.textMuted),
                const SizedBox(width: 12),
                Expanded(child: Text(title, style: GlassTypography.bodyMd(color: GlassColors.textPrimary).copyWith(fontWeight: FontWeight.w600), maxLines: 1, overflow: TextOverflow.ellipsis)),
                if (selected) Icon(LucideIcons.check, size: 18, color: GlassColors.activeFg),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Chip chọn một giá trị (chu kỳ/chiều tiền): vùng chạm >= 48dp, mục đang chọn dùng token activeFill/activeFg.
class _Chip extends StatelessWidget {
  const _Chip({super.key, required this.label, required this.selected, required this.onTap, this.expand = false, this.compact = false});

  final String label;
  final bool selected;
  final VoidCallback onTap;

  /// true: giãn đều trong Row/Expanded; false: ôm sát chữ trong Wrap. Container có `alignment` luôn giãn hết bề rộng nên chỉ đặt khi cần.
  final bool expand;

  /// Nhỏ gọn hơn (cao 44, chữ 13, đệm hẹp) để xếp nhiều chip trên một hàng.
  final bool compact;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      selected: selected,
      label: label,
      child: InkWell(
        borderRadius: GlassRadius.roundedPill,
        onTap: onTap,
        child: Container(
          constraints: BoxConstraints(minHeight: compact ? 44 : 48),
          padding: EdgeInsets.symmetric(horizontal: compact ? 6 : 18, vertical: expand ? 0 : 14),
          alignment: expand ? Alignment.center : null,
          decoration: BoxDecoration(
            color: selected ? GlassColors.activeFill : GlassColors.fieldFill,
            borderRadius: GlassRadius.roundedPill,
            border: Border.all(color: selected ? GlassColors.activeBorder : GlassColors.fieldBorder),
          ),
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              label,
              maxLines: 1,
              style: GlassTypography.bodyMd(color: selected ? GlassColors.activeFg : GlassColors.textSecondary).copyWith(fontWeight: FontWeight.w600, fontSize: compact ? 13 : null),
            ),
          ),
        ),
      ),
    );
  }
}

/// Ô chọn dạng thẻ (icon + giá trị + mũi tên) mở danh sách chọn, theo kiểu hàng "Danh mục chi tiêu" trong Figma G8.
/// [hasValue] false: chưa chọn nên chữ mờ hơn (chỉ gợi ý), true: chữ đậm như một giá trị.
class _PickerTile extends StatelessWidget {
  const _PickerTile({super.key, required this.icon, required this.title, required this.onTap, this.subtitle, this.hasValue = true, this.semanticLabel});

  final IconData icon;
  final String title;
  final String? subtitle;
  final bool hasValue;
  final String? semanticLabel;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: semanticLabel ?? title,
      child: InkWell(
        borderRadius: GlassRadius.roundedInput,
        onTap: onTap,
        child: Container(
          constraints: const BoxConstraints(minHeight: 56),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          decoration: BoxDecoration(
            color: GlassColors.fieldFill,
            borderRadius: GlassRadius.roundedInput,
            border: Border.all(color: GlassColors.fieldBorder),
          ),
          child: Row(
            children: [
              Container(
                width: 36,
                height: 36,
                decoration: BoxDecoration(color: GlassColors.activeFill, borderRadius: BorderRadius.circular(12)),
                child: Icon(icon, size: 18, color: GlassColors.activeFg),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      title,
                      style: GlassTypography.bodyMd(color: hasValue ? GlassColors.textPrimary : GlassColors.textMuted).copyWith(fontWeight: hasValue ? FontWeight.w600 : FontWeight.w400),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    if (subtitle != null) Text(subtitle!, style: GlassTypography.bodySm()),
                  ],
                ),
              ),
              Icon(LucideIcons.chevronRight, size: 18, color: GlassColors.textMuted),
            ],
          ),
        ),
      ),
    );
  }
}
