/// Hai thứ người dùng phải đồng ý. Chữ trên màn hình và số phiên bản dưới đây đi cùng nhau: sửa câu chữ màn nào thì tăng
/// số của màn đó ở đây VÀ ở `ConsentVersions` của server (`FinMate_BE/backend/FinMate.Domain/Entities/ConsentVersions.cs`);
/// server từ chối (409) phiên bản không khớp, nên app cũ không thể "đồng ý" thay cho câu chữ mới.
/// Riêng Điều khoản + Chính sách thì phiên bản do Admin xuất bản và app đọc từ GET /legal/terms; các hằng còn lại dưới đây
/// vẫn phải đồng bộ tay với file trên mỗi khi BE tăng phiên bản.
enum ConsentKind { terms, ai, training }

class ConsentVersions {
  const ConsentVersions._();

  // Điều khoản sử dụng + Chính sách quyền riêng tư KHÔNG còn là hằng ở đây: số phiên bản là của văn bản Admin xuất bản ở máy chủ
  // (GET /legal/terms trả `version`), và app gửi đúng số của văn bản vừa hiển thị khi người dùng đồng ý.

  /// Công tắc phân loại bằng AI trong Hồ sơ (bật lại sau khi tắt). Gửi tên món trên hóa đơn và cụm sản phẩm trong tin nhắn/giọng nói (đã bỏ số tiền) cho Google Gemini (dự phòng: OpenRouter) để phân loại.
  /// Bản 2: thêm OpenRouter. Bản 3: thêm chat và giọng nói
  static const ai = 3;

  /// Đóng góp chữ hóa đơn đã ẩn thông tin cá nhân + danh mục cuối cùng để cải thiện phân loại
  static const training = 1;

  static int of(ConsentKind kind) => switch (kind) {
        ConsentKind.terms => throw StateError('Phiên bản Điều khoản lấy từ máy chủ, không có hằng trong app'),
        ConsentKind.ai => ai,
        ConsentKind.training => training,
      };
}
