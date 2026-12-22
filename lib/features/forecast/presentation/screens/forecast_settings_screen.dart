import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:finmate/core/format/money.dart';
import 'package:finmate/core/network/api_exceptions.dart';
import 'package:finmate/core/theme/glass/glass_colors.dart';
import 'package:finmate/core/theme/glass/glass_radius.dart';
import 'package:finmate/core/theme/glass/glass_typography.dart';
import 'package:finmate/features/forecast/data/forecast_repository.dart';
import 'package:finmate/features/forecast/domain/forecast.dart';
import 'package:finmate/features/forecast/presentation/controllers/forecast_controller.dart';
import 'package:finmate/features/transactions/domain/entities/transaction_entity.dart';
import 'package:finmate/features/transactions/presentation/controllers/transaction_controller.dart';
import 'package:finmate/shared/widgets/glass/glass_app_bar.dart';
import 'package:finmate/shared/widgets/glass/glass_background.dart';
import 'package:finmate/shared/widgets/glass/glass_buttons.dart';
import 'package:finmate/shared/widgets/glass/glass_card.dart';
import 'package:finmate/shared/widgets/glass/glass_error_snackbar.dart';
import 'package:finmate/shared/widgets/glass/glass_text_field.dart';

String _exclusionReasonLabel(String value) => switch (value) {
  'one_off' => 'Chi một lần',
  'user_marked' => 'Người dùng tự loại',
  _ => value,
};

/// Cài đặt dự báo: dự phòng, ngưỡng số dư thấp, giờ yên lặng, bật/tắt cảnh báo, ví tính vào dự báo,
/// và loại/đưa lại một giao dịch khỏi dữ liệu dự báo.
class ForecastSettingsScreen extends ConsumerStatefulWidget {
  const ForecastSettingsScreen({super.key});

  @override
  ConsumerState<ForecastSettingsScreen> createState() =>
      _ForecastSettingsScreenState();
}

