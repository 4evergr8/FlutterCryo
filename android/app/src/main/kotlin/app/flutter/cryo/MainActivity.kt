package app.flutter.cryo

import android.content.Intent
import android.content.pm.ApplicationInfo
import android.content.pm.PackageManager
import android.graphics.Bitmap
import android.graphics.Canvas
import android.graphics.drawable.Drawable
import android.os.Build
import android.os.Bundle
import android.util.Log
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.ByteArrayOutputStream
import java.util.concurrent.CountDownLatch

class MainActivity : FlutterActivity() {
    private val channelName = "app.flutter.cryo/apps"
    private val iconSize = 128

    // Scan starts with the Activity, while the launch window is still visible
    // and the Flutter engine is initializing, so the two overlap. Consumed by
    // the first channel call; later calls re-scan to refresh enable/disable state.
    private var preScanned: List<Map<String, Any?>>? = null
    private val scanReady = CountDownLatch(1)

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        Thread {
            try {
                preScanned = getInstalledApps()
            } finally {
                scanReady.countDown()
            }
        }.start()
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, channelName).setMethodCallHandler { call, result ->
            when (call.method) {
                "getInstalledApps" -> {
                    Thread {
                        scanReady.await()
                        val apps = preScanned ?: getInstalledApps()
                        preScanned = null
                        runOnUiThread { result.success(apps) }
                    }.start()
                }
                "getAppIcon" -> {
                    val target = call.arguments as String
                    Thread {
                        val icon = getAppIcon(target)
                        runOnUiThread { result.success(icon) }
                    }.start()
                }
                "disableApps" -> {
                    @Suppress("UNCHECKED_CAST")
                    val packages = call.arguments as List<String>
                    result.success(runAsRoot(packages.map { "pm disable-user --user 0 $it" }))
                }
                "enableApps" -> {
                    @Suppress("UNCHECKED_CAST")
                    val packages = call.arguments as List<String>
                    result.success(runAsRoot(packages.map { "pm enable $it" }))
                }
                "enableAndLaunch" -> {
                    @Suppress("UNCHECKED_CAST")
                    val args = call.arguments as Map<String, Any?>
                    @Suppress("UNCHECKED_CAST")
                    val packages = args["packages"] as List<String>
                    val launchPackage = args["launchPackage"] as String?
                    result.success(enableAndLaunch(packages, launchPackage))
                }
                "setFreezePackages" -> {
                    @Suppress("UNCHECKED_CAST")
                    val packages = call.arguments as List<String>
                    saveFreezePackages(packages)
                    result.success(null)
                }
                else -> result.notImplemented()
            }
        }
    }

    /// Enables every package in [packages] and, if [launchPackage] has a
    /// launcher activity, starts it as root. The component is resolved here
    /// rather than left to `am start`'s own resolution so that a package with
    /// several LAUNCHER activities cannot fall through to the "open with"
    /// chooser.
    ///
    /// `monkey -p <pkg> -c LAUNCHER 1` used to do the launching, but monkey
    /// injects one pseudo-random event after starting the activity; on this
    /// ROM that event reaches WindowManagerService.setRotation() and leaves
    /// ACCELEROMETER_ROTATION set to 1, i.e. it silently unlocks auto-rotate
    /// on every tap. `am start` injects nothing.
    private fun enableAndLaunch(packages: List<String>, launchPackage: String?): Boolean {
        val enabled = runAsRoot(packages.map { "pm enable $it" })
        if (launchPackage == null) return enabled

        // Resolve only after the enable above has landed: while the package is
        // disabled, MATCH_DISABLED_COMPONENTS surfaces components that are not
        // the real entry point (Pinduoduo exposes MainFrameActivityLauncherAssist
        // that way), and starting those fails.
        val component = launcherComponent(launchPackage)
        Log.i(Freezer.TAG, "launch pkg=$launchPackage component=$component")
        if (component == null) return enabled
        return runAsRoot(
            listOf(
                "am start -a android.intent.action.MAIN -c android.intent.category.LAUNCHER " +
                    "-n $component > /dev/null 2>&1"
            )
        )
    }

    /// Resolves the launcher activity of [packageName] to a `pkg/class`
    /// component. Returns null when the package has no launcher entry.
    private fun launcherComponent(packageName: String): String? {
        val intent = Intent(Intent.ACTION_MAIN)
            .addCategory(Intent.CATEGORY_LAUNCHER)
            .setPackage(packageName)
        // resolveActivity picks the same single best match the home screen
        // launcher would; the package name check filters out the resolver
        // placeholder returned when nothing is preferred.
        val resolved = packageManager.resolveActivity(intent, 0)?.activityInfo
        if (resolved != null && resolved.packageName == packageName) {
            return "${resolved.packageName}/${resolved.name}"
        }
        val fallback = packageManager.queryIntentActivities(intent, 0)
            .firstOrNull { it.activityInfo.packageName == packageName }
            ?.activityInfo
            ?: return null
        return "${fallback.packageName}/${fallback.name}"
    }

    private fun runAsRoot(commands: List<String>): Boolean = RootShell.run(commands)

    /// Persists the managed list and keeps the screen watcher running. An empty
    /// list stops the service instead.
    private fun saveFreezePackages(packages: List<String>) {
        getSharedPreferences(Freezer.PREFS, MODE_PRIVATE).edit()
            .putStringSet(Freezer.KEY_PACKAGES, packages.toSet())
            .apply()
        Log.i(Freezer.TAG, "packages saved: ${packages.size}")

        val intent = Intent(this, FreezeService::class.java)
        if (packages.isEmpty()) {
            stopService(intent)
            return
        }
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            startForegroundService(intent)
        } else {
            startService(intent)
        }
    }

    private fun getInstalledApps(): List<Map<String, Any?>> {
        val pm = packageManager
        val flags = PackageManager.MATCH_DISABLED_COMPONENTS
        val apps = pm.getInstalledApplications(flags)
        // One query for every launcher activity instead of one per package:
        // each queryIntentActivities is a Binder round-trip to PackageManagerService.
        // Using the raw result (not getLaunchIntentForPackage / resolveActivity)
        // also avoids the system ResolverActivity placeholder for packages with
        // several LAUNCHER activities.
        val launcherIntent = Intent(Intent.ACTION_MAIN).addCategory(Intent.CATEGORY_LAUNCHER)
        val launcherFlags = PackageManager.MATCH_DISABLED_COMPONENTS or
            PackageManager.MATCH_DISABLED_UNTIL_USED_COMPONENTS
        val launcherPackages = pm.queryIntentActivities(launcherIntent, launcherFlags)
            .mapTo(HashSet<String>()) { it.activityInfo.packageName }
        val list = mutableListOf<Map<String, Any?>>()
        for (appInfo in apps) {
            if (appInfo.packageName == packageName) continue
            val appName = pm.getApplicationLabel(appInfo).toString()
            val isSystemApp = (appInfo.flags and ApplicationInfo.FLAG_SYSTEM) != 0
            val isDisabled = !appInfo.enabled
            val hasLauncher = appInfo.packageName in launcherPackages
            list.add(
                mapOf(
                    "packageName" to appInfo.packageName,
                    "appName" to appName,
                    "isSystemApp" to isSystemApp,
                    "hasLauncher" to hasLauncher,
                    "isDisabled" to isDisabled
                )
            )
        }
        return list
    }

    /// Renders and PNG-encodes one app's launcher icon. Called per tile from
    /// the Flutter side, so only icons that are actually displayed are paid for.
    private fun getAppIcon(packageName: String): ByteArray? {
        return try {
            drawableToBytes(packageManager.getApplicationIcon(packageName))
        } catch (e: Exception) {
            null
        }
    }

    private fun drawableToBytes(drawable: Drawable): ByteArray {
        val bitmap = Bitmap.createBitmap(iconSize, iconSize, Bitmap.Config.ARGB_8888)
        val canvas = Canvas(bitmap)
        drawable.setBounds(0, 0, iconSize, iconSize)
        drawable.draw(canvas)
        val stream = ByteArrayOutputStream()
        bitmap.compress(Bitmap.CompressFormat.PNG, 100, stream)
        return stream.toByteArray()
    }
}
