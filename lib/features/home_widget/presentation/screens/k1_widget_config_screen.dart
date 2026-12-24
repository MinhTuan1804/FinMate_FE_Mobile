import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:finmate/core/format/money.dart';
import 'package:finmate/core/theme/app_spacing.dart';
import 'package:finmate/core/theme/glass/glass_colors.dart';
import 'package:finmate/features/accounts/data/accounts_repository.dart';
import 'package:finmate/features/accounts/domain/financial_account.dart';
import 'package:finmate/features/finance_methods/domain/finance_method.dart';
import 'package:finmate/features/finance_methods/presentation/controllers/finance_methods_controller.dart';
import 'package:finmate/features/analytics/presentation/reports_providers.dart';
import 'package:finmate/features/forecast/domain/forecast.dart';
import 'package:finmate/features/forecast/presentation/controllers/forecast_controller.dart';
import 'package:finmate/features/recurring/data/recurring_items_repository.dart';
import 'package:finmate/features/recurring/domain/recurring_item.dart';
import 'package:finmate/features/transactions/data/transaction_repository.dart';
import 'package:finmate/features/transactions/domain/entities/transaction_entity.dart';
import 'package:finmate/features/home_widget/data/widget_config_bridge.dart';
import 'package:finmate/features/home_widget/domain/widget_config.dart';
import 'package:finmate/shared/widgets/glass/glass_background.dart';
import 'package:finmate/core/widgets/async_action_builder.dart';

// autoDispose: rời màn là bỏ, người đăng nhập sau không thấy số liệu của người trước.
final _accountsProvider = FutureProvider.autoDispose<List<FinancialAccount>>(
  (ref) => ref.watch(accountsRepositoryProvider).getAccounts(),
);

/// Giao dịch gần nhất cho khung 4×4 (cùng nguồn `GET /transactions` mới nhất trước như DetailSync.kt).
final _recentTransactionsProvider = FutureProvider.autoDispose<List<TransactionEntity>>((ref) async {
  final page = await ref.watch(transactionRepositoryProvider).getTransactions(limit: 4);
  return page.items;
});

/// Khoản chi định kỳ sắp đến hạn (Outflow, chưa quá hạn, gần nhất trước) — cùng luật `nextUpcoming` của DetailSync.kt.
final _upcomingProvider = FutureProvider.autoDispose<List<RecurringItemEntity>>((ref) async {
  final items = await ref.watch(recurringItemsRepositoryProvider).getItems(status: RecurringStatus.active);
  final today = DateTime.now();
  final start = DateTime(today.year, today.month, today.day);
  final list = items.where((i) => i.direction == RecurringDirection.outflow && !i.nextDueDate.isBefore(start)).toList()
    ..sort((a, b) => a.nextDueDate.compareTo(b.nextDueDate));
  return list;
});

/// Dữ liệu xem trước đã tính từ số liệu thật của người dùng — cùng công thức với các lớp *Sync.kt và Trang chủ
/// (DailySafeSpend.kt): mức an toàn hôm nay do server tính (`safeTodayCents`), vòng tròn = đã chi hôm nay ÷ mức đó,
/// tháng đã vượt mức thì 0 đ và vòng 100%. Giá trị null = chưa có.
class WidgetPreviewData {
  const WidgetPreviewData({
    this.accountLabel,
    this.balance,
    this.perDay,
    this.spent,
    this.income,
    this.percentUsed,
    this.forecastEnd,
    this.spentToday,
    this.overMonth = false,
    this.monthOver,
  });

  final String? accountLabel;
  final BigInt? balance;
  final BigInt? perDay;
  final BigInt? spent;
  final BigInt? income;
  final int? percentUsed;
  final BigInt? forecastEnd;
  final BigInt? spentToday;

  /// Tháng này đã chi vượt mức (không còn gì để chi an toàn).
  final bool overMonth;

  /// Số tiền tháng này đang vượt (spendable âm); null/0 khi chưa vượt.
  final BigInt? monthOver;

  /// "Còn chi được hôm nay" = mức an toàn hôm nay trừ đã chi hôm nay, không âm.
  BigInt get remainingToday {
    final left = (perDay ?? BigInt.zero) - (spentToday ?? BigInt.zero);
    return left < BigInt.zero ? BigInt.zero : left;
  }

  bool get hasBudget => perDay != null;

  /// Đáng báo đỏ: tháng đã vượt, hoặc riêng hôm nay đã chi quá mức an toàn.
  bool get over => hasBudget && (overMonth || (percentUsed ?? 0) >= 100);

  static WidgetPreviewData compute({
    required SpendableEntity spendable,
    List<FinancialAccount>? accounts,
    String? sourceAccountId,
    BigInt? forecastEnd,
    DateTime? now,
  }) {
    final spendableCents = spendable.spendableCents;
    final income = spendable.incomeCents;
    // Cùng điều kiện ẩn số với thẻ "Chi an toàn hôm nay" ở Trang chủ: server không đưa mức hôm nay.
    final safeToday = spendable.safeTodayCents;
    final overMonth = safeToday != null && safeToday <= BigInt.zero;
    final spentToday = spendable.spentTodayCents;

    BigInt? balance;
    String? label;
    if (accounts != null && accounts.isNotEmpty) {
      final picked = sourceAccountId == null ? accounts : accounts.where((a) => a.id == sourceAccountId).toList();
      if (picked.isNotEmpty) {
        balance = picked.fold<BigInt>(BigInt.zero, (sum, a) => sum + a.balanceCents);
        label = sourceAccountId == null ? 'Tất cả tài khoản' : picked.first.name;
      }
    }
    return WidgetPreviewData(
      accountLabel: label,
      balance: balance,
      perDay: safeToday == null ? null : (overMonth ? BigInt.zero : safeToday),
      spent: spendable.spentCents,
      income: income,
      percentUsed: safeToday == null ? 0 : (overMonth ? 100 : (spentToday * BigInt.from(100) ~/ safeToday).toInt()),
      forecastEnd: forecastEnd,
      spentToday: spentToday,
      overMonth: overMonth,
      monthOver: spendableCents != null && spendableCents < BigInt.zero ? -spendableCents : BigInt.zero,
    );
  }
}

