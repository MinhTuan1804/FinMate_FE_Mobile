import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:finmate/core/network/api_exceptions.dart';
import 'package:finmate/core/theme/glass/glass_colors.dart';
import 'package:finmate/core/theme/glass/glass_typography.dart';
import 'package:finmate/features/auth/domain/entities/consent.dart';
import 'package:finmate/features/auth/presentation/controllers/auth_controller.dart';
import 'package:finmate/features/auth/presentation/widgets/terms_full_text_sheet.dart';
import 'package:finmate/shared/widgets/glass/glass_background.dart';
import 'package:finmate/shared/widgets/glass/glass_buttons.dart';
import 'package:finmate/shared/widgets/glass/glass_card.dart';

/// a7 — Bắt buộc với mọi tài khoản trước khi vào app. Ghi xong thì hồ sơ đổi và router tự đưa
/// người dùng đi tiếp (xem [authRedirect]).
/// Việc đóng góp dữ liệu huấn luyện AI KHÔNG bắt buộc và mặc định tắt: chỉ ghi đồng ý training khi
/// người dùng tự bật công tắc ở đây (hoặc sau này trong Cá nhân).
/// Đổi câu chữ ở đây thì tăng [ConsentVersions.terms] (và bản bên server).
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

  Future<void> _accept() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final auth = ref.read(authControllerProvider.notifier);
      await auth.acceptConsent(ConsentKind.terms);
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

  void _showFullText() => showTermsFullTextSheet(context);

  @override
  Widget build(BuildContext context) {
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
                  'FinMate cam kết bảo vệ dữ liệu tài chính của bạn.',
                  style: GlassTypography.bodyMd(),
                ),
                const SizedBox(height: 24),
                _principle(
                  LucideIcons.shieldCheck,
                  'Bảo mật cấp ngân hàng',
                  'Dữ liệu được mã hóa và không bao giờ chia sẻ mật khẩu ngân hàng.',
                ),
                const SizedBox(height: 14),
                _principle(
                  LucideIcons.eyeOff,
                  'Không chia sẻ bên thứ ba',
                  'Chỉ gửi tên món (không giá tiền, không danh tính) cho dịch vụ phân loại AI.',
                ),
                const SizedBox(height: 14),
                _principle(
                  LucideIcons.settings2,
                  'Quyền kiểm soát thuộc về bạn',
                  'Xem, sửa, tắt tính năng AI hoặc xóa dữ liệu bất cứ lúc nào trong Cá nhân.',
                ),
                const SizedBox(height: 20),
                GestureDetector(
                  onTap: _showFullText,
                  child: Text(
                    'Xem toàn văn Điều khoản dịch vụ & Chính sách quyền riêng tư',
                    style:
                        GlassTypography.bodyMd(
                          color: GlassColors.slateAnchor,
                        ).copyWith(
                          fontWeight: FontWeight.w600,
                          decoration: TextDecoration.underline,
                        ),
                  ),
                ),
                const SizedBox(height: 20),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Checkbox(
                      value: _checked,
                      onChanged: _busy
                          ? null
                          : (v) => setState(() => _checked = v ?? false),
                      activeColor: GlassColors.ink,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(6),
                      ),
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
                                style: GlassTypography.bodyLg().copyWith(
                                  fontWeight: FontWeight.w600,
                                ),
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
                          onChanged: _busy
                              ? null
                              : (v) => setState(() => _training = v),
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
                  Text(
                    _error!,
                    style: GlassTypography.bodySm(color: GlassColors.danger),
                  ),
                ],
                const SizedBox(height: 20),
                GlassPrimaryButton(
                  label: 'Đồng ý & Tiếp tục',
                  onPressed: _checked && !_busy ? _accept : null,
                  loading: _busy,
                ),
                const SizedBox(height: 12),
                GlassGhostButton(
                  label: 'Từ chối và thoát',
                  onPressed: _busy
                      ? null
                      : () =>
                            ref.read(authControllerProvider.notifier).logout(),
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

  Widget _principle(IconData icon, String title, String desc) {
    return GlassCard(
      padding: const EdgeInsets.all(14),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, color: GlassColors.slateAnchor, size: 20),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: GlassTypography.bodyLg().copyWith(
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 4),
                Text(desc, style: GlassTypography.bodySm()),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
