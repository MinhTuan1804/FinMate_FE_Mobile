package com.finmate.app.widgets

import java.util.Calendar
import kotlin.math.roundToInt
import org.json.JSONObject

/** Những chỗ widget phải nói đúng như trong app: nguồn thu chi, ngày của con số dự báo, lý do chưa có mức chi an toàn. */
internal object WidgetFigures {
    data class MonthTotals(val spentCents: Long, val incomeCents: Long)

    /** Cùng báo cáo với thẻ "Thu nhập / Chi tiêu" ở Trang chủ. Không dùng `incomeCents` của /me/spendable: đó là thu nhập tự khai. */
    fun monthlySummaryPath(now: Calendar, accountId: String?): String {
        val account = if (accountId != null) "&accountId=$accountId" else ""
        return "/api/v1/reports/monthly-summary?year=${now.get(Calendar.YEAR)}&month=${now.get(Calendar.MONTH) + 1}$account"
    }

    /** Làm tròn như `round()` ở Trang chủ; `toInt()` cắt phần lẻ nên 8,75% ra 8 trong khi app ghi 9. */
    fun percent(value: Float): Int = value.roundToInt()

    fun monthTotals(summary: JSONObject) = MonthTotals(summary.optLong("totalSpentCents", 0L), summary.optLong("totalIncomeCents", 0L))

    /** [toIso] là `to` của /forecast/cashflow. Gần cuối tháng server dự báo tới hết tháng SAU, nên không được ghi cứng "cuối tháng". */
    fun forecastTitle(toIso: String): String =
        if (toIso.length >= 10) "DỰ BÁO ĐẾN ${toIso.substring(8, 10)}/${toIso.substring(5, 7)}" else "DỰ BÁO"

    /** Hai dòng khi server không đưa mức chi an toàn; [basis] là `safeTodayBasis`. Có ngân sách hay không không quyết định con số này. */
    fun noSafeSpendText(basis: String): Pair<String, String> = when (basis) {
        "incomplete" -> "Chưa có mức chi an toàn" to "Mở app trả lời vài câu"
        "shortfall" -> "Tháng này đang thiếu tiền" to "Mở app xem cách tính"
        "no_income" -> "Chưa có thu nhập" to "Mở app khai thu nhập"
        else -> "Chưa có mức chi an toàn" to "Mở app để xem"
    }
}