/// Màn "Cấu hình Widget FinMate" (k1_widget_config_screen.png).
///
/// Lớp dùng chung — KHÔNG gắn logic riêng cho Activity: hiện tại được native
/// `WidgetConfigActivity` mở làm nội dung duy nhất của 1 Flutter engine riêng (entrypoint
/// `widgetConfigMain`, xem widget_config_main.dart), nhưng không phụ thuộc gì vào việc đó — sau
/// này khi Luồng 7 (Cài đặt/H1) build xong mục "Widget trên màn hình chính", màn này có thể được
/// mở lại y hệt từ trong app (qua [widgetId]/[initialKind] truyền sẵn) để sửa cấu hình đã ghim.
class K1WidgetConfigScreen extends ConsumerStatefulWidget {
  const K1WidgetConfigScreen({
    super.key,
    required this.bridge,
    this.widgetId,
    this.initialKind,
    this.initialConfig,
    this.editAllPinned = false,
  });

  final WidgetConfigBridge bridge;

  /// Truyền sẵn khi mở lại từ trong app (Cài đặt) theo đúng 1 instance; null = tự hỏi native (lần
  /// ghim đầu, qua OS). Bỏ qua khi [editAllPinned] true.
  final int? widgetId;
  final HomeWidgetKind? initialKind;
  final WidgetConfig? initialConfig;

  /// true = mở từ Cài đặt (profile_screen.dart) không qua WidgetConfigActivity native, nên không có
  /// sẵn 1 appWidgetId cụ thể — lúc lưu áp dụng cấu hình cho TẤT CẢ widget đang ghim của
  /// [initialKind] (xem WidgetConfigBridge.getPinnedWidgetIds), không hỏi native getWidgetId/
  /// getWidgetKind (không có Activity nào đứng sau trả lời).
  final bool editAllPinned;

  @override
  ConsumerState<K1WidgetConfigScreen> createState() => _K1WidgetConfigScreenState();
}

class _K1WidgetConfigScreenState extends ConsumerState<K1WidgetConfigScreen> {
  int? _widgetId;
  HomeWidgetKind _previewKind = HomeWidgetKind.overview;
  bool _loadingWidgetId = true;

  late WidgetConfig _config;

  @override
  void initState() {
    super.initState();
    _config = widget.initialConfig ?? const WidgetConfig();
    _previewKind = widget.initialKind ?? HomeWidgetKind.overview;
    _resolveWidget();
  }

  Future<void> _resolveWidget() async {
    if (widget.editAllPinned) {
      // Đang sửa widget ĐÃ ghim (không phải ghim mới) — đọc cấu hình đã lưu của 1 id bất kỳ đang
      // ghim để công tắc khởi tạo đúng trạng thái thật, không phải luôn mặc định (WidgetConfig()).
      final kind = widget.initialKind ?? _previewKind;
      final pinnedIds = await widget.bridge.getPinnedWidgetIds(kind);
      final config = pinnedIds.isNotEmpty ? await widget.bridge.loadConfig(pinnedIds.first) : _config;
      if (!mounted) return;
      setState(() {
        _widgetId = widget.widgetId;
        _config = config;
        _loadingWidgetId = false;
      });
      return;
    }
    if (widget.widgetId != null) {
      setState(() {
        _widgetId = widget.widgetId;
        _loadingWidgetId = false;
      });
      return;
    }
    final id = await widget.bridge.getWidgetId();
    final kind = await widget.bridge.getWidgetKind();
    if (!mounted) return;
    setState(() {
      _widgetId = id;
      _previewKind = kind;
      _loadingWidgetId = false;
    });
  }

  Future<void> _onDone() async {
    final kind = widget.initialKind ?? _previewKind;
    if (widget.editAllPinned) {
      final ids = await widget.bridge.getPinnedWidgetIds(kind);
      await widget.bridge.saveConfig(ids, kind, _config);
    } else if (_widgetId != null) {
      await widget.bridge.saveConfig([_widgetId!], kind, _config);
    }
    await widget.bridge.finishConfig(accepted: true);
    if (mounted) Navigator.of(context).maybePop();
  }

  Future<void> _onClose() async {
    await widget.bridge.finishConfig(accepted: false);
    if (mounted) Navigator.of(context).maybePop();
  }

