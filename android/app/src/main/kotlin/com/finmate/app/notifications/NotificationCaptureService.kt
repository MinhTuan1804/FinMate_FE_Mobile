package com.finmate.app.notifications

import android.app.Notification
import android.content.ComponentName
import android.net.ConnectivityManager
import android.net.Network
import android.net.NetworkCapabilities
import android.net.NetworkRequest
import android.os.Build
import android.service.notification.NotificationListenerService
import android.service.notification.StatusBarNotification
import java.util.UUID

/** Không gọi Log với tiêu đề/nội dung/token ở bất cứ đâu trong lớp này. */
class NotificationCaptureService : NotificationListenerService() {
    private var networkCallback: ConnectivityManager.NetworkCallback? = null

    override fun onNotificationPosted(sbn: StatusBarNotification?) = capture(sbn, System.currentTimeMillis())

    /**
     * Thông báo đến lúc tiến trình đang chết/khởi động lại (app crash) thì hệ thống không gọi onNotificationPosted, nhưng nó vẫn nằm trên thanh
     * thông báo. Khi service kết nối lại, nhặt những thông báo mới hơn lần cuối đã thấy. receivedAt = postTime nên cùng một thông báo luôn ra cùng
     * hash; backend vẫn chặn trùng nếu lỡ gửi lại.
     */
    private fun catchUpMissed() {
        try {
            val runtime = NotificationRuntime.get(applicationContext)
            // Chụp mốc "lần cuối thấy" TRƯỚC vòng lặp: capture() ghi mốc mới và sẽ làm các thông báo sau bị loại nhầm.
            val seen = runtime.monitored.all().associateWith { runtime.statusStore.lastPosted(it) ?: 0L }
            val missed = (activeNotifications ?: return).filter { it.packageName in seen && it.postTime > seen.getValue(it.packageName) }
            missed.sortedBy { it.postTime }.forEach { capture(it, it.postTime) }
        } catch (e: Exception) {
            // Không có quyền/đọc lỗi: bỏ qua, lần sau vẫn nhặt tiếp. Không log.
        }
    }

    private fun capture(sbn: StatusBarNotification?, receivedAtMs: Long) {
        try {
            if (sbn == null) return
            val runtime = NotificationRuntime.get(applicationContext)
            if (!runtime.monitored.contains(sbn.packageName)) return

            // Ghi nhận TRƯỚC mọi bộ lọc bên dưới: "listener vẫn thấy thông báo của app này" là bằng chứng nó còn sống, kể cả khi
            // thông báo rỗng/chưa đăng nhập nên không được gửi đi. Chỉ lưu giờ, không lưu nội dung.
            runtime.statusStore.recordPosted(sbn.packageName, System.currentTimeMillis())

            val extras = sbn.notification?.extras ?: return
            val title = extras.getCharSequence(Notification.EXTRA_TITLE)?.toString().orEmpty()
            val big = extras.getCharSequence(Notification.EXTRA_BIG_TEXT)?.toString()
            val body = if (!big.isNullOrBlank()) big else extras.getCharSequence(Notification.EXTRA_TEXT)?.toString().orEmpty()
            if (title.isBlank() && body.isBlank()) return

            // Lọc nội dung trên máy (sau recordPosted ở trên): chỉ bỏ thứ CHẮC CHẮN không phải giao dịch; chưa có danh sách thì gửi hết.
            if (!NotificationFilter.shouldSend(title, body, runtime.filterStore.get())) return

            // Cùng khóa với clearSession: kiểm tra phiên và thêm vào hàng đợi phải liền nhau, nếu không một thông báo
            // của tài khoản vừa đăng xuất có thể lọt vào hàng đợi sau khi đã xóa và bị gửi bằng tài khoản đăng nhập sau.
            // Chưa đăng nhập thì bỏ luôn, không giữ nội dung.
            synchronized(runtime) {
                if (runtime.store.refreshToken == null) return
                runtime.queue.add(
                    QueuedNotification(UUID.randomUUID().toString(), sbn.packageName, title, body, receivedAtMs)
                )
            }
            runtime.drainAsync()
        } catch (e: Exception) {
            // Service không được crash vì một thông báo lỗi; không log vì có thể chứa nội dung.
        }
    }

    override fun onListenerConnected() {
        markConnected(true)
        unregisterNetworkCallback()
        try {
            val cm = getSystemService(CONNECTIVITY_SERVICE) as ConnectivityManager
            val cb = object : ConnectivityManager.NetworkCallback() {
                override fun onAvailable(network: Network) {
                    // Chạy trên luồng của ConnectivityManager: exception ở đây (vd. Keystore hỏng khi dựng runtime) sẽ làm sập cả app.
                    try {
                        NotificationRuntime.get(applicationContext).drainAsync()
                    } catch (e: Exception) {
                        // Bỏ qua im lặng; không log.
                    }
                }
            }
            val request = NetworkRequest.Builder()
                .addCapability(NetworkCapabilities.NET_CAPABILITY_INTERNET)
                .build()
            cm.registerNetworkCallback(request, cb)
            networkCallback = cb
        } catch (e: Exception) {
            // Không đăng ký được thì vẫn còn đường thử lại khi có thông báo mới hoặc khi mở app.
        }
        catchUpMissed()
    }

    override fun onListenerDisconnected() {
        markConnected(false)
        unregisterNetworkCallback()
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.N) {
            requestRebind(ComponentName(this, javaClass))
        }
    }

    override fun onDestroy() {
        // Service bị hệ thống dừng mà không gọi onListenerDisconnected: không còn đọc thông báo nữa. Không báo mạng ở đây
        // (đang bị hủy); trạng thái này đi kèm lần báo kế tiếp.
        try {
            NotificationRuntime.get(applicationContext).statusStore.listenerConnected = false
        } catch (e: Exception) {
            // Bỏ qua im lặng.
        }
        unregisterNetworkCallback()
        super.onDestroy()
    }

    /** Lưu cờ "đang kết nối" rồi báo lên BE nếu trạng thái đổi (BR-LH-01: báo ngay khi service mất/lấy lại kết nối). */
    private fun markConnected(connected: Boolean) {
        try {
            val runtime = NotificationRuntime.get(applicationContext)
            runtime.statusStore.listenerConnected = connected
            runtime.reportListenerStatusAsync()
        } catch (e: Exception) {
            // Callback của hệ thống: không được ném. Không log.
        }
    }

    private fun unregisterNetworkCallback() {
        val cb = networkCallback ?: return
        networkCallback = null
        try {
            (getSystemService(CONNECTIVITY_SERVICE) as ConnectivityManager).unregisterNetworkCallback(cb)
        } catch (e: Exception) {
            // Đã hủy rồi hoặc chưa đăng ký: bỏ qua.
        }
    }
}
