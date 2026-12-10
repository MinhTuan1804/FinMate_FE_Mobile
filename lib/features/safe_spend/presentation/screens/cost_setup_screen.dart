import 'package:flutter/material.dart';
import 'package:finmate/shared/widgets/clearable_text_field.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:finmate/core/format/money.dart';
import 'package:finmate/core/network/api_exceptions.dart';
import 'package:finmate/core/theme/glass/glass_colors.dart';
import 'package:finmate/core/theme/glass/glass_typography.dart';
import 'package:finmate/core/widgets/glass/liquid_glass.dart';
import 'package:finmate/features/finance_methods/presentation/controllers/finance_methods_controller.dart';
import 'package:finmate/features/onboarding/presentation/widgets/flow_step_label.dart';
import 'package:finmate/features/safe_spend/data/cost_declaration_repository.dart';
import 'package:finmate/features/safe_spend/domain/safe_spend.dart';
import 'package:finmate/shared/widgets/glass/glass_buttons.dart';
import 'package:finmate/shared/widgets/glass/glass_card.dart';

class _Group {
  final String code;
  final String title;
  final String hint;
  final Map<String, String> actions; // nhãn nút -> màn đã có để thêm dữ liệu

  const _Group(this.code, this.title, this.hint, this.actions);
}

const _groups = [
  _Group('debt', 'Trả nợ trong tháng', 'Khoản đi vay đến hạn và các khoản trả góp.',
      {'Sổ vay': '/planning/loans', 'Thêm trả góp': '/recurring-items'}),
  _Group('fixed', 'Chi cố định', 'Nhà ở, điện nước, mạng, thuê bao hằng tuần hoặc hằng tháng.',
      {'Thêm khoản định kỳ': '/recurring-items'}),
  _Group('irregular', 'Khoản không đều', 'Khoản trả hằng năm như bảo hiểm, học phí năm. Mỗi tháng trừ một phần mười hai.',
      {'Thêm khoản hằng năm': '/recurring-items'}),
  _Group('saving', 'Tiết kiệm', 'Mục tiêu đang theo đuổi, hoặc số bạn muốn để dành mỗi tháng.',
      {'Mục tiêu': '/planning/goals'}),
];

/// Khai các khoản phải trừ trước khi tính chi an toàn (BR-SAFE-24). Được phép bỏ qua.
class CostSetupScreen extends ConsumerStatefulWidget {
  /// Màn đi tiếp sau khi lưu hoặc bỏ qua; null = về trang chủ.
  final String? next;

  /// Đang ở cuối chuỗi thiết lập tài khoản mới: hiện nhãn "Bước 4/4".
  final bool inFlow;

  const CostSetupScreen({super.key, this.next, this.inFlow = false});

  @override
  ConsumerState<CostSetupScreen> createState() => _CostSetupScreenState();
}