  @override
  Widget build(BuildContext context) {
    if (_loadingWidgetId) {
      return GlassBackground(
        child: Scaffold(
          backgroundColor: Colors.transparent,
          body: Center(child: CircularProgressIndicator(color: GlassColors.ink)),
        ),
      );
    }

    return GlassBackground(
      child: Scaffold(
        backgroundColor: Colors.transparent,
        appBar: AppBar(
          backgroundColor: Colors.transparent,
          elevation: 0,
          scrolledUnderElevation: 0,
          leading: IconButton(
            tooltip: 'Đóng',
            icon: Icon(LucideIcons.x, color: GlassColors.textPrimary),
            onPressed: _onClose,
          ),
          title: Text(
            'Cấu hình Widget FinMate',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(color: GlassColors.textPrimary, fontSize: 18, fontWeight: FontWeight.w700),
          ),
          actions: [
            Padding(
              padding: const EdgeInsets.only(right: AppSpacing.lg),
              child: AsyncActionBuilder(
                onPressed: _onDone,
                builder: (_, onTap, running) => FilledButton(
                  style: FilledButton.styleFrom(
                    backgroundColor: GlassColors.ink,
                    foregroundColor: GlassColors.onInk,
                    shape: const StadiumBorder(),
                  ),
                  onPressed: onTap,
                  child: running ? const ButtonLoadingIndicator() : const Text('Hoàn tất'),
                ),
              ),
            ),
          ],
        ),
        body: SafeArea(
          child: ListView(
            padding: const EdgeInsets.all(AppSpacing.lg),
            children: [
              _SizeSection(selected: _previewKind, onSelected: (k) => setState(() => _previewKind = k)),
              const SizedBox(height: AppSpacing.xl),
              _PreviewSection(kind: _previewKind, config: _config),
              const SizedBox(height: AppSpacing.xl),
              _PrivacySection(
                config: _config,
                onChanged: (c) => setState(() => _config = c),
              ),
              const SizedBox(height: AppSpacing.xl),
              _SourceAccountSection(
                selectedAccountId: _config.sourceAccountId,
                onSelected: (id) => setState(() => _config = _config.copyWith(sourceAccountId: () => id)),
              ),
              const SizedBox(height: AppSpacing.xl),
              _RefreshModeSection(
                mode: _config.refreshMode,
                onChanged: (m) => setState(() => _config = _config.copyWith(refreshMode: m)),
              ),
              const SizedBox(height: AppSpacing.xl),
              const _TipCard(),
            ],
          ),
        ),
      ),
    );
  }
}

TextStyle _title() => TextStyle(fontWeight: FontWeight.w700, fontSize: 16, color: GlassColors.textPrimary);

/// Thẻ kính dùng chung cho mọi khối của màn (nền/viền theo GlassColors, tự đổi sáng/tối).
class _Panel extends StatelessWidget {
  const _Panel({required this.child, this.padding = const EdgeInsets.all(AppSpacing.md)});

  final Widget child;
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: padding,
      decoration: BoxDecoration(
        color: GlassColors.glassFill,
        borderRadius: AppSpacing.roundedLarge,
        border: Border.all(color: GlassColors.glassBorder),
      ),
      child: child,
    );
  }
}

class _SizeSection extends StatelessWidget {
  const _SizeSection({required this.selected, required this.onSelected});

  final HomeWidgetKind selected;
  final ValueChanged<HomeWidgetKind> onSelected;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(child: Text('Chọn kích thước tiện ích', style: _title())),
            const SizedBox(width: AppSpacing.sm),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
              decoration: BoxDecoration(color: GlassColors.secondarySurface, borderRadius: AppSpacing.roundedPill),
              child: Text('iOS & Android', style: TextStyle(fontSize: 11, color: GlassColors.textSecondary)),
            ),
          ],
        ),
        const SizedBox(height: AppSpacing.md),
        Row(
          children: [
            Expanded(
              child: _SizeCard(
                icon: LucideIcons.square,
                title: '2 × 1',
                subtitle: 'Hôm nay',
                hint: 'Còn chi được hôm nay',
                selected: selected == HomeWidgetKind.safeSpend,
                onTap: () => onSelected(HomeWidgetKind.safeSpend),
              ),
            ),
            const SizedBox(width: AppSpacing.sm),
            Expanded(
              child: _SizeCard(
                icon: LucideIcons.rectangleHorizontal,
                title: '4 × 2',
                subtitle: 'Ghi nhanh',
                hint: 'Số dư & 2 nút',
                badge: 'Khuyến dùng',
                selected: selected == HomeWidgetKind.overview,
                onTap: () => onSelected(HomeWidgetKind.overview),
              ),
            ),
            const SizedBox(width: AppSpacing.sm),
            Expanded(
              child: _SizeCard(
                icon: LucideIcons.layoutDashboard,
                title: '4 × 4',
                subtitle: 'Tổng quan',
                hint: 'Số liệu cả ngày',
                selected: selected == HomeWidgetKind.detail,
                onTap: () => onSelected(HomeWidgetKind.detail),
              ),
            ),
          ],
        ),
      ],
    );
  }
}

class _SizeCard extends StatelessWidget {
  const _SizeCard({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.hint,
    required this.selected,
    required this.onTap,
    this.badge,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final String hint;
  final bool selected;
  final String? badge;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      selected: selected,
      label: 'Cỡ $title, $subtitle',
      child: InkWell(
        onTap: onTap,
        borderRadius: AppSpacing.roundedLarge,
        child: Stack(
          clipBehavior: Clip.none,
          alignment: Alignment.topCenter,
          children: [
            Container(
              width: double.infinity,
              margin: const EdgeInsets.only(top: 10),
              padding: const EdgeInsets.symmetric(vertical: AppSpacing.md, horizontal: AppSpacing.sm),
              decoration: BoxDecoration(
                color: GlassColors.glassFill,
                borderRadius: AppSpacing.roundedLarge,
                border: Border.all(color: selected ? GlassColors.ink : GlassColors.glassBorder, width: selected ? 2 : 1),
              ),
              child: Column(
                children: [
                  CircleAvatar(
                    radius: 18,
                    backgroundColor: GlassColors.secondarySurface,
                    child: Icon(icon, size: 18, color: GlassColors.textPrimary),
                  ),
                  const SizedBox(height: AppSpacing.sm),
                  Text(title, style: TextStyle(fontWeight: FontWeight.w700, color: GlassColors.textPrimary)),
                  Text(
                    subtitle,
                    textAlign: TextAlign.center,
                    style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: GlassColors.textPrimary),
                  ),
                  Text(
                    hint,
                    textAlign: TextAlign.center,
                    style: TextStyle(fontSize: 12, color: GlassColors.textSecondary),
                  ),
                ],
              ),
            ),
            if (badge != null)
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                decoration: BoxDecoration(color: GlassColors.ink, borderRadius: AppSpacing.roundedPill),
                child: Text(badge!, style: TextStyle(fontSize: 11, color: GlassColors.onInk)),
              ),
          ],
        ),
      ),
    );
  }
}

