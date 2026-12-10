import 'package:flutter/material.dart';
import 'package:finmate/shared/widgets/clearable_text_field.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:finmate/core/theme/app_colors.dart';
import 'package:finmate/core/theme/app_spacing.dart';
import 'package:finmate/core/theme/app_typography.dart';
import 'package:finmate/core/widgets/glass/liquid_glass.dart';
import 'package:intl/intl.dart';
import 'package:finmate/features/profile/data/legal_repository.dart';
import 'package:finmate/features/profile/domain/legal_document.dart';

enum LegalDocType { terms, privacy }

typedef _Section = ({String title, String body});

/// Màn H9 & H10: Điều khoản dịch vụ / Chính sách bảo mật. KHÔNG có chữ pháp lý nào viết cứng trong app: nội dung, số phiên bản và
/// ngày cập nhật đều lấy từ máy chủ (GET /legal/terms, /legal/privacy: chỉ bản đã xuất bản; Admin/Manager soạn ở trang quản trị).
/// Máy chủ lỗi hoặc không có văn bản thì báo lỗi và cho thử lại, chứ không hiện một bản có sẵn trong app.
class LegalDocumentScreen extends ConsumerStatefulWidget {
  final LegalDocType type;

  const LegalDocumentScreen({super.key, required this.type});

  @override
  ConsumerState<LegalDocumentScreen> createState() => _LegalDocumentScreenState();
}

class _LegalDocumentScreenState extends ConsumerState<LegalDocumentScreen> {
  String _query = '';

  /// Số mục phụ thuộc văn bản đang hiển thị (từ BE hoặc bản có sẵn), nên khóa tạo theo yêu cầu.
  final Map<int, GlobalKey> _keys = {};
  GlobalKey _keyOf(int index) => _keys.putIfAbsent(index, GlobalKey.new);

  bool get _isTerms => widget.type == LegalDocType.terms;
  String get _kind => _isTerms ? 'terms' : 'privacy';

  bool _matches(_Section s) {
    final q = _query.trim().toLowerCase();
    return q.isEmpty || s.title.toLowerCase().contains(q) || s.body.toLowerCase().contains(q);
  }

  void _jumpTo(int index) {
    final ctx = _keys[index]?.currentContext;
    if (ctx != null) Scrollable.ensureVisible(ctx, duration: const Duration(milliseconds: 300), curve: Curves.easeOut);
  }