class _CostSetupScreenState extends ConsumerState<CostSetupScreen> {
  final _savingController = TextEditingController();
  final _confirmed = <String>{};
  CostDeclarationEntity? _saved;
  Object? _error;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _savingController.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() => _error = null);
    try {
      final saved = await ref.read(costDeclarationRepositoryProvider).get();
      if (!mounted) return;
      setState(() {
        _saved = saved;
        _confirmed
          ..clear()
          ..addAll(costGroupLabels.keys.where(saved.isConfirmed));
        final amount = saved.savingAmountCents;
        if (amount != null) _savingController.text = formatAmountDigits(amount);
      });
    } catch (e) {
      if (mounted) setState(() => _error = e);
    }
  }

  void _leave() => context.go(widget.next ?? '/home');

  /// Nhóm chưa có khoản nào và chưa xác nhận: nếu im lặng thì chi an toàn không ra số (BR-SAFE-10), nên hỏi một lần thay vì bắt lật từng công tắc.
  List<_Group> _unresolved() {
    final deductions = ref.read(spendableProvider).valueOrNull?.safeSpend?.deductions;
    return [
      for (final g in _groups)
        if (!_confirmed.contains(g.code) &&
            (deductions?[g.code] ?? BigInt.zero) == BigInt.zero &&
            !(g.code == 'saving' && _savingController.text.isNotEmpty))
          g,
    ];
  }

  Future<void> _save() async {
    final unresolved = _unresolved();
    if (unresolved.isNotEmpty) {
      final none = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          key: const ValueKey('cost-unresolved-dialog'),
          title: const Text('Bạn chưa có khoản nào?'),
          content: Text(
            'Bạn chưa khai khoản nào ở: ${unresolved.map((g) => g.title).join(', ')}.\n\n'
            'Nếu bạn thật sự không có, FinMate sẽ ghi là "không có" và tính chi an toàn. Nếu còn khoản chưa khai, hãy quay lại thêm.',
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Quay lại thêm')),
            FilledButton(key: const ValueKey('cost-unresolved-none'), onPressed: () => Navigator.pop(context, true), child: const Text('Tôi không có')),
          ],
        ),
      );
      if (none != true || !mounted) return;
      setState(() => _confirmed.addAll(unresolved.map((g) => g.code)));
    }
    setState(() => _saving = true);
    try {
      await ref.read(costDeclarationRepositoryProvider).save(
            costGroupLabels.keys.where(_confirmed.contains).toList(),
            parseAmountInput(_savingController.text, allowZero: true),
          );
      ref.invalidate(spendableProvider);
      if (mounted) _leave();
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(errorMessage(e))));
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _open(String route) async {
    await context.push(route);
    ref.invalidate(spendableProvider); // vừa thêm khoản thì số trên màn này phải đổi theo
  }

  @override
  Widget build(BuildContext context) {
    final safe = ref.watch(spendableProvider).valueOrNull?.safeSpend;
    return Scaffold(
      appBar: AppBar(
        title: const Text('Các khoản phải trừ'),
        actions: [TextButton(onPressed: _leave, child: const Text('Để sau'))],
      ),
      body: AmbientGlassBackground(
        child: _error != null
            ? Center(
                child: Column(mainAxisSize: MainAxisSize.min, children: [
                  Text(errorMessage(_error!), style: GlassTypography.bodySm()),
                  TextButton(onPressed: _load, child: const Text('Thử lại')),
                ]),
              )
            : _saved == null
                ? const Center(child: CircularProgressIndicator())
                : ListView(
                    padding: const EdgeInsets.fromLTRB(20, 14, 20, 32),
                    children: [
                      if (widget.inFlow) const FlowStepLabel(step: 4, title: 'Các khoản phải trừ'),
                      Text(
                        'Chi an toàn = thu nhập trừ các khoản dưới đây. Còn mục chưa xác nhận thì FinMate chưa đưa ra con số.',
                        style: GlassTypography.bodyMd(),
                      ),
                      const SizedBox(height: 8),
                      Text(
                        'Đây là danh sách từng khoản cụ thể, có ngày đến hạn. Các số ước tính ở khảo sát chỉ dùng để lập kế hoạch tháng. '
                        'Mục nào bạn không có thì chọn "Tôi không có".',
                        key: const ValueKey('cost-setup-explain'),
                        style: GlassTypography.bodySm(color: GlassColors.textSecondary),
                      ),
                      const SizedBox(height: 14),
                      for (final group in _groups) ...[
                        _card(group, safe?.deductions[group.code] ?? BigInt.zero),
                        const SizedBox(height: 12),
                      ],
                      GlassPrimaryButton(key: const ValueKey('cost-save'), label: 'Lưu', loading: _saving, onPressed: _save),
                    ],
                  ),
      ),
    );
  }

  Widget _card(_Group group, BigInt amount) {
    final isSaving = group.code == 'saving';
    // Số muốn để dành chỉ có tác dụng khi không có mục tiêu và cách quản lý không có tỷ lệ.
    final showSavingInput = isSaving && (_saved!.savingAmountCents != null || amount == BigInt.zero);
    final hasData = amount > BigInt.zero || (isSaving && _savingController.text.isNotEmpty);
    return GlassCard(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(group.title, style: GlassTypography.labelCaps()),
          const SizedBox(height: 4),
          Text(group.hint, style: GlassTypography.bodySm()),
          const SizedBox(height: 8),
          Text(
            amount > BigInt.zero ? 'Đang trừ ${formatVnd(amount)} mỗi tháng' : 'Chưa có khoản nào',
            style: GlassTypography.labelNumeric(),
          ),
          if (showSavingInput)
            ClearableTextField(
              key: const ValueKey('cost-saving-amount'),
              controller: _savingController,
              keyboardType: TextInputType.number,
              inputFormatters: [ThousandsSeparatorInputFormatter()],
              decoration: const InputDecoration(labelText: 'Mỗi tháng muốn để dành (₫)'),
              onChanged: (_) => setState(() {}),
            ),
          Wrap(
            spacing: 8,
            children: [
              for (final action in group.actions.entries)
                OutlinedButton(
                  style: OutlinedButton.styleFrom(foregroundColor: GlassColors.slateAnchor),
                  onPressed: () => _open(action.value),
                  child: Text(action.key),
                ),
            ],
          ),
          // Material trong suốt: thẻ có màu nền sẽ che hiệu ứng chạm của ListTile
          Material(
            type: MaterialType.transparency,
            child: SwitchListTile(
              key: ValueKey('cost-confirm-${group.code}'),
              contentPadding: EdgeInsets.zero,
              title: Text(hasData ? 'Danh sách đã đủ' : 'Tôi không có', style: GlassTypography.bodyMd()),
              value: _confirmed.contains(group.code),
              onChanged: (on) => setState(() => on ? _confirmed.add(group.code) : _confirmed.remove(group.code)),
            ),
          ),
        ],
      ),
    );
  }
}
