package com.finmate.app.widgets

import android.content.Context
import kotlinx.coroutines.runBlocking

/** Hết phiên: xoá số liệu widget của tài khoản vừa rời (giữ cấu hình widget) rồi vẽ lại. Gọi ngoài luồng chính. */
fun clearWidgetData(context: Context) {
    val prefs = context.getSharedPreferences(SafeSpendPrefs.FILE, Context.MODE_PRIVATE)
    val data = prefs.all.keys.filter { key -> listOf("w1_", "w2_", "w4x4_", "pending_").any(key::startsWith) }
    prefs.edit().apply { data.forEach(::remove) }.commit()
    runBlocking {
        SafeSpendWidget().redrawAll(context)
        OverviewWidget().redrawAll(context)
        DetailWidget().redrawAll(context)
    }
}
