package com.finmate.app.widgets

import java.util.Calendar
import java.util.GregorianCalendar
import org.json.JSONObject
import org.junit.Assert.assertEquals
import org.junit.Test

class WidgetFiguresTest {
    @Test
    fun `thu chi lay tu cung bao cao thang voi Trang chu`() {
        val now = GregorianCalendar(2026, Calendar.NOVEMBER, 30)
        assertEquals("/api/v1/reports/monthly-summary?year=2026&month=11", WidgetFigures.monthlySummaryPath(now, null))
        assertEquals("/api/v1/reports/monthly-summary?year=2026&month=11&accountId=a1", WidgetFigures.monthlySummaryPath(now, "a1"))

        val totals = WidgetFigures.monthTotals(JSONObject("""{"totalSpentCents":125000,"totalIncomeCents":0}"""))
        assertEquals(125000L, totals.spentCents)
        assertEquals(0L, totals.incomeCents)
    }

    @Test
    fun `phan tram lam tron nhu Trang chu, khong cat phan le`() {
        assertEquals(9, WidgetFigures.percent(8.75f))
        assertEquals(8, WidgetFigures.percent(8.4f))
        assertEquals(0, WidgetFigures.percent(0f))
    }

    @Test
    fun `nhan du bao ghi dung ngay ma con so du bao tinh toi`() {
        assertEquals("DỰ BÁO ĐẾN 31/12", WidgetFigures.forecastTitle("2026-12-31"))
        assertEquals("DỰ BÁO", WidgetFigures.forecastTitle(""))
    }

    @Test
    fun `chua co so an toan thi noi dung ly do nhu trong app`() {
        assertEquals("Chưa có mức chi an toàn" to "Mở app trả lời vài câu", WidgetFigures.noSafeSpendText("incomplete"))
        assertEquals("Tháng này đang thiếu tiền" to "Mở app xem cách tính", WidgetFigures.noSafeSpendText("shortfall"))
        assertEquals("Chưa có thu nhập" to "Mở app khai thu nhập", WidgetFigures.noSafeSpendText("no_income"))
        assertEquals("Chưa có mức chi an toàn" to "Mở app để xem", WidgetFigures.noSafeSpendText(""))
    }
}