class _ForecastSettingsScreenState
    extends ConsumerState<ForecastSettingsScreen> {
  final _reserveController = TextEditingController();
  final _lowBalanceController = TextEditingController();
  final _quietStartController = TextEditingController();
  final _quietEndController = TextEditingController();

  bool _useDefaultReserve = true;
  bool _lowBalanceAlertOn = false;
  bool _useDefaultQuietHours = true;
  bool _alertsEnabled = true;
  bool _initialized = false;
  bool _saving = false;

  TransactionEntity? _exclusionTransaction;
  String _exclusionReason = 'one_off';
  bool _exclusionBusy = false;
  TransactionForecastExclusionEntity? _exclusionResult;

  @override
  void dispose() {
    _reserveController.dispose();
    _lowBalanceController.dispose();
    _quietStartController.dispose();
    _quietEndController.dispose();
    super.dispose();
  }

  /// Chỉ nạp vào form một lần khi tải xong, để không ghi đè thứ người dùng đang sửa khi state đổi.
  void _syncFrom(ForecastSettingsEntity settings) {
    if (_initialized) return;
    _initialized = true;
    _useDefaultReserve = settings.usesDefaultReserve;
    _reserveController.text = settings.reserveCents == null
        ? ''
        : formatAmountDigits(settings.reserveCents!);
    _lowBalanceAlertOn = settings.lowBalanceAlertEnabled;
    _lowBalanceController.text = settings.lowBalanceThresholdCents == null
        ? ''
        : formatAmountDigits(settings.lowBalanceThresholdCents!);
    _useDefaultQuietHours = settings.usesDefaultQuietHours;
    _quietStartController.text = settings.quietHoursStart ?? '';
    _quietEndController.text = settings.quietHoursEnd ?? '';
    _alertsEnabled = settings.forecastAlertsEnabled;
  }

  BigInt? _parseCents(String text) {
    final digits = text.replaceAll(RegExp(r'[^0-9]'), '');
    return digits.isEmpty ? null : BigInt.parse(digits);
  }

  Future<void> _save() async {
    final messenger = ScaffoldMessenger.of(context);
    setState(() => _saving = true);
    try {
      await ref
          .read(forecastSettingsControllerProvider.notifier)
          .update(
            reserveCents: _useDefaultReserve
                ? null
                : _parseCents(_reserveController.text),
            lowBalanceThresholdCents: _lowBalanceAlertOn
                ? _parseCents(_lowBalanceController.text)
                : null,
            quietHoursStart: _useDefaultQuietHours
                ? null
                : _quietStartController.text.trim(),
            quietHoursEnd: _useDefaultQuietHours
                ? null
                : _quietEndController.text.trim(),
            forecastAlertsEnabled: _alertsEnabled,
          );
      if (mounted) {
        _initialized =
            false; // nạp lại form từ dữ liệu đã lưu (BE có thể chuẩn hoá lại giá trị)
        messenger.showSnackBar(
          const SnackBar(content: Text('Đã lưu cài đặt dự báo.')),
        );
      }
    } catch (e) {
      showAppErrorSnackBar(messenger, e);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _toggleAccount(String accountId, bool included) async {
    final messenger = ScaffoldMessenger.of(context);
    try {
      await ref
          .read(forecastSettingsControllerProvider.notifier)
          .setAccountInclusion(accountId, included);
    } catch (e) {
      showAppErrorSnackBar(messenger, e);
    }
  }

  Future<void> _pickExclusionTransaction() async {
    final picked = await showModalBottomSheet<TransactionEntity>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: Colors.transparent,
      builder: (_) => const _TransactionPickerSheet(),
    );
    if (picked != null) setState(() => _exclusionTransaction = picked);
  }

  Future<void> _submitExclusion(bool excluded) async {
    final transaction = _exclusionTransaction;
    if (transaction == null) return;
    final messenger = ScaffoldMessenger.of(context);
    setState(() => _exclusionBusy = true);
    try {
      final result = await ref
          .read(forecastRepositoryProvider)
          .setTransactionExclusion(
            transaction.id,
            excluded: excluded,
            reason: excluded ? _exclusionReason : null,
          );
      if (mounted) setState(() => _exclusionResult = result);
    } catch (e) {
      showAppErrorSnackBar(messenger, e);
    } finally {
      if (mounted) setState(() => _exclusionBusy = false);
    }
  }

  Widget _sectionCard({required String title, required Widget child}) {
    return GlassCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Semantics(
            header: true,
            child: Text(title, style: GlassTypography.headlineSm()),
          ),
          const SizedBox(height: 12),
          child,
        ],
      ),
    );
  }

  Widget _switchTile({
    required Key key,
    required String title,
    String? subtitle,
    required bool value,
    required ValueChanged<bool> onChanged,
  }) {
    return Material(
      type: MaterialType.transparency,
      child: SwitchListTile.adaptive(
        key: key,
        contentPadding: EdgeInsets.zero,
        title: Text(
          title,
          style: GlassTypography.bodyMd(
            color: GlassColors.textPrimary,
          ).copyWith(fontWeight: FontWeight.w600),
        ),
        subtitle: subtitle == null
            ? null
            : Text(subtitle, style: GlassTypography.bodySm()),
        value: value,
        activeThumbColor: GlassColors.onInk,
        activeTrackColor: GlassColors.ink,
        onChanged: onChanged,
      ),
    );
  }

  Widget _buildReserveCard(
    BuildContext context,
    ForecastSettingsEntity settings,
  ) {
    return _sectionCard(
      title: 'Khoản dự phòng',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Dự phòng đang áp dụng: ${settings.formattedEffectiveReserve}',
            style: GlassTypography.bodySm(),
          ),
          _switchTile(
            key: const ValueKey('forecast-settings-use-default-reserve'),
            title:
                'Dùng mức mặc định hệ thống (${settings.defaultReservePercentOfIncome}% thu nhập)',
            value: _useDefaultReserve,
            onChanged: (v) => setState(() => _useDefaultReserve = v),
          ),
          if (!_useDefaultReserve) ...[
            const SizedBox(height: 8),
            GlassTextField(
              key: const ValueKey('forecast-settings-reserve-amount'),
              controller: _reserveController,
              label: 'Dự phòng tự đặt (₫)',
              keyboardType: TextInputType.number,
              inputFormatters: [ThousandsSeparatorInputFormatter()],
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildLowBalanceCard(BuildContext context) {
    return _sectionCard(
      title: 'Cảnh báo số dư thấp',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _switchTile(
            key: const ValueKey('forecast-settings-low-balance-enabled'),
            title: 'Bật cảnh báo khi số dư dự kiến xuống thấp',
            value: _lowBalanceAlertOn,
            onChanged: (v) => setState(() => _lowBalanceAlertOn = v),
          ),
          if (_lowBalanceAlertOn) ...[
            const SizedBox(height: 8),
            GlassTextField(
              key: const ValueKey('forecast-settings-low-balance-amount'),
              controller: _lowBalanceController,
              label: 'Ngưỡng cảnh báo (₫)',
              keyboardType: TextInputType.number,
              inputFormatters: [ThousandsSeparatorInputFormatter()],
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildQuietHoursCard(
    BuildContext context,
    ForecastSettingsEntity settings,
  ) {
    return _sectionCard(
      title: 'Giờ yên lặng (không gửi cảnh báo)',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _switchTile(
            key: const ValueKey('forecast-settings-use-default-quiet-hours'),
            title:
                'Dùng giờ mặc định hệ thống (${settings.defaultQuietHoursStart}–${settings.defaultQuietHoursEnd})',
            value: _useDefaultQuietHours,
            onChanged: (v) => setState(() => _useDefaultQuietHours = v),
          ),
          if (!_useDefaultQuietHours) ...[
            const SizedBox(height: 8),
            Row(
              children: [
                Expanded(
                  child: GlassTextField(
                    key: const ValueKey('forecast-settings-quiet-start'),
                    controller: _quietStartController,
                    label: 'Bắt đầu (HH:mm)',
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: GlassTextField(
                    key: const ValueKey('forecast-settings-quiet-end'),
                    controller: _quietEndController,
                    label: 'Kết thúc (HH:mm)',
                  ),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildAlertsCard(BuildContext context) {
    return _sectionCard(
      title: 'Cảnh báo dự báo',
      child: _switchTile(
        key: const ValueKey('forecast-settings-alerts-enabled'),
        title:
            'Bật cảnh báo dự báo (số dư thấp, vượt ngân sách, thu nhập trễ...)',
        value: _alertsEnabled,
        onChanged: (v) => setState(() => _alertsEnabled = v),
      ),
    );
  }

  Widget _buildAccountsCard(
    BuildContext context,
    ForecastSettingsEntity settings,
  ) {
    return _sectionCard(
      title: 'Ví tính vào dự báo',
      child: settings.accounts.isEmpty
          ? Text('Chưa có ví nào.', style: GlassTypography.bodySm())
          : Column(
              children: [
                for (final account in settings.accounts)
                  _switchTile(
                    key: ValueKey('forecast-account-switch-${account.id}'),
                    title: account.name,
                    value: account.includeInForecast,
                    onChanged: (v) => _toggleAccount(account.id, v),
                  ),
              ],
            ),
    );
  }

  Widget _reasonChip(String value, String label) {
    final selected = _exclusionReason == value;
    return GestureDetector(
      onTap: () => setState(() => _exclusionReason = value),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        decoration: BoxDecoration(
          color: selected ? GlassColors.activeFill : GlassColors.glassFill,
          borderRadius: GlassRadius.roundedPill,
          border: Border.all(
            color: selected
                ? GlassColors.activeBorder
                : GlassColors.glassBorder,
          ),
        ),
        child: Text(
          label,
          style: GlassTypography.bodyMd(
            color: selected ? GlassColors.activeFg : GlassColors.textSecondary,
          ).copyWith(fontWeight: FontWeight.w600),
        ),
      ),
    );
  }

  Widget _buildExclusionTesterCard(BuildContext context) {
    final result = _exclusionResult;
    final transaction = _exclusionTransaction;
    return _sectionCard(
      title: 'Loại/đưa lại một giao dịch khỏi dự báo',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Số dư không đổi — giao dịch vẫn có thật, chỉ không dùng làm dữ liệu dự báo.',
            style: GlassTypography.bodySm(),
          ),
          const SizedBox(height: 12),
          GestureDetector(
            key: const ValueKey('exclusion-transaction-picker'),
            onTap: _pickExclusionTransaction,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
              decoration: BoxDecoration(
                color: GlassColors.fieldFill,
                borderRadius: GlassRadius.roundedInput,
                border: Border.all(color: GlassColors.fieldBorder),
              ),
              child: Row(
                children: [
                  Icon(
                    LucideIcons.receipt,
                    size: 18,
                    color: GlassColors.textMuted,
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: transaction == null
                        ? Text(
                            'Chọn một giao dịch',
                            style: GlassTypography.bodyMd(
                              color: GlassColors.textMuted,
                            ),
                          )
                        : Text(
                            '${transaction.description.isNotEmpty ? transaction.description : (transaction.merchantName ?? 'Giao dịch')} · ${transaction.formattedAmount}',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: GlassTypography.bodyMd(
                              color: GlassColors.textPrimary,
                            ).copyWith(fontWeight: FontWeight.w600),
                          ),
                  ),
                  Icon(
                    LucideIcons.chevronRight,
                    size: 18,
                    color: GlassColors.textMuted,
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 12),
          Text('Lý do (khi loại)', style: GlassTypography.bodySm()),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              _reasonChip('one_off', _exclusionReasonLabel('one_off')),
              _reasonChip('user_marked', _exclusionReasonLabel('user_marked')),
            ],
          ),
          const SizedBox(height: 14),
          Row(
            children: [
              Expanded(
                child: GlassSecondaryButton(
                  key: const ValueKey('exclude-transaction-button'),
                  label: 'Loại khỏi dự báo',
                  loading: _exclusionBusy,
                  onPressed: transaction == null
                      ? null
                      : () => _submitExclusion(true),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: GlassSecondaryButton(
                  key: const ValueKey('include-transaction-button'),
                  label: 'Đưa lại vào dự báo',
                  loading: _exclusionBusy,
                  onPressed: transaction == null
                      ? null
                      : () => _submitExclusion(false),
                ),
              ),
            ],
          ),
          if (result != null)
            Padding(
              padding: const EdgeInsets.only(top: 12),
              child: Text(
                result.excludeFromForecast
                    ? 'Đã loại khỏi dự báo (${_exclusionReasonLabel(result.reason ?? '')}).'
                    : 'Đã đưa lại vào dự báo.',
                style: GlassTypography.bodySm(
                  color: GlassColors.success,
                ).copyWith(fontWeight: FontWeight.w600),
              ),
            ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final async = ref.watch(forecastSettingsControllerProvider);
    return GlassBackground(
      child: Scaffold(
        backgroundColor: Colors.transparent,
        appBar: glassAppBar(context, title: 'Cài đặt dự báo'),
        body: SafeArea(
          child: async.when(
            loading: () => const Center(child: CircularProgressIndicator()),
            error: (e, __) => Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      errorMessage(e),
                      textAlign: TextAlign.center,
                      style: GlassTypography.bodyMd(color: GlassColors.danger),
                    ),
                    const SizedBox(height: 12),
                    GlassSecondaryButton(
                      label: 'Thử lại',
                      onPressed: () => ref
                          .read(forecastSettingsControllerProvider.notifier)
                          .load(),
                    ),
                  ],
                ),
              ),
            ),
            data: (settings) {
              _syncFrom(settings);
              return ListView(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 32),
                children: [
                  _buildReserveCard(context, settings),
                  const SizedBox(height: 16),
                  _buildLowBalanceCard(context),
                  const SizedBox(height: 16),
                  _buildQuietHoursCard(context, settings),
                  const SizedBox(height: 16),
                  _buildAlertsCard(context),
                  const SizedBox(height: 16),
                  GlassPrimaryButton(
                    key: const ValueKey('forecast-settings-save'),
                    label: 'Lưu cài đặt',
                    loading: _saving,
                    onPressed: _save,
                  ),
                  const SizedBox(height: 16),
                  _buildAccountsCard(context, settings),
                  const SizedBox(height: 16),
                  _buildExclusionTesterCard(context),
                ],
              );
            },
          ),
        ),
      ),
    );
  }
}

/// Sheet chọn một giao dịch (từ danh sách đã tải của [transactionControllerProvider]), có tìm kiếm
/// theo mô tả/nơi nhận/danh mục — thay cho việc bắt người dùng gõ tay UUID giao dịch.
class _TransactionPickerSheet extends ConsumerStatefulWidget {
  const _TransactionPickerSheet();

  @override
  ConsumerState<_TransactionPickerSheet> createState() =>
      _TransactionPickerSheetState();
}

class _TransactionPickerSheetState
    extends ConsumerState<_TransactionPickerSheet> {
  final _search = TextEditingController();
  final _dayFormat = DateFormat('dd/MM/yyyy');

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  bool _matches(TransactionEntity t, String query) {
    if (query.isEmpty) return true;
    final q = query.toLowerCase();
    return t.description.toLowerCase().contains(q) ||
        (t.merchantName?.toLowerCase().contains(q) ?? false) ||
        (t.categoryName?.toLowerCase().contains(q) ?? false);
  }

  @override
  Widget build(BuildContext context) {
    final async = ref.watch(transactionControllerProvider);
    final hasMore = ref.read(transactionControllerProvider.notifier).hasMore;
    final query = _search.text.trim();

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
                        child: Text(
                          'Chọn giao dịch',
                          style: GlassTypography.headlineSm(),
                        ),
                      ),
                    ),
                    IconButton(
                      tooltip: 'Đóng',
                      icon: Icon(
                        LucideIcons.x,
                        size: 20,
                        color: GlassColors.textSecondary,
                      ),
                      onPressed: () => Navigator.of(context).maybePop(),
                    ),
                  ],
                ),
                GlassTextField(
                  key: const ValueKey('exclusion-transaction-search'),
                  controller: _search,
                  hintText: 'Tìm theo mô tả, nơi nhận, danh mục...',
                  prefixIcon: LucideIcons.search,
                  onChanged: (_) => setState(() {}),
                ),
                const SizedBox(height: 12),
                Expanded(
                  child: async.when(
                    loading: () =>
                        const Center(child: CircularProgressIndicator()),
                    error: (e, __) => Center(
                      child: Text(
                        errorMessage(e),
                        style: GlassTypography.bodyMd(),
                      ),
                    ),
                    data: (transactions) {
                      final filtered = transactions
                          .where((t) => _matches(t, query))
                          .toList();
                      if (filtered.isEmpty) {
                        return Center(
                          child: Text(
                            'Không tìm thấy giao dịch nào.',
                            style: GlassTypography.bodyMd(),
                          ),
                        );
                      }
                      return ListView.separated(
                        itemCount:
                            filtered.length +
                            (hasMore && query.isEmpty ? 1 : 0),
                        separatorBuilder: (_, __) =>
                            Divider(height: 1, color: GlassColors.glassBorder),
                        itemBuilder: (_, index) {
                          if (index >= filtered.length) {
                            return Padding(
                              padding: const EdgeInsets.symmetric(vertical: 12),
                              child: Center(
                                child: TextButton(
                                  onPressed: () async {
                                    await ref
                                        .read(
                                          transactionControllerProvider
                                              .notifier,
                                        )
                                        .loadMore();
                                    if (mounted) setState(() {});
                                  },
                                  child: const Text('Tải thêm giao dịch'),
                                ),
                              ),
                            );
                          }
                          final t = filtered[index];
                          return Material(
                            type: MaterialType.transparency,
                            child: ListTile(
                              key: ValueKey(
                                'exclusion-transaction-option-${t.id}',
                              ),
                              contentPadding: EdgeInsets.zero,
                              title: Text(
                                t.description.isNotEmpty
                                    ? t.description
                                    : (t.merchantName ?? 'Giao dịch'),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: GlassTypography.bodyMd(
                                  color: GlassColors.textPrimary,
                                ).copyWith(fontWeight: FontWeight.w600),
                              ),
                              subtitle: Text(
                                '${_dayFormat.format(t.date)}${t.categoryName != null ? ' · ${t.categoryName}' : ''}',
                                style: GlassTypography.bodySm(),
                              ),
                              trailing: Text(
                                t.formattedAmount,
                                style: GlassTypography.labelNumeric(),
                              ),
                              onTap: () => Navigator.of(context).pop(t),
                            ),
                          );
                        },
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
}
