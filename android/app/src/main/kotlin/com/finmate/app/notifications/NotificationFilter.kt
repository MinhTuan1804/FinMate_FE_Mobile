package com.finmate.app.notifications

import android.content.Context

/**
 * Dấu hiệu lọc thông báo do server cấp (Flutter đẩy xuống), nguyên văn từ từ vựng `notification_vocab` của ai-service nên admin sửa một chỗ.
 * Khớp CHUỖI CON trên văn bản viết thường, giống `classify_by_rules`: có đơn vị dính số ("75,000vnd") và ký hiệu ("gd:") nên không khớp theo từ.
 */
class FilterVocabulary(nonFinancial: Collection<String>, financial: Collection<String>) {
    // Dấu hiệu rỗng khớp mọi văn bản: bỏ đi thay vì để nó loại hết (thận trọng: nghi ngờ thì gửi).
    val nonFinancial: List<String> = nonFinancial.filter { it.isNotBlank() }
    val financial: List<String> = financial.filter { it.isNotBlank() }
}

object NotificationFilter {
    /**
     * Chỉ trả false khi CHẮC CHẮN không phải giao dịch; mơ hồ thì true (server vẫn phân loại lại, và tỉ lệ thông báo mẫu lạ ở server dựa vào đó).
     * Không có danh sách ([vocabulary] null: chưa tải được lần nào) thì gửi hết như trước khi có bộ lọc.
     *
     * Chắc chắn không phải giao dịch khi: không có chữ số nào (không thể có số tiền), hoặc có dấu hiệu "không phải giao dịch" (OTP, khuyến mãi...)
     * mà KHÔNG có dấu hiệu giao dịch nào đi kèm. Thông báo có cả hai (vd. "GD: -50,000VND ... không chia sẻ OTP") là thông báo ngân hàng thật nên vẫn gửi.
     */
    fun shouldSend(title: String, body: String, vocabulary: FilterVocabulary?): Boolean {
        if (vocabulary == null) return true
        // Ghép như server: tiêu đề và nội dung cách nhau một dấu cách, bỏ phần rỗng.
        val lowered = listOf(title, body).filter { it.isNotEmpty() }.joinToString(" ").lowercase()
        if (lowered.none { it.isDigit() }) return false
        val looksNonFinancial = vocabulary.nonFinancial.any { lowered.contains(it) }
        return !looksNonFinancial || vocabulary.financial.any { lowered.contains(it) }
    }
}

/** Danh sách dấu hiệu lọc do Flutter đẩy xuống; không nhạy cảm nên dùng SharedPreferences thường. Chưa từng đẩy thì [get] trả null. */
class NotificationFilterStore(context: Context) {
    private val prefs = context.applicationContext.getSharedPreferences("finmate_notification_filter", Context.MODE_PRIVATE)

    fun set(nonFinancial: List<String>, financial: List<String>) {
        prefs.edit().putStringSet(NON_FINANCIAL, nonFinancial.toSet()).putStringSet(FINANCIAL, financial.toSet()).apply()
    }

    fun get(): FilterVocabulary? {
        val non = prefs.getStringSet(NON_FINANCIAL, null) ?: return null
        val fin = prefs.getStringSet(FINANCIAL, null) ?: return null
        return FilterVocabulary(non, fin)
    }

    private companion object {
        const val NON_FINANCIAL = "non_financial"
        const val FINANCIAL = "financial"
    }
}
