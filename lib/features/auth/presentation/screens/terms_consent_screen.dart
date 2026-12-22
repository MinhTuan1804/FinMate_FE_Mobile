import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:finmate/core/network/api_exceptions.dart';
import 'package:finmate/core/theme/glass/glass_colors.dart';
import 'package:finmate/core/theme/glass/glass_typography.dart';
import 'package:finmate/features/auth/domain/entities/consent.dart';
import 'package:finmate/features/auth/presentation/controllers/auth_controller.dart';
import 'package:finmate/features/profile/data/legal_repository.dart';
import 'package:finmate/features/profile/domain/legal_document.dart';
import 'package:finmate/shared/widgets/glass/glass_background.dart';
import 'package:finmate/shared/widgets/glass/glass_buttons.dart';
import 'package:finmate/shared/widgets/glass/glass_card.dart';

/// a7 — Bắt buộc với mọi tài khoản trước khi vào app. Ghi xong thì hồ sơ đổi và router tự đưa
/// người dùng đi tiếp (xem [authRedirect]).
///
/// KHÔNG có chữ pháp lý nào viết cứng ở đây: Chính sách quyền riêng tư và Điều khoản hiển thị đúng văn bản Admin đã xuất bản
/// (GET /legal/privacy, /legal/terms), và số phiên bản gửi lên khi đồng ý là số của văn bản vừa hiển thị. Chưa tải được văn bản
/// thì không cho đồng ý (không để người dùng đồng ý mà chưa đọc được).
///
/// Việc đóng góp dữ liệu huấn luyện AI KHÔNG bắt buộc và mặc định tắt: chỉ ghi đồng ý training khi
/// người dùng tự bật công tắc ở đây (hoặc sau này trong Cá nhân).
class TermsConsentScreen extends ConsumerStatefulWidget {
  const TermsConsentScreen({super.key});

  @override
  ConsumerState<TermsConsentScreen> createState() => _TermsConsentScreenState();
}

class _TermsConsentScreenState extends ConsumerState<TermsConsentScreen> {
  bool _checked = false;
  bool _training = false;
  bool _busy = false;
  String? _error;

