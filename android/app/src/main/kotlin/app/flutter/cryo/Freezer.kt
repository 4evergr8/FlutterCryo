package app.flutter.cryo

import android.content.Context
import android.os.PowerManager
import android.util.Log

/// Disables every managed app that is still enabled. Runs on its own thread
/// with a wake lock held so the device cannot go back to sleep halfway through
/// the `su` batch.
object Freezer {

    const val TAG = "CryoFreeze"
    const val PREFS = "cryo_freeze"
    const val KEY_PACKAGES = "packages"

    fun freeze(context: Context) {
        val power = context.getSystemService(Context.POWER_SERVICE) as PowerManager
        val lock = power.newWakeLock(PowerManager.PARTIAL_WAKE_LOCK, "cryo:freeze")
        lock.acquire(120_000L)

        Thread {
            try {
                val targets = context
                    .getSharedPreferences(PREFS, Context.MODE_PRIVATE)
                    .getStringSet(KEY_PACKAGES, emptySet<String>())
                    ?.filter { isEnabled(context, it) }
                    ?: emptyList()

                Log.i(TAG, "freeze targets=${targets.size} $targets")
                if (targets.isNotEmpty()) {
                    val ok = RootShell.run(targets.map { "pm disable-user --user 0 $it" })
                    Log.i(TAG, "freeze done ok=$ok")
                }
            } finally {
                if (lock.isHeld) lock.release()
            }
        }.start()
    }

    private fun isEnabled(context: Context, packageName: String): Boolean = try {
        context.packageManager.getApplicationInfo(packageName, 0).enabled
    } catch (e: Exception) {
        false
    }
}