class _PreviewSection extends ConsumerWidget {
  const _PreviewSection({required this.kind, required this.config});

  final HomeWidgetKind kind;
  final WidgetConfig config;

  String get _sizeLabel => switch (kind) {
        HomeWidgetKind.safeSpend => '2×1',
        HomeWidgetKind.overview => '4×2',
        HomeWidgetKind.detail => '4×4',
      };

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final spendable = ref.watch(spendableProvider);
    final accounts = kind == HomeWidgetKind.safeSpend ? null : ref.watch(_accountsProvider);
    // Dự báo chỉ làm đẹp thêm cho 4×4: lỗi/đang tải thì hiện "—", không chặn cả xem trước.
    final forecast = kind == HomeWidgetKind.detail ? ref.watch(cashflowForecastProvider) : null;

    Widget body;
    final failed = spendable.hasError ? spendable : (accounts?.hasError ?? false) ? accounts : null;
    if (failed != null && !(failed.hasValue)) {
      body = _PreviewMessage(
        icon: LucideIcons.triangleAlert,
        text: 'Không tải được dữ liệu xem trước.',
        actionLabel: 'Thử lại',
        onAction: () {
          ref.invalidate(spendableProvider);
          ref.invalidate(_accountsProvider);
          ref.invalidate(cashflowForecastProvider);
        },
      );
    } else if (!spendable.hasValue || (accounts != null && !accounts.hasValue)) {
      body = const _PreviewMessage(loading: true, text: 'Đang tải dữ liệu xem trước…');
    } else {
      final data = WidgetPreviewData.compute(
        spendable: spendable.requireValue,
        accounts: accounts?.valueOrNull,
        sourceAccountId: config.sourceAccountId,
        forecastEnd: forecast?.valueOrNull?.endBalanceCents,
      );
      body = switch (kind) {
        HomeWidgetKind.safeSpend => _SafeSpendPreview(data: data, config: config),
        HomeWidgetKind.overview => _OverviewPreview(data: data, config: config),
        HomeWidgetKind.detail => _DetailPreview(data: data, config: config, forecast: forecast?.valueOrNull),
      };
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(child: Text('Xem trước tương tác thực tế', style: _title())),
            Text('Cỡ $_sizeLabel', style: TextStyle(fontSize: 12, color: GlassColors.textSecondary)),
          ],
        ),
        const SizedBox(height: AppSpacing.md),
        body,
      ],
    );
  }
}

String _vnd(BigInt? v) => v == null ? '—' : formatVnd(v);

/// Khung hiển thị 1 trạng thái không có số (đang tải / lỗi) trong vùng xem trước.
class _PreviewMessage extends StatelessWidget {
  const _PreviewMessage({required this.text, this.loading = false, this.icon, this.actionLabel, this.onAction});

  final String text;
  final bool loading;
  final IconData? icon;
  final String? actionLabel;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) {
    return _Panel(
      padding: const EdgeInsets.all(AppSpacing.lg),
      child: Row(
        children: [
          if (loading)
            SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2, color: GlassColors.ink))
          else if (icon != null)
            Icon(icon, size: 18, color: GlassColors.warning),
          const SizedBox(width: AppSpacing.sm),
          Expanded(child: Text(text, style: TextStyle(fontSize: 13, color: GlassColors.textSecondary))),
          if (actionLabel != null) TextButton(onPressed: onAction, child: Text(actionLabel!)),
        ],
      ),
    );
  }
}

/// Bảng màu thẻ widget thật (SafeSpendColors): sáng/tối theo hệ thống, không phải màu kính của app.
class _WidgetPalette {
  _WidgetPalette() : dark = GlassColors.dark;

  final bool dark;
  Color _p(int day, int night) => Color(dark ? night : day);
  late final cardBg = _p(0xFFF8FAFC, 0xFF1E293B);
  late final textPrimary = _p(0xFF0F172A, 0xFFF1F5F9);
  late final textSecondary = _p(0xFF64748B, 0xFF94A3B8);
  late final chipBg = _p(0xFFE2E8F0, 0xFF334155);
  late final onPrimary = _p(0xFFF8FAFC, 0xFF0F172A);
  static const caution = Color(0xFFF59E0B);
  static const over = Color(0xFFDC2626);
}

/// Số tiền rút gọn như `formatVndShort` của SafeSpendWidget.kt: từ 1 triệu ghi "10,9 tr" / "2,3 tỷ", dưới đó ghi đủ.
String _vndShort(BigInt v) {
  final abs = v.abs();
  String one(double x) {
    final t = x.toStringAsFixed(1);
    return (t.endsWith('.0') ? t.substring(0, t.length - 2) : t).replaceAll('.', ',');
  }

  if (abs >= BigInt.from(1000000000)) return '${one(v.toDouble() / 1e9)} tỷ';
  if (abs >= BigInt.from(1000000)) return '${one(v.toDouble() / 1e6)} tr';
  return formatVnd(v);
}

/// W1 "Hôm nay" (2×1) — dựng lại SafeSpendWidget.kt.
class _SafeSpendPreview extends StatelessWidget {
  const _SafeSpendPreview({required this.data, required this.config});

  final WidgetPreviewData data;
  final WidgetConfig config;