  Future<void> _accept(int termsVersion) async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final auth = ref.read(authControllerProvider.notifier);
      await auth.acceptConsent(ConsentKind.terms, version: termsVersion);
      // Ghi Điều khoản xong là router đã đưa người dùng đi tiếp (màn này có thể đã bị đóng); auth còn dùng được.
      // Nếu ghi training lỗi thì mặc định vẫn là chưa đồng ý (an toàn); bật lại được trong Cá nhân.
      if (_training) {
        try {
          await auth.acceptConsent(ConsentKind.training);
        } catch (_) {}
      }
    } catch (e) {
      if (mounted) setState(() => _error = errorMessage(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final privacy = ref.watch(legalDocumentProvider('privacy'));
    final terms = ref.watch(legalDocumentProvider('terms'));
    final privacyDoc = privacy.valueOrNull;
    final termsDoc = terms.valueOrNull;
    final loading = privacy.isLoading || terms.isLoading;
    final ready = privacyDoc != null && termsDoc != null;

    return GlassBackground(
      child: Scaffold(
        backgroundColor: Colors.transparent,
        body: SafeArea(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text('Trước khi bắt đầu', style: GlassTypography.headlineLg()),
                const SizedBox(height: 8),
                Text(
                  'Hãy đọc kỹ cách FinMate dùng dữ liệu của bạn trước khi đồng ý.',
                  style: GlassTypography.bodyMd(),
                ),
                const SizedBox(height: 20),
                if (loading)
                  const Center(child: Padding(padding: EdgeInsets.all(24), child: CircularProgressIndicator(key: ValueKey('consent-loading'))))
                else if (!ready) ...[
                  Text(
                    'Không tải được Điều khoản và Chính sách. Hãy kiểm tra kết nối rồi thử lại.',
                    key: const ValueKey('consent-load-error'),
                    style: GlassTypography.bodyMd(color: GlassColors.danger),
                  ),
                  const SizedBox(height: 12),
                  GlassSecondaryButton(
                    key: const ValueKey('consent-retry'),
                    label: 'Thử lại',
                    onPressed: () {
                      ref.invalidate(legalDocumentProvider('privacy'));
                      ref.invalidate(legalDocumentProvider('terms'));
                    },
                  ),
                ] else ...[
                  _DocCard(key: const ValueKey('consent-doc-privacy'), title: 'Chính sách quyền riêng tư', doc: privacyDoc, initiallyExpanded: true),
                  const SizedBox(height: 12),
                  _DocCard(key: const ValueKey('consent-doc-terms'), title: 'Điều khoản sử dụng', doc: termsDoc),
                ],
                const SizedBox(height: 20),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Checkbox(
                      value: _checked,
                      onChanged: _busy || !ready ? null : (v) => setState(() => _checked = v ?? false),
                      activeColor: GlassColors.ink,
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(6)),
                    ),
                    Expanded(
                      child: GestureDetector(
                        behavior: HitTestBehavior.opaque,
                        onTap: _busy
                            ? null
                            : () => setState(() => _checked = !_checked),
                        child: Padding(
                          padding: const EdgeInsets.only(top: 12),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Tôi đã đọc và đồng ý với Điều khoản sử dụng và Chính sách quyền riêng tư, bao gồm:',
                                style: GlassTypography.bodySm(
                                  color: GlassColors.textPrimary,
                                ),
                              ),
                              const SizedBox(height: 6),
                              _consentPoint('Gửi tên món cho dịch vụ AI để phân loại'),
                              _consentPoint('Đọc thông báo từ ứng dụng ngân hàng/ví bạn chọn'),
                              _consentPoint('Đăng nhập bằng Google'),
                              _consentPoint('Chia sẻ giao dịch trong nhóm tài chính chung'),
                              _consentPoint('Gửi ảnh hóa đơn nguyên bản cho dịch vụ đọc chữ'),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                GlassCard(
                  child: MergeSemantics(
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Đóng góp dữ liệu ẩn danh để cải thiện mô hình FinMate AI (không bắt buộc)',
                                style: GlassTypography.bodyLg().copyWith(fontWeight: FontWeight.w600),
                              ),
                              const SizedBox(height: 4),
                              Text(
                                'Lưu chữ hóa đơn đã ẩn thông tin cá nhân cùng danh mục bạn chọn, không lưu ảnh. '
                                'Mặc định tắt; bạn bật hoặc tắt lại bất cứ lúc nào trong Cá nhân.',
                                style: GlassTypography.bodySm(),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 12),
                        Switch(
                          key: const ValueKey('training-switch'),
                          value: _training,
                          onChanged: _busy ? null : (v) => setState(() => _training = v),
                          activeThumbColor: GlassColors.onInk,
                          activeTrackColor: GlassColors.ink,
                          inactiveTrackColor: GlassColors.secondarySurface,
                        ),
                      ],
                    ),
                  ),
                ),
                if (_error != null) ...[
                  const SizedBox(height: 8),
                  Text(_error!, style: GlassTypography.bodySm(color: GlassColors.danger)),
                ],
                const SizedBox(height: 20),
                GlassPrimaryButton(
                  label: 'Đồng ý & Tiếp tục',
                  onPressed: _checked && ready && !_busy ? () => _accept(termsDoc.version) : null,
                  loading: _busy,
                ),
                const SizedBox(height: 12),
                GlassGhostButton(
                  label: 'Từ chối và thoát',
                  onPressed: _busy ? null : () => ref.read(authControllerProvider.notifier).logout(),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
  Widget _consentPoint(String text) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 4),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('•  ', style: GlassTypography.bodySm(color: GlassColors.textPrimary)),
          Expanded(
            child: Text(text, style: GlassTypography.bodySm(color: GlassColors.textPrimary)),
          ),
        ],
      ),
    );
  }
}

/// Một văn bản pháp lý do máy chủ trả về: tiêu đề + số phiên bản, mở ra thì thấy từng mục (tiêu đề và nội dung do Admin soạn).
class _DocCard extends StatelessWidget {
  final String title;
  final LegalDocument doc;
  final bool initiallyExpanded;

  const _DocCard({super.key, required this.title, required this.doc, this.initiallyExpanded = false});

  @override
  Widget build(BuildContext context) {
    return GlassCard(
      padding: EdgeInsets.zero,
      child: Material(
        type: MaterialType.transparency, // ExpansionTile vẽ hiệu ứng chạm lên Material gần nhất; thẻ có nền sẽ che mất nếu thiếu lớp này
        child: Theme(
          data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
          child: ExpansionTile(
          initiallyExpanded: initiallyExpanded,
          tilePadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
          childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
          expandedCrossAxisAlignment: CrossAxisAlignment.start,
          title: Text(title, style: GlassTypography.headlineSm()),
          subtitle: Text('Phiên bản ${doc.version}', style: GlassTypography.bodySm(color: GlassColors.textSecondary)),
          children: [
            for (final section in doc.sections) ...[
              Text(section.title, style: GlassTypography.bodyLg().copyWith(fontWeight: FontWeight.w700)),
              const SizedBox(height: 4),
              Text(section.body, style: GlassTypography.bodyMd(color: GlassColors.textPrimary)),
              const SizedBox(height: 14),
            ],
          ],
        ),
        ),
      ),
    );
  }
}
