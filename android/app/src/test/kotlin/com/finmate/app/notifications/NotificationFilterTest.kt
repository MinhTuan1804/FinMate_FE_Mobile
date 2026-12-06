package com.finmate.app.notifications

import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

class NotificationFilterTest {
    // Dữ liệu thử, không phải danh sách thật: danh sách thật đến từ server (xem NotificationFilter.kt).
    private val vocab = FilterVocabulary(
        nonFinancial = listOf("otp", "khuyen mai", "khuyến mãi", "đăng nhập"),
        financial = listOf("gd:", "vnd", "số dư"),
    )

    private fun send(title: String, body: String, v: FilterVocabulary? = vocab) = NotificationFilter.shouldSend(title, body, v)

    @Test fun message_with_amount_is_sent() {
        assertTrue(send("Vietcombank", "TK 123: -50,000VND luc 10:00. ND: ca phe"))
    }

    @Test fun otp_is_not_sent() {
        assertFalse(send("Ngân hàng", "Ma OTP cua ban la 123456. Khong chia se cho ai."))
    }

    @Test fun promotion_is_not_sent() {
        assertFalse(send("Ưu đãi", "Khuyến mãi 50% cho chủ thẻ, xem ngay 2 mẫu mới"))
    }

    @Test fun message_without_any_digit_is_not_sent() {
        assertFalse(send("Ngân hàng", "Bạn có thông báo mới, mở app để xem"))
    }

    @Test fun real_transaction_that_also_mentions_a_non_financial_word_is_sent() {
        assertTrue(send("MB", "GD: -75,000VND. SD: 1,200,000VND. Khong chia se OTP cho bat ky ai"))
    }

    @Test fun ambiguous_message_with_digits_and_no_marker_is_sent() {
        assertTrue(send("Ví lạ", "Giao dịch mới 4 lúc 10:00, mở app xem chi tiết"))
    }

    @Test fun missing_vocabulary_sends_everything() {
        assertTrue(send("Ngân hàng", "Ma OTP cua ban la 123456", null))
        assertTrue(send("Ngân hàng", "Không có chữ số", null))
    }

    @Test fun matching_is_case_insensitive_on_the_notification_and_joins_title_with_body() {
        assertFalse(send("MÃ OTP", "123456"))
        assertTrue(send("GD:", "-50,000VND"))
    }

    @Test fun blank_marker_never_matches_everything() {
        val v = FilterVocabulary(nonFinancial = listOf("", "  "), financial = emptyList())
        assertTrue(send("Ngân hàng", "-50,000VND", v))
    }
}