  @override
  Widget build(BuildContext context) {
    final c = _WidgetPalette();
    final over = data.over;
    final caution = !over && (data.percentUsed ?? 0) >= 80;
    final Widget body;
    if (!data.hasBudget) {
      body = Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Chưa có mức chi an toàn', maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: c.textPrimary)),
          Text('Mở app để xem', maxLines: 1, style: TextStyle(fontSize: 10, color: c.textSecondary)),
        ],
      );
    } else {
      final label = data.overMonth
          ? 'Vượt mức tháng này'
          : over
              ? 'Quá mức an toàn hôm nay'
              : 'Còn lại hôm nay · đã dùng ${data.percentUsed ?? 0}%';
      final big = data.overMonth
          ? ((data.monthOver ?? BigInt.zero) > BigInt.zero ? 'Vượt ${_vndShort(data.monthOver!)}' : 'Hết mức')
          : _vndShort(data.remainingToday);
      body = Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(children: [
            Icon(over ? LucideIcons.triangleAlert : LucideIcons.shieldCheck, size: 12, color: c.textSecondary),
            const SizedBox(width: 4),
            Flexible(child: Text(label, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 10, color: c.textSecondary))),
          ]),
          Text(
            big,
            maxLines: 1,
            style: TextStyle(fontSize: 24, fontWeight: FontWeight.w700, color: over ? _WidgetPalette.over : (caution ? _WidgetPalette.caution : c.textPrimary)),
          ),
        ],
      );
    }
    return Align(
      alignment: Alignment.centerLeft,
      child: Container(
        width: 170,
        height: 74,
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        alignment: Alignment.centerLeft,
        decoration: BoxDecoration(color: c.cardBg, borderRadius: BorderRadius.circular(20)),
        child: ExcludeSemantics(child: body),
      ),
    );
  }
}

/// W2 "Ghi nhanh" (4×2) — dựng lại OverviewWidget.kt: đầu thẻ, số dư các ví, hai nút Chat / Quét QR và giờ cập nhật.
class _OverviewPreview extends StatelessWidget {
  const _OverviewPreview({required this.data, required this.config});

  final WidgetPreviewData data;
  final WidgetConfig config;

  @override
  Widget build(BuildContext context) {
    final c = _WidgetPalette();
    final hasAccount = data.balance != null;
    Widget pill(String label, {required bool filled}) => Expanded(
          child: Container(
            padding: const EdgeInsets.symmetric(vertical: 8),
            alignment: Alignment.center,
            decoration: BoxDecoration(color: filled ? c.textPrimary : c.chipBg, borderRadius: BorderRadius.circular(10)),
            child: Text(label, maxLines: 1, style: TextStyle(fontSize: 11, fontWeight: FontWeight.w500, color: filled ? c.onPrimary : c.textPrimary)),
          ),
        );
    final now = TimeOfDay.now();
    final time = '${now.hour.toString().padLeft(2, '0')}:${now.minute.toString().padLeft(2, '0')}';
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(color: c.cardBg, borderRadius: BorderRadius.circular(20)),
      child: ExcludeSemantics(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(children: [
              Icon(LucideIcons.sparkles, size: 14, color: c.textSecondary),
              const SizedBox(width: 6),
              Expanded(
                child: Text('FinMate • ${data.accountLabel ?? 'Tất cả tài khoản'}', maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 11, color: c.textSecondary)),
              ),
            ]),
            const SizedBox(height: 6),
            Text('SỐ DƯ CÁC VÍ', style: TextStyle(fontSize: 10, color: c.textSecondary)),
            Text(_vnd(data.balance), maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 22, fontWeight: FontWeight.w700, color: c.textPrimary)),
            if (!hasAccount) Text('Chưa có tài khoản — khung xem trước, không phải số thật.', style: TextStyle(fontSize: 9, fontStyle: FontStyle.italic, color: c.textSecondary)),
            const SizedBox(height: 12),
            Row(children: [pill('Chat', filled: false), const SizedBox(width: 8), pill('Quét QR', filled: true)]),
            const SizedBox(height: 4),
            Text('Cập nhật $time', style: TextStyle(fontSize: 9, color: c.textSecondary)),
          ],
        ),
      ),
    );
  }
}

/// Widget "Tổng quan" (4×4) — dựng lại đúng bố cục DetailWidget.kt (Glance): đầu thẻ, thẻ số dư + vòng tròn, dòng đã chi/đã thu,
/// thẻ dự báo có biểu đồ, giao dịch vừa ghi nhận, sắp đến hạn và thanh nút dưới. Widget thật luôn là thẻ sáng/tối theo hệ thống
/// (SafeSpendColors), nên khung này dùng đúng bảng màu đó thay vì màu kính của app.
class _DetailPreview extends ConsumerWidget {
  const _DetailPreview({required this.data, required this.config, this.forecast});

  final WidgetPreviewData data;
  final WidgetConfig config;
  final CashflowForecastEntity? forecast;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final dark = GlassColors.dark;
    Color pick(int day, int night) => Color(dark ? night : day);
    final cardBg = pick(0xFFF8FAFC, 0xFF1E293B);
    final softBg = pick(0xFFEEF2F7, 0xFF283548);
    final textPrimary = pick(0xFF0F172A, 0xFFF1F5F9);
    final textSecondary = pick(0xFF64748B, 0xFF94A3B8);
    final chipBg = pick(0xFFE2E8F0, 0xFF334155);
    const safe = Color(0xFF16A34A);
    const caution = Color(0xFFF59E0B);
    const over = Color(0xFFDC2626);

    TextStyle t(double size, {Color? color, FontWeight weight = FontWeight.w400}) =>
        TextStyle(fontSize: size, color: color ?? textSecondary, fontWeight: weight);

    // Đã chi / đã thu của tháng: cùng nguồn `monthly-summary` (lọc theo nguồn tiền đã chọn) như widget thật.
    final month = ref.watch(monthlySummaryForAccountProvider(config.sourceAccountId)).valueOrNull;
    final source = config.sourceAccountId;
    final recent = (ref.watch(_recentTransactionsProvider).valueOrNull ?? const <TransactionEntity>[]).where((tx) => source == null || tx.accountId == source).toList();
    final upcomingAll = ref.watch(_upcomingProvider).valueOrNull ?? const <RecurringItemEntity>[];
    final upcoming = upcomingAll.take(2).toList();
    final recentShown = recent.take(upcoming.isEmpty ? 3 : 2).toList();

