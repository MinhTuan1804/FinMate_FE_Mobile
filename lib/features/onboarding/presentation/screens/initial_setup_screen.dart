import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:finmate/core/format/money.dart';
import 'package:finmate/core/network/api_exceptions.dart';
import 'package:finmate/core/theme/glass/glass_colors.dart';
import 'package:finmate/core/theme/glass/glass_typography.dart';
import 'package:finmate/features/accounts/domain/financial_account.dart';
import 'package:finmate/features/accounts/presentation/controllers/accounts_controller.dart';
import 'package:finmate/features/onboarding/presentation/controllers/onboarding_controller.dart';
import 'package:finmate/features/onboarding/presentation/widgets/flow_step_label.dart';
import 'package:finmate/shared/widgets/glass/glass_background.dart';
import 'package:finmate/shared/widgets/glass/glass_buttons.dart';
import 'package:finmate/shared/widgets/glass/glass_card.dart';
import 'package:finmate/shared/widgets/glass/glass_text_field.dart';

class InitialSetupScreen extends ConsumerStatefulWidget {
  const InitialSetupScreen({super.key});

  @override
  ConsumerState<InitialSetupScreen> createState() => _InitialSetupScreenState();
}

class _InitialSetupScreenState extends ConsumerState<InitialSetupScreen> {
  int _currentStep = 0;

  // Step 2: các ứng dụng theo dõi được chọn (BR-07), lấy từ backend
  final Set<String> _selectedProviderIds = {};

  // Step 3: Thu nhập & số dư ví tiền mặt (BR-08, BR-45)
  final _incomeController = TextEditingController();
  final _cashController = TextEditingController(text: '0');
  final _budgetController = TextEditingController();

  // Số dư ban đầu của từng tài khoản đã chọn ở bước 2 (tạo lười khi vào bước 3).
  final Map<String, TextEditingController> _providerBalanceControllers = {};

  TextEditingController _balanceControllerFor(String providerId) =>
      _providerBalanceControllers.putIfAbsent(providerId, () => TextEditingController());

  @override
  void dispose() {
    for (final c in _providerBalanceControllers.values) {
      c.dispose();
    }
    _incomeController.dispose();
    _cashController.dispose();
    _budgetController.dispose();
    super.dispose();
  }

  bool _isSaving = false;

