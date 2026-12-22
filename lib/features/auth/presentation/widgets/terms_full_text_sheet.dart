import 'package:flutter/material.dart';
import 'package:finmate/core/theme/glass/glass_colors.dart';
import 'package:finmate/core/theme/glass/glass_radius.dart';
import 'package:finmate/core/theme/glass/glass_typography.dart';
import 'package:finmate/shared/widgets/glass/glass_card.dart';

/// Toàn văn Điều khoản dịch vụ & Chính sách quyền riêng tư, dùng chung cho
/// màn [TermsConsentScreen] (a7) và checkbox đồng ý ở màn Đăng ký — tránh
/// lặp lại nội dung pháp lý ở hai nơi.
void showTermsFullTextSheet(BuildContext context) {
  showModalBottomSheet(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    builder: (context) => DraggableScrollableSheet(
      initialChildSize: 0.85,
      maxChildSize: 0.95,
      expand: false,
      builder: (context, scrollController) => GlassCard(
        level: 3,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(GlassRadius.hero)),
        child: SingleChildScrollView(
          controller: scrollController,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Điều khoản sử dụng & Chính sách quyền riêng tư',
                style: GlassTypography.headlineMd(),
              ),
              const SizedBox(height: 16),
              Text(
                'FinMate giúp bạn ghi chép và theo dõi chi tiêu. Để làm được việc đó, chúng tôi xử lý các dữ liệu sau:',
                style: GlassTypography.bodyMd(color: GlassColors.textPrimary),
              ),
              const SizedBox(height: 12),
              _bullet(
                'Tài khoản',
                'email và thông tin đăng nhập, lưu trên máy chủ của FinMate.',
              ),
              _bullet(
                'Dữ liệu tài chính của bạn (giao dịch, ví, ngân sách, mục tiêu tiết kiệm)',
                'lưu trên điện thoại của bạn và được đồng bộ lên máy chủ của FinMate để sao lưu, khôi phục khi bạn đổi máy.',
              ),
              _bullet(
                'Hóa đơn và giọng nói bạn gửi',
                'ảnh hóa đơn được gửi nguyên bản (chưa che dữ liệu cá nhân) tới dịch vụ Google Cloud Vision để đọc chữ; '
                    'chỉ chữ đọc được mới dùng để tạo giao dịch, ảnh gốc và bản ghi âm không được lưu lại.',
              ),
              _bullet(
                'Phân loại chi tiêu bằng AI',
                'để xếp từng món vào đúng danh mục, FinMate gửi tên món trên hóa đơn và cụm sản phẩm trong tin nhắn, giọng nói (đã bỏ số tiền) cho dịch vụ AI '
                    'của bên thứ ba: Google Gemini, hoặc OpenRouter và nhà cung cấp mô hình mà OpenRouter chọn khi Gemini quá tải. Họ xử lý theo chính sách riêng của họ. '
                    'FinMate không tự bỏ được tên người hay cửa hàng nếu bạn nhắc trong câu.',
              ),
              _bullet(
                'Thông báo từ ứng dụng ngân hàng và ví điện tử',
                'khi bạn bật tự động ghi nhận, FinMate chỉ đọc thông báo biến động số dư của các ứng dụng bạn chủ động chọn để tạo giao dịch. '
                    'FinMate không bao giờ hỏi mật khẩu hay mã OTP của ngân hàng.',
              ),
              _bullet(
                'Đăng nhập bằng Google',
                'nếu bạn chọn, Google cung cấp cho FinMate email và tên hiển thị của bạn theo chính sách của Google.',
              ),
              _bullet(
                'Tài chính nhóm',
                'giao dịch bạn chủ động chọn chia sẻ (số tiền, nơi chi, ghi chú, tên họ của bạn) hiện được với các thành viên khác trong nhóm, '
                    'và vẫn còn đó với nhóm kể cả sau khi bạn rời đi.',
              ),
              _bullet(
                'Yêu cầu hỗ trợ',
                'ảnh bạn gửi kèm yêu cầu hỗ trợ được lưu có thời hạn; nhân viên hỗ trợ chỉ xem được dữ liệu của bạn khi bạn đồng ý cho từng yêu cầu cụ thể.',
              ),
              _bullet(
                'Không gửi cho dịch vụ phân loại bằng AI',
                'giá tiền, tổng hóa đơn, ảnh hóa đơn, âm thanh giọng nói, thông tin tài khoản hay danh tính của bạn; khoản thu nhập, chuyển tiền và chi cho người khác '
                    'cũng không được gửi. Thuốc và đồ y tế không bao giờ được gửi. (Ảnh hóa đơn có được gửi riêng cho dịch vụ đọc chữ Google Cloud Vision — xem mục "Hóa đơn và giọng nói bạn gửi" ở trên.)',
              ),
              const SizedBox(height: 8),
              Text(
                'Kết quả phân loại của từng tên món được nhớ trên máy chủ FinMate, không gắn với tài khoản của bạn, để các lần sau không phải hỏi lại. '
                'Bạn có thể tắt phân loại bằng AI bất cứ lúc nào trong Cá nhân; khi tắt, FinMate vẫn dùng bình thường và chỉ phân loại bằng quy tắc có sẵn.',
                style: GlassTypography.bodyMd(color: GlassColors.textPrimary),
              ),
              const SizedBox(height: 12),
              Text(
                'Chúng tôi không bán dữ liệu của bạn và không dùng nó để quảng cáo. '
                'Bạn có quyền xem, sửa và xóa dữ liệu của mình, kể cả xóa tài khoản.',
                style: GlassTypography.bodyMd(color: GlassColors.textPrimary),
              ),
              const SizedBox(height: 20),
            ],
          ),
        ),
      ),
    ),
  );
}

Widget _bullet(String label, String text) => Padding(
  padding: const EdgeInsets.only(bottom: 12),
  child: Text.rich(
    TextSpan(
      children: [
        TextSpan(text: '$label: ', style: const TextStyle(fontWeight: FontWeight.w700)),
        TextSpan(text: text),
      ],
    ),
    style: GlassTypography.bodyMd(color: GlassColors.textPrimary),
  ),
);