    final remaining = data.remainingToday;
    final chip = !data.hasBudget
        ? null
        : data.overMonth
            ? ((data.monthOver ?? BigInt.zero) > BigInt.zero ? 'Vượt ${_vnd(data.monthOver)} tháng này' : 'Hết mức hôm nay')
            : data.over
                ? 'Hôm nay đã quá mức an toàn'
                : 'Còn chi được ${_vnd(remaining)} hôm nay';
    final ringColor = data.over ? over : ((data.percentUsed ?? 0) >= 80 ? caution : safe);
    final percent = (data.percentUsed ?? 0).clamp(0, 100);

    final (confLabel, confBg, confFg) = switch (forecast?.confidence.toLowerCase()) {
      'high' => ('Tin cậy: Cao', pick(0xFFDCFCE7, 0xFF14532D), const Color(0xFF15803D)),
      'medium' || 'normal' => ('Tin cậy: Vừa', pick(0xFFFEF3C7, 0xFF78350F), const Color(0xFFB45309)),
      'low' => ('Tin cậy: Thấp', pick(0xFFFEE2E2, 0xFF7F1D1D), const Color(0xFFB91C1C)),
      _ => ('', Colors.transparent, Colors.transparent),
    };
    final to = forecast?.to;
    final forecastTitle = to == null ? 'DỰ BÁO CUỐI THÁNG' : 'DỰ BÁO ĐẾN ${_dm(to)}';

    Widget roundIcon(IconData icon) => Container(
          width: 34,
          height: 34,
          margin: const EdgeInsets.only(left: 6),
          decoration: BoxDecoration(color: chipBg, shape: BoxShape.circle),
          child: Icon(icon, size: 16, color: textPrimary),
        );

    return ExcludeSemantics(
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        decoration: BoxDecoration(color: cardBg, borderRadius: BorderRadius.circular(20), border: Border.all(color: GlassColors.glassBorder)),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  width: 28,
                  height: 28,
                  decoration: BoxDecoration(color: textPrimary, shape: BoxShape.circle),
                  child: Icon(LucideIcons.wallet, size: 15, color: cardBg),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('FinMate', maxLines: 1, style: t(14, color: textPrimary, weight: FontWeight.w700)),
                      Text(data.accountLabel ?? 'Tất cả tài khoản', maxLines: 1, overflow: TextOverflow.ellipsis, style: t(10)),
                    ],
                  ),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                  decoration: BoxDecoration(color: softBg, borderRadius: BorderRadius.circular(12)),
                  child: Text(_hm(DateTime.now()), style: t(10)),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(color: softBg, borderRadius: BorderRadius.circular(14)),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('TỔNG SỐ DƯ CÁC VÍ', maxLines: 1, style: t(9)),
                        FittedBox(fit: BoxFit.scaleDown, alignment: Alignment.centerLeft, child: Text(_vnd(data.balance), style: t(22, color: textPrimary, weight: FontWeight.w700))),
                        if (chip != null)
                          Padding(
                            padding: const EdgeInsets.only(top: 3),
                            child: Container(
                              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                              decoration: BoxDecoration(color: data.over ? pick(0xFFFEE2E2, 0xFF7F1D1D) : pick(0xFFDCFCE7, 0xFF14532D), borderRadius: BorderRadius.circular(8)),
                              child: Text(chip, maxLines: 1, overflow: TextOverflow.ellipsis, style: t(9, color: data.over ? const Color(0xFFB91C1C) : const Color(0xFF15803D), weight: FontWeight.w500)),
                            ),
                          ),
                      ],
                    ),
                  ),
                  if (data.hasBudget) ...[
                    const SizedBox(width: 6),
                    SizedBox(
                      width: 54,
                      height: 54,
                      child: Stack(
                        alignment: Alignment.center,
                        children: [
                          SizedBox.expand(child: CircularProgressIndicator(value: percent / 100, strokeWidth: 5, color: ringColor, backgroundColor: ringColor.withValues(alpha: 0.16))),
                          Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text('$percent%', style: t(12, color: textPrimary, weight: FontWeight.w700)),
                              Text('hôm nay', style: t(7)),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ],
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Row(
                children: [
                  Expanded(child: Text('Đã chi tháng này: ${_vnd(month?.totalSpentCents ?? data.spent ?? BigInt.zero)}', maxLines: 1, overflow: TextOverflow.ellipsis, style: t(10))),
                  Text('Đã thu: ${_vnd(month?.totalIncomeCents ?? BigInt.zero)}', maxLines: 1, style: t(10)),
                ],
              ),
            ),
            Container(
              margin: const EdgeInsets.only(top: 6),
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
              decoration: BoxDecoration(color: softBg, borderRadius: BorderRadius.circular(14)),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Flexible(child: Text(forecastTitle, maxLines: 1, overflow: TextOverflow.ellipsis, style: t(9))),
                            if (confLabel.isNotEmpty) ...[
                              const SizedBox(width: 6),
                              Container(
                                padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
                                decoration: BoxDecoration(color: confBg, borderRadius: BorderRadius.circular(8)),
                                child: Text(confLabel, maxLines: 1, style: t(8, color: confFg, weight: FontWeight.w500)),
                              ),
                            ],
                          ],
                        ),
                        FittedBox(fit: BoxFit.scaleDown, alignment: Alignment.centerLeft, child: Text(_vnd(data.forecastEnd), style: t(17, color: textPrimary, weight: FontWeight.w700))),
                      ],
                    ),
                  ),
                  const SizedBox(width: 6),
                  SizedBox(
                    width: 84,
                    height: 30,
                    child: CustomPaint(painter: _SparklinePainter([for (final d in forecast?.days ?? const <CashflowDayEntity>[]) d.expectedBalanceCents.toDouble()], const Color(0xFF4F6FA8))),
                  ),
                ],
              ),
            ),
            if (recentShown.isNotEmpty) ...[
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Row(
                  children: [
                    Expanded(child: Text('GIAO DỊCH VỪA GHI NHẬN', maxLines: 1, style: t(9))),
                    Text('Chi tiết', style: t(10, color: textPrimary, weight: FontWeight.w500)),
                  ],
                ),
              ),
              for (final tx in recentShown)
                Container(
                  margin: const EdgeInsets.only(top: 3),
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                  decoration: BoxDecoration(color: softBg, borderRadius: BorderRadius.circular(10)),
                  child: Row(
                    children: [
                      Container(
                        width: 24,
                        height: 24,
                        alignment: Alignment.center,
                        decoration: BoxDecoration(color: (tx.type == TransactionType.income ? safe : over).withValues(alpha: 0.12), shape: BoxShape.circle),
                        child: Text(
                          tx.description.trim().isEmpty ? '?' : tx.description.trim().characters.first.toUpperCase(),
                          style: t(11, color: tx.type == TransactionType.income ? safe : over, weight: FontWeight.w700),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(tx.description.trim().isEmpty ? (tx.merchantName ?? 'Giao dịch') : tx.description, maxLines: 1, overflow: TextOverflow.ellipsis, style: t(11, color: textPrimary, weight: FontWeight.w500)),
                            Text('${tx.categoryName ?? 'Khác'} • ${_when(tx.date)}', maxLines: 1, overflow: TextOverflow.ellipsis, style: t(9)),
                          ],
                        ),
                      ),
                      Text('${tx.type == TransactionType.income ? '+' : '-'}${_vnd(tx.amountCents)}', maxLines: 1, style: t(11, color: tx.type == TransactionType.income ? safe : over, weight: FontWeight.w500)),
                    ],
                  ),
                ),
            ],
            if (upcoming.isNotEmpty) ...[
              Padding(padding: const EdgeInsets.only(top: 6), child: Text('SẮP ĐẾN HẠN', style: t(9))),
              for (final item in upcoming)
                Builder(builder: (_) {
                  final days = _daysUntil(item.nextDueDate);
                  final color = days >= 0 && days <= 3 ? caution : textPrimary;
                  return Padding(
                    padding: const EdgeInsets.symmetric(vertical: 1),
                    child: Row(
                      children: [
                        Expanded(child: Text('${item.name} • ${_dueLabel(item.nextDueDate, days)}', maxLines: 1, overflow: TextOverflow.ellipsis, style: t(10, color: color))),
                        Text(_vnd(item.amountCents), maxLines: 1, style: t(10, color: color, weight: FontWeight.w500)),
                      ],
                    ),
                  );
                }),
            ],
            const SizedBox(height: 6),
            Row(
              children: [
                Expanded(
                  child: Container(
                    padding: const EdgeInsets.symmetric(vertical: 9),
                    decoration: BoxDecoration(color: textPrimary, borderRadius: BorderRadius.circular(18)),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(LucideIcons.sparkles, size: 14, color: cardBg),
                        const SizedBox(width: 6),
                        Flexible(child: Text('Hỏi FinMate', maxLines: 1, overflow: TextOverflow.ellipsis, style: t(12, color: cardBg, weight: FontWeight.w500))),
                      ],
                    ),
                  ),
                ),
                roundIcon(LucideIcons.mic),
                roundIcon(LucideIcons.camera),
                roundIcon(LucideIcons.qrCode),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

