package app.flutter.cryo

import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.Service
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.content.IntentFilter
import android.os.Build
import android.os.Handler
import android.os.IBinder
import android.os.Looper
import android.os.PowerManager
import android.util.Log

/// Watches the screen state and freezes the managed apps once the device has
/// stayed locked for [DELAY_MS].
///
/// Two wake locks are held for the duration of the delay:
/// * a framework partial wake lock, and
/// * a kernel wake lock written through root, because this ROM suspends the
///   device anyway and a suspended device stops handler timers — the kernel
///   lock is the only layer the OEM power policy does not override.
///
/// The service stays alive after freezing: ACTION_SCREEN_OFF can only be
/// delivered to a dynamically registered receiver, so killing the process
/// would silently disable the feature until the app is opened again.
class FreezeService : Service() {

    companion object {
        const val CHANNEL_ID = "cryo_freeze"
        const val NOTIFICATION_ID = 1

        /// How long the device must stay locked before apps are frozen.
        const val DELAY_MS = 3 * 60 * 1000L

        private const val KERNEL_LOCK = "cryo_timer"
    }

    private val handler = Handler(Looper.getMainLooper())
    private var receiverRegistered = false
    private var wakeLock: PowerManager.WakeLock? = null

    private val freezeRunnable = Runnable {
        Log.i(Freezer.TAG, "timer fired interactive=${isInteractive()}")
        releaseWakeLocks()
        if (!isInteractive()) Freezer.freeze(this)
    }

    private val screenReceiver = object : BroadcastReceiver() {
        override fun onReceive(context: Context, intent: Intent) {
            Log.i(Freezer.TAG, "screen event: ${intent.action}")
            try {
                when (intent.action) {
                    Intent.ACTION_SCREEN_OFF -> arm()
                    Intent.ACTION_SCREEN_ON, Intent.ACTION_USER_PRESENT -> disarm()
                }
            } catch (t: Throwable) {
                // A throw here would kill the whole process; keep the service
                // alive so the next screen off can retry.
                Log.e(Freezer.TAG, "screen event handling failed: ${t.message}")
            }
        }
    }

    override fun onBind(intent: Intent?): IBinder? = null

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        createChannel()
        startForeground(NOTIFICATION_ID, buildNotification())

        if (!receiverRegistered) {
            registerScreenReceiver()
            receiverRegistered = true
        }

        // The app can only be opened while unlocked, so a stale timer must go.
        if (isInteractive()) disarm()
        return START_NOT_STICKY
    }

    override fun onDestroy() {
        if (receiverRegistered) {
            unregisterReceiver(screenReceiver)
            receiverRegistered = false
        }
        disarm()
        super.onDestroy()
    }

    private fun isInteractive(): Boolean =
        (getSystemService(Context.POWER_SERVICE) as PowerManager).isInteractive

    private fun arm() {
        releaseWakeLocks()
        val power = getSystemService(Context.POWER_SERVICE) as PowerManager
        wakeLock = power.newWakeLock(PowerManager.PARTIAL_WAKE_LOCK, "cryo:timer").apply {
            acquire(DELAY_MS + 60_000L)
        }
        // Timeout carried in the write so a killed process cannot leak it.
        RootShell.run(listOf("echo '$KERNEL_LOCK ${DELAY_MS + 60_000L}' > /sys/power/wake_lock"))

        handler.removeCallbacks(freezeRunnable)
        handler.postDelayed(freezeRunnable, DELAY_MS)
        Log.i(Freezer.TAG, "armed for ${DELAY_MS}ms")
    }

    private fun disarm() {
        handler.removeCallbacks(freezeRunnable)
        releaseWakeLocks()
        Log.i(Freezer.TAG, "disarmed")
    }

    private fun releaseWakeLocks() {
        wakeLock?.let { if (it.isHeld) it.release() }
        wakeLock = null
        RootShell.run(listOf("echo $KERNEL_LOCK > /sys/power/wake_unlock"))
    }

    private fun registerScreenReceiver() {
        val filter = IntentFilter().apply {
            addAction(Intent.ACTION_SCREEN_OFF)
            addAction(Intent.ACTION_SCREEN_ON)
            addAction(Intent.ACTION_USER_PRESENT)
        }
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
            registerReceiver(screenReceiver, filter, Context.RECEIVER_NOT_EXPORTED)
        } else {
            registerReceiver(screenReceiver, filter)
        }
    }

    private fun createChannel() {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.O) return
        val channel = NotificationChannel(
            CHANNEL_ID,
            "锁屏冻结",
            NotificationManager.IMPORTANCE_MIN,
        ).apply { setShowBadge(false) }
        (getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager)
            .createNotificationChannel(channel)
    }

    private fun buildNotification(): Notification {
        val builder = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            Notification.Builder(this, CHANNEL_ID)
        } else {
            Notification.Builder(this)
        }
        return builder
            .setContentTitle("Cryo")
            .setContentText("锁屏 3 分钟后停用列表应用")
            .setSmallIcon(applicationInfo.icon)
            .setOngoing(true)
            .build()
    }
}