  @override
  Widget build(BuildContext context) {
    final title = _isTerms ? 'Điều khoản dịch vụ' : 'Chính sách bảo mật';
    final loaded = ref.watch(legalDocumentProvider(_kind));
    final doc = loaded.valueOrNull;
    final List<_Section> sections = doc == null
        ? const <_Section>[]
        // Tiêu đề do server soạn có thể đã kèm số thứ tự ("1. Giới thiệu"); màn này tự đánh số nên bỏ số cũ để không hiện "1. 1. ...".
        : [for (final LegalSection s in doc.sections) (title: s.title.replaceFirst(RegExp(r'^\s*\d+[.)]\s*'), ''), body: s.body)];
    final version = doc?.version;
    final updatedAt = doc?.updatedAt;
    final subtitle = version == null
        ? ''
        : updatedAt == null
        ? 'Phiên bản $version'
        : 'Phiên bản $version · cập nhật ${DateFormat('dd/MM/yyyy').format(updatedAt.toLocal())}';

    if (loaded.isLoading) {
      // Chờ BE trả bản hiện hành: hiện bản có sẵn trong lúc chờ sẽ làm người đọc thấy chữ đổi giữa chừng.
      return Scaffold(
        appBar: AppBar(
          centerTitle: true,
          title: Text(title),
          leading: Padding(
            padding: const EdgeInsets.all(8),
            child: LiquidGlassIconButton(icon: LucideIcons.arrowLeft, size: 40, tooltip: 'Quay lại', onPressed: () => context.pop()),
          ),
        ),
        body: const AmbientGlassBackground(child: Center(child: CircularProgressIndicator(key: ValueKey('legal-loading')))),
      );
    }

    if (doc == null) {
      return Scaffold(
        appBar: AppBar(
          centerTitle: true,
          title: Text(title),
          leading: Padding(
            padding: const EdgeInsets.all(8),
            child: LiquidGlassIconButton(icon: LucideIcons.arrowLeft, size: 40, tooltip: 'Quay lại', onPressed: () => context.pop()),
          ),
        ),
        body: AmbientGlassBackground(
          child: Center(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text('Không tải được văn bản. Hãy kiểm tra kết nối rồi thử lại.', textAlign: TextAlign.center, style: AppTypography.body(context)),
                  const SizedBox(height: 12),
                  OutlinedButton(
                    key: const ValueKey('legal-retry'),
                    onPressed: () => ref.invalidate(legalDocumentProvider(_kind)),
                    child: const Text('Thử lại'),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
    }

    return Scaffold(
      appBar: AppBar(
        centerTitle: true,
        title: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(title),
            Text(subtitle, style: AppTypography.caption(context).copyWith(fontSize: 12)),
          ],
        ),
        leading: Padding(
          padding: const EdgeInsets.all(8),
          child: LiquidGlassIconButton(icon: LucideIcons.arrowLeft, size: 40, tooltip: 'Quay lại', onPressed: () => context.pop()),
        ),
      ),
      body: AmbientGlassBackground(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
          children: [
            ClearableTextField(
              key: const ValueKey('legal-search'),
              onChanged: (v) => setState(() => _query = v),
              textInputAction: TextInputAction.search,
              decoration: InputDecoration(
                hintText: _isTerms ? 'Tìm kiếm trong điều khoản...' : 'Tìm kiếm trong chính sách...',
                prefixIcon: const Icon(LucideIcons.search, size: 16),
                filled: true,
                fillColor: AppColors.inset(context, 0.55),
                contentPadding: const EdgeInsets.symmetric(vertical: 12),
                border: OutlineInputBorder(borderRadius: AppSpacing.roundedPill, borderSide: BorderSide(color: AppColors.insetBorder(context))),
                enabledBorder: OutlineInputBorder(borderRadius: AppSpacing.roundedPill, borderSide: BorderSide(color: AppColors.insetBorder(context))),
              ),
            ),
            const SizedBox(height: 12),
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: [
                  for (var i = 0; i < sections.length; i++)
                    Padding(
                      padding: const EdgeInsets.only(right: 8),
                      child: ActionChip(
                        key: ValueKey('legal-chip-$i'),
                        label: Text('${i + 1}. ${sections[i].title}'),
                        shape: const StadiumBorder(),
                        backgroundColor: AppColors.chipFill(context),
                        labelStyle: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: AppColors.textSecondary(context)),
                        onPressed: () => _jumpTo(i),
                      ),
                    ),
                ],
              ),
            ),
            const SizedBox(height: 16),
            if (!sections.any(_matches))
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 24),
                child: Text('Không tìm thấy mục phù hợp.', textAlign: TextAlign.center, style: AppTypography.body(context)),
              ),
            for (var i = 0; i < sections.length; i++)
              if (_matches(sections[i]))
                Padding(
                  key: _keyOf(i),
                  padding: const EdgeInsets.only(bottom: 14),
                  child: LiquidGlassCard(
                    padding: const EdgeInsets.all(18),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                          decoration: BoxDecoration(color: AppColors.secondary.withValues(alpha: 0.2), borderRadius: AppSpacing.roundedPill),
                          child: Text(
                            'MỤC ${(i + 1).toString().padLeft(2, '0')}',
                            style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800, color: AppColors.slateOn(context), letterSpacing: 0.5),
                          ),
                        ),
                        const SizedBox(height: 8),
                        Text('${i + 1}. ${sections[i].title}', style: AppTypography.h2(context).copyWith(fontSize: 18, fontWeight: FontWeight.w800)),
                        const SizedBox(height: 8),
                        Text(
                          sections[i].body,
                          style: AppTypography.body(context).copyWith(fontSize: 14, height: 1.5, color: AppColors.textSecondary(context)),
                        ),
                      ],
                    ),
                  ),
                ),
          ],
        ),
      ),
    );
  }
}