String _dm(DateTime d) => '${d.day.toString().padLeft(2, '0')}/${d.month.toString().padLeft(2, '0')}';

String _hm(DateTime d) => '${d.hour.toString().padLeft(2, '0')}:${d.minute.toString().padLeft(2, '0')}';

/// Giờ cho giao dịch hôm nay, "Hôm qua", còn lại "26/11" — như formatWhen của DetailWidget.kt.
String _when(DateTime d) {
  final now = DateTime.now();
  final local = d.toLocal();
  bool same(DateTime a, DateTime b) => a.year == b.year && a.month == b.month && a.day == b.day;
  if (same(local, now)) return _hm(local);
  if (same(local, now.subtract(const Duration(days: 1)))) return 'Hôm qua';
  return _dm(local);
}

int _daysUntil(DateTime due) {
  final now = DateTime.now();
  return DateTime(due.year, due.month, due.day).difference(DateTime(now.year, now.month, now.day)).inDays;
}

/// Gần hạn thì nói bằng chữ ("Hôm nay", "Ngày mai", "Còn 3 ngày"), xa hơn ghi ngày "17/12" — như dueLabel của DetailWidget.kt.
String _dueLabel(DateTime due, int days) {
  if (days == 0) return 'Hôm nay';
  if (days == 1) return 'Ngày mai';
  if (days >= 2 && days <= 7) return 'Còn $days ngày';
  return _dm(due);
}

/// Đường biểu đồ nhỏ không trục, giống Sparkline.kt: chuỗi số dư dự kiến, chấm ở điểm cuối; chưa có chuỗi thì đường phẳng.
class _SparklinePainter extends CustomPainter {
  _SparklinePainter(this.values, this.color);

  final List<double> values;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final stroke = size.height * 0.07;
    final pad = stroke * 1.6;
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = stroke
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..color = color;
    if (values.length < 2) {
      canvas.drawLine(Offset(pad, size.height / 2), Offset(size.width - pad, size.height / 2), paint);
      return;
    }
    final min = values.reduce((a, b) => a < b ? a : b);
    final max = values.reduce((a, b) => a > b ? a : b);
    final span = (max - min) <= 0 ? 1.0 : (max - min);
    final w = size.width - 2 * pad;
    final h = size.height - 2 * pad;
    final path = Path();
    var last = Offset.zero;
    for (var i = 0; i < values.length; i++) {
      final p = Offset(pad + w * i / (values.length - 1), pad + h * (1 - (values[i] - min) / span));
      i == 0 ? path.moveTo(p.dx, p.dy) : path.lineTo(p.dx, p.dy);
      last = p;
    }
    canvas.drawPath(path, paint);
    canvas.drawCircle(last, stroke * 1.4, Paint()..color = color);
  }

  @override
  bool shouldRepaint(_SparklinePainter old) => old.values != values || old.color != color;
}

