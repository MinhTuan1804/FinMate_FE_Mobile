package com.finmate.app.widgets

import android.content.Context
import java.text.SimpleDateFormat
import java.util.Locale
import org.json.JSONObject

/**
 * Giao dịch ghi lúc mất mạng chưa lên server (app tính, xem pending_totals.dart). Widget CỘNG phần này khi đọc số đã lưu;
 * số server lưu trong prefs không bị sửa, nên đồng bộ xong (app gửi phần rỗng) là hết cộng, không cộng hai lần.
 */
internal data class PendingOverlay(
    val count: Int = 0,
    val todayCount: Int = 0,
    val todaySpentCents: Long = 0L,
    private val balance: Map<String, Long> = emptyMap(),
    private val income: Map<String, Long> = emptyMap(),
    private val spent: Map<String, Long> = emptyMap(),
    private val recent: List<Pair<String, DetailPrefs.RecentTxn>> = emptyList(),
) {
    /** [accountId] null = tất cả ví. */
    fun balanceFor(accountId: String?) = of(balance, accountId)
    fun incomeFor(accountId: String?) = of(income, accountId)
    fun spentFor(accountId: String?) = of(spent, accountId)
    fun recentFor(accountId: String?) = recent.filter { accountId == null || it.first == accountId }.map { it.second }

    private fun of(map: Map<String, Long>, accountId: String?) = if (accountId == null) map.values.sum() else map[accountId] ?: 0L

    /** % mức chi an toàn hôm nay sau khi cộng khoản chờ; giữ nguyên khi server không đưa mức hoặc tháng đã vượt. */
    fun percent(current: Float, safeTodayCents: Long, spentTodayCents: Long, hasBudget: Boolean, overMonth: Boolean): Float =
        if (todaySpentCents == 0L || !hasBudget || overMonth || safeTodayCents <= 0L) current
        else (spentTodayCents + todaySpentCents).toFloat() / safeTodayCents.toFloat() * 100f

    companion object {
        private const val KEY = "pending_overlay"

        fun save(context: Context, json: String) {
            context.getSharedPreferences(SafeSpendPrefs.FILE, Context.MODE_PRIVATE).edit().putString(KEY, json).commit()
        }

        fun read(context: Context): PendingOverlay =
            parse(context.getSharedPreferences(SafeSpendPrefs.FILE, Context.MODE_PRIVATE).getString(KEY, null), today())

        private fun today() = SimpleDateFormat("yyyy-MM-dd", Locale.US).format(java.util.Date())

        /** Sang ngày/tháng khác mà app chưa gửi bản mới thì phần "hôm nay"/"tháng này" không còn đúng, bỏ đi. */
        fun parse(json: String?, today: String): PendingOverlay {
            if (json.isNullOrEmpty()) return PendingOverlay()
            return try {
                val o = JSONObject(json)
                val sameMonth = o.optString("month") == today.take(7)
                val sameDay = o.optString("day") == today
                fun map(name: String): Map<String, Long> {
                    val m = o.optJSONObject(name) ?: return emptyMap()
                    return m.keys().asSequence().associateWith { m.optLong(it) }
                }
                val list = o.optJSONArray("recent")
                val recent = (0 until (list?.length() ?: 0)).map { i ->
                    val r = list!!.getJSONObject(i)
                    r.optString("accountId") to DetailPrefs.RecentTxn(
                        description = r.optString("description"),
                        categoryLabel = "Chờ đồng bộ",
                        timeMillis = r.optLong("timeMillis"),
                        amountCents = r.optLong("amountCents"),
                        isIncome = r.optBoolean("isIncome"),
                    )
                }
                PendingOverlay(
                    count = o.optInt("count"),
                    todayCount = if (sameDay) o.optInt("todayCount") else 0,
                    todaySpentCents = if (sameDay) o.optLong("todaySpentCents") else 0L,
                    balance = map("balance"),
                    income = if (sameMonth) map("income") else emptyMap(),
                    spent = if (sameMonth) map("spent") else emptyMap(),
                    recent = recent,
                )
            } catch (e: Exception) {
                PendingOverlay()
            }
        }
    }
}
