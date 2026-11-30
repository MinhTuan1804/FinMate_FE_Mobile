package com.finmate.app.widgets

import android.content.Context
import androidx.compose.runtime.Composable
import androidx.datastore.preferences.core.longPreferencesKey
import androidx.glance.appwidget.GlanceAppWidget
import androidx.glance.appwidget.GlanceAppWidgetManager
import androidx.glance.appwidget.state.updateAppWidgetState
import androidx.glance.currentState

// Glance giữ một phiên vẽ chạy thêm một lúc; trong phiên đó `update()` KHÔNG chạy lại provideGlance, và chỉ vẽ lại phần
// có đọc trạng thái vừa đổi. Số liệu nằm ở SharedPreferences (Compose không theo dõi), nên phải đổi một giá trị trạng thái
// mỗi lần có số mới; thiếu bước này widget giữ số cũ dù đồng bộ đã thành công.
private val REVISION = longPreferencesKey("finmate_revision")

/** Dùng thay `updateAll` sau khi ghi số liệu mới. */
internal suspend fun GlanceAppWidget.redrawAll(context: Context) {
    GlanceAppWidgetManager(context).getGlanceIds(javaClass).forEach { id ->
        updateAppWidgetState(context, id) { it[REVISION] = System.nanoTime() }
        update(context, id)
    }
}

/** Gọi trong `provideContent`: đọc lại [read] mỗi lần [redrawAll] chạy. */
@Composable
internal fun <T> freshOnRedraw(read: () -> T): T {
    currentState(REVISION)
    return read()
}