class _PrivacySection extends StatelessWidget {
  const _PrivacySection({required this.config, required this.onChanged});

  final WidgetConfig config;
  final ValueChanged<WidgetConfig> onChanged;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('Tùy chọn hiển thị & Riêng tư', style: _title()),
        const SizedBox(height: AppSpacing.md),
        _SwitchTile(
          title: 'Gợi ý thông minh từ FinMate AI',
          subtitle: 'Hiển thị cảnh báo trực quan khi chi tiêu vượt 80% định mức an toàn.',
          value: config.aiSuggestionsEnabled,
          onChanged: (v) => onChanged(config.copyWith(aiSuggestionsEnabled: v)),
        ),
      ],
    );
  }
}

class _SwitchTile extends StatelessWidget {
  const _SwitchTile({required this.title, required this.subtitle, required this.value, required this.onChanged});

  final String title;
  final String subtitle;
  final bool value;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    return _Panel(
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: TextStyle(fontWeight: FontWeight.w600, fontSize: 13, color: GlassColors.textPrimary)),
                const SizedBox(height: 2),
                Text(subtitle, style: TextStyle(fontSize: 12, color: GlassColors.textSecondary)),
              ],
            ),
          ),
          Switch(
            value: value,
            onChanged: onChanged,
            activeTrackColor: GlassColors.ink,
            activeThumbColor: GlassColors.onInk,
          ),
        ],
      ),
    );
  }
}

class _SourceAccountSection extends ConsumerWidget {
  const _SourceAccountSection({required this.selectedAccountId, required this.onSelected});

  final String? selectedAccountId;
  final ValueChanged<String?> onSelected;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final accountsAsync = ref.watch(_accountsProvider);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('Nguồn tiền hiển thị trên widget', style: _title()),
        const SizedBox(height: AppSpacing.md),
        Wrap(
          spacing: AppSpacing.sm,
          runSpacing: AppSpacing.sm,
          children: [
            _AccountChip(label: 'Tất cả tài khoản', selected: selectedAccountId == null, onTap: () => onSelected(null)),
            ...accountsAsync.when(
              data: (accounts) => accounts
                  .map((a) => _AccountChip(
                        label: a.name,
                        selected: selectedAccountId == a.id,
                        onTap: () => onSelected(a.id),
                      ))
                  .toList(),
              loading: () => const [],
              error: (_, __) => const [],
            ),
          ],
        ),
      ],
    );
  }
}

class _AccountChip extends StatelessWidget {
  const _AccountChip({required this.label, required this.selected, required this.onTap});

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      selected: selected,
      child: InkWell(
        onTap: onTap,
        borderRadius: AppSpacing.roundedPill,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: AppSpacing.md, vertical: AppSpacing.sm),
          decoration: BoxDecoration(
            color: selected ? GlassColors.ink : GlassColors.glassFill,
            borderRadius: AppSpacing.roundedPill,
            border: Border.all(color: selected ? GlassColors.ink : GlassColors.glassBorder),
          ),
          child: Text(
            label,
            style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: selected ? GlassColors.onInk : GlassColors.textPrimary),
          ),
        ),
      ),
    );
  }
}

class _RefreshModeSection extends StatelessWidget {
  const _RefreshModeSection({required this.mode, required this.onChanged});

  final WidgetRefreshMode mode;
  final ValueChanged<WidgetRefreshMode> onChanged;

  @override
  Widget build(BuildContext context) {
    final batterySaver = mode == WidgetRefreshMode.batterySaver;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(child: Text('Chu kỳ tự động làm mới', style: _title())),
            TextButton(
              style: TextButton.styleFrom(foregroundColor: GlassColors.ink),
              onPressed: () => onChanged(batterySaver ? WidgetRefreshMode.immediateAndPeriodic : WidgetRefreshMode.batterySaver),
              child: Text(batterySaver ? 'DÙNG MẶC ĐỊNH' : 'TIẾT KIỆM PIN'),
            ),
          ],
        ),
        _Panel(
          child: Row(
            children: [
              Icon(LucideIcons.refreshCw, size: 18, color: GlassColors.textSecondary),
              const SizedBox(width: AppSpacing.sm),
              Expanded(
                child: Text(
                  batterySaver
                      ? 'Chỉ làm mới định kỳ mỗi 2 giờ (không làm mới ngay khi có giao dịch mới).'
                      : 'Ngay khi có giao dịch mới & định kỳ mỗi 30 phút.',
                  style: TextStyle(fontSize: 13, color: GlassColors.textPrimary),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _TipCard extends StatelessWidget {
  const _TipCard();

  @override
  Widget build(BuildContext context) {
    return _Panel(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(LucideIcons.lightbulb, size: 20, color: GlassColors.warning),
          const SizedBox(width: AppSpacing.sm),
          Expanded(
            child: Text.rich(
              const TextSpan(
                children: [
                  TextSpan(text: 'Mẹo thêm nhanh tiện ích: ', style: TextStyle(fontWeight: FontWeight.w700)),
                  TextSpan(
                    text: 'Bạn có thể nhấn giữ khoảng trống hoặc biểu tượng FinMate trên màn hình điện thoại, '
                        'sau đó chọn "Tiện ích / Widgets" để ghim ngay mà không cần mở lại cài đặt này.',
                  ),
                ],
              ),
              style: TextStyle(fontSize: 13, color: GlassColors.textSecondary),
            ),
          ),
        ],
      ),
    );
  }
}