  void _showError(String message) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message), backgroundColor: GlassColors.danger),
    );
  }

  Future<void> _completeSetup() async {
    if (_isSaving) return;
    final income = parseAmountInput(_incomeController.text);
    if (income == null) {
      _showError('Vui lòng nhập thu nhập hàng tháng hợp lệ.');
      return;
    }
    final cash = _cashController.text.trim().isEmpty
        ? BigInt.zero
        : parseAmountInput(_cashController.text, allowZero: true);
    if (cash == null) {
      _showError('Số dư ví tiền mặt không hợp lệ.');
      return;
    }

    final budgetText = _budgetController.text.trim();
    final budget = budgetText.isEmpty ? null : parseAmountInput(budgetText);
    if (budgetText.isNotEmpty && budget == null) {
      _showError('Ngân sách tháng không hợp lệ.');
      return;
    }

    final providers =
        ref.read(accountProvidersProvider).valueOrNull ??
        const <AccountProviderInfo>[];
    final providerBalances = <String, BigInt>{};
    for (final p in providers.where((p) => _selectedProviderIds.contains(p.id))) {
      final text = _providerBalanceControllers[p.id]?.text.trim() ?? '';
      if (text.isEmpty) continue;
      final v = parseAmountInput(text, allowZero: true);
      if (v == null) {
        _showError('Số dư ${p.displayName} không hợp lệ.');
        return;
      }
      providerBalances[p.id] = v;
    }

    setState(() => _isSaving = true);
    try {
      await ref
          .read(onboardingControllerProvider)
          .complete(
            OnboardingInput(
              monthlyIncomeCents: income.toInt(),
              cashBalanceCents: cash,
              selectedProviders: providers
                  .where((p) => _selectedProviderIds.contains(p.id))
                  .toList(),
              providerBalancesCents: providerBalances,
            ),
          );
      // Cuối chuỗi onboarding bắt buộc: hỏi quyền đọc thông báo 1 lần (§16.4) trước khi sang
      // khảo sát đầu vào (B3) — không đi thẳng '/survey' nữa.
      if (mounted) context.go('/onboarding/notification-permission');
    } catch (e) {
      if (mounted) _showError(errorMessage(e));
    } finally {
      if (mounted) setState(() => _isSaving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    // Tên từng phần đúng với nội dung màn: nguồn theo dõi, thu nhập và số dư. Quyền đọc thông báo chỉ xin MỘT lần, ở màn riêng ngay sau thiết lập này.
    const stepLabels = ['Chọn nguồn theo dõi', 'Thu nhập và số dư'];

    return GlassBackground(
      child: Scaffold(
        backgroundColor: Colors.transparent,
        appBar: AppBar(
          backgroundColor: Colors.transparent,
          elevation: 0,
          title: Text(
            stepLabels[_currentStep],
            style: GlassTypography.headlineSm(),
          ),
          actions: [
            if (_currentStep < 1)
              TextButton(
                onPressed: () => setState(() => _currentStep++),
                child: Text('Bỏ qua', style: GlassTypography.bodyMd(color: GlassColors.textMuted)),
              ),
          ],
        ),
        body: SafeArea(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 24.0),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                FlowStepLabel(step: 1, title: 'Thiết lập ban đầu', detail: 'phần ${_currentStep + 1}/2'),
                ClipRRect(
                  borderRadius: BorderRadius.circular(4),
                  child: LinearProgressIndicator(
                    value: (_currentStep + 1) / 2,
                    backgroundColor: GlassColors.secondarySurface,
                    color: GlassColors.ink,
                    minHeight: 6,
                  ),
                ),
                const SizedBox(height: 24),

                Expanded(child: SingleChildScrollView(child: _buildCurrentStep(context))),

                const SizedBox(height: 16),
                GlassPrimaryButton(
                  label: _currentStep < 1 ? 'Tiếp tục' : 'Hoàn tất & Khám phá FinMate',
                  loading: _isSaving,
                  onPressed: () {
                    if (_currentStep < 1) {
                      setState(() => _currentStep++);
                    } else {
                      _completeSetup();
                    }
                  },
                ),
                const SizedBox(height: 16),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildCurrentStep(BuildContext context) {
    switch (_currentStep) {
      case 0:
        return _buildStep2AppSelection(context);
      case 1:
      default:
        return _buildStep3FinancialInit(context);
    }
  }

  // Bước 2: Chọn ứng dụng theo dõi (BR-07, BR-11)
  Widget _buildStep2AppSelection(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('Chọn nguồn cần theo dõi', style: GlassTypography.headlineMd()),
        const SizedBox(height: 8),
        Text(
          'FinMate chỉ xử lý thông báo từ các ứng dụng bạn chủ động cho phép dưới đây.',
          style: GlassTypography.bodyMd(),
        ),
        const SizedBox(height: 20),
        ref.watch(accountProvidersProvider).when(
              loading: () => const Center(child: Padding(padding: EdgeInsets.all(24), child: CircularProgressIndicator())),
              error: (e, _) => Center(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(errorMessage(e), textAlign: TextAlign.center, style: GlassTypography.bodyMd()),
                    TextButton(
                      onPressed: () => ref.invalidate(accountProvidersProvider),
                      child: const Text('Thử lại'),
                    ),
                  ],
                ),
              ),
              data: (providers) => Column(
                children: providers.map((provider) {
                  final selected = _selectedProviderIds.contains(provider.id);
                  return Padding(
                    padding: const EdgeInsets.only(bottom: 12),
                    child: GlassCard(
                      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                      child: Material(
                        type: MaterialType.transparency,
                        child: SwitchListTile(
                          contentPadding: EdgeInsets.zero,
                          title: Text(provider.displayName, style: GlassTypography.bodyLg().copyWith(fontWeight: FontWeight.w600)),
                          subtitle: Text(provider.type.label, style: GlassTypography.bodySm()),
                          value: selected,
                          activeThumbColor: GlassColors.onInk,
                          activeTrackColor: GlassColors.ink,
                          onChanged: (val) {
                            setState(() {
                              val ? _selectedProviderIds.add(provider.id) : _selectedProviderIds.remove(provider.id);
                            });
                          },
                        ),
                      ),
                    ),
                  );
                }).toList(),
              ),
            ),
      ],
    );
  }

  // Bước 3: Khởi tạo thông tin tài chính (BR-08, BR-45)
  Widget _buildStep3FinancialInit(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('Kế hoạch tài chính tháng', style: GlassTypography.headlineMd()),
        const SizedBox(height: 8),
        Text(
          'Thiết lập thu nhập dự kiến và số dư ví để kích hoạt hệ thống cảnh báo và cố vấn AI.',
          style: GlassTypography.bodyMd(),
        ),
        const SizedBox(height: 24),
        GlassTextField(
          label: 'Thu nhập hàng tháng dự kiến (VND)',
          controller: _incomeController,
          keyboardType: TextInputType.number,
          inputFormatters: [ThousandsSeparatorInputFormatter()],
          prefixIcon: LucideIcons.banknote,
          suffixIcon: const Padding(padding: EdgeInsets.only(right: 16), child: Center(widthFactor: 1, child: Text('₫'))),
        ),
        const SizedBox(height: 6),
        Text(
          'Chỉ cần nhập một lần. Các bước sau sẽ dùng sẵn số này, bạn chỉ phải kiểm lại.',
          key: const ValueKey('setup-income-note'),
          style: GlassTypography.bodySm(color: GlassColors.textSecondary),
        ),
        const SizedBox(height: 20),
        GlassTextField(
          label: 'Số dư ví tiền mặt hiện có (VND)',
          controller: _cashController,
          keyboardType: TextInputType.number,
          inputFormatters: [ThousandsSeparatorInputFormatter()],
          prefixIcon: LucideIcons.wallet,
          suffixIcon: const Padding(padding: EdgeInsets.only(right: 16), child: Center(widthFactor: 1, child: Text('₫'))),
        ),
        // Mỗi tài khoản đã chọn ở bước 2 cũng cần số dư ban đầu; để trống = 0.
        for (final p in (ref.watch(accountProvidersProvider).valueOrNull ?? const <AccountProviderInfo>[])
            .where((p) => _selectedProviderIds.contains(p.id))) ...[
          const SizedBox(height: 20),
          GlassTextField(
            key: ValueKey('setup-balance-${p.id}'),
            label: 'Số dư ${p.displayName} hiện có (VND)',
            controller: _balanceControllerFor(p.id),
            keyboardType: TextInputType.number,
            inputFormatters: [ThousandsSeparatorInputFormatter()],
            prefixIcon: p.type == AccountType.bank ? LucideIcons.landmark : LucideIcons.smartphone,
            suffixIcon: const Padding(padding: EdgeInsets.only(right: 16), child: Center(widthFactor: 1, child: Text('₫'))),
          ),
        ],
      ],
    );
  }
}
