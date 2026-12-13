package community.lmwiki.lmwiki_app

import android.app.ActivityManager
import android.content.ActivityNotFoundException
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.net.Uri
import android.os.Build
import android.os.Bundle
import android.os.PowerManager
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

/**
 * 浏览器选择桥：只暴露「列出已安装浏览器」与「按包名打开 https 链接」。
 *
 * 不读取 Cookie、不注入脚本、不替换 System WebView 内核；
 * Custom Tabs 只是浏览器提供的内嵌窗口。
 *
 * 设备能力桥（Phase 5.4.2）只返回低内存标识、总内存、刷新率、省电与温控，
 * 不读取 IMEI、MAC、序列号或任何硬件唯一标识。
 */
class MainActivity : FlutterActivity() {
    private val channelName = "community.lmwiki.lmwiki_app/web"
    private val deviceChannelName = "community.lmwiki.lmwiki_app/device"

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, channelName)
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "listCustomTabsBrowsers" -> result.success(listBrowsers(true))
                    "listBrowsers" -> result.success(listBrowsers(false))
                    "openCustomTab" -> result.success(
                        open(
                            call.argument<String>("url"),
                            call.argument<String>("package"),
                            customTab = true,
                        ),
                    )
                    "openExternal" -> result.success(
                        open(
                            call.argument<String>("url"),
                            call.argument<String>("package"),
                            customTab = false,
                        ),
                    )
                    else -> result.notImplemented()
                }
            }
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, deviceChannelName)
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "profile" -> result.success(deviceProfile())
                    "setHighRefreshRate" -> {
                        setHighRefreshRate(call.argument<Boolean>("enabled") ?: false)
                        result.success(null)
                    }
                    else -> result.notImplemented()
                }
            }
    }

    private fun deviceProfile(): Map<String, Any?> {
        val activityManager = getSystemService(Context.ACTIVITY_SERVICE) as ActivityManager
        val memoryInfo = ActivityManager.MemoryInfo()
        activityManager.getMemoryInfo(memoryInfo)
        val powerManager = getSystemService(Context.POWER_SERVICE) as PowerManager
        val refreshRate = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) {
            display?.refreshRate
        } else {
            @Suppress("DEPRECATION")
            windowManager.defaultDisplay.refreshRate
        }
        val thermalStatus = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
            powerManager.currentThermalStatus
        } else {
            null
        }
        return mapOf(
            "lowRam" to activityManager.isLowRamDevice,
            "totalMemoryMb" to (memoryInfo.totalMem / (1024 * 1024)).toInt(),
            "refreshRate" to refreshRate,
            "powerSaver" to powerManager.isPowerSaveMode,
            "thermalStatus" to thermalStatus,
        )
    }

    private fun setHighRefreshRate(enabled: Boolean) {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.M) return
        try {
            val currentDisplay = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) {
                display
            } else {
                @Suppress("DEPRECATION")
                windowManager.defaultDisplay
            }
            val targetMode = currentDisplay?.supportedModes
                ?.maxByOrNull { it.refreshRate }
            val attributes = window.attributes
            attributes.preferredDisplayModeId = if (enabled) targetMode?.modeId ?: 0 else 0
            window.attributes = attributes
        } catch (_: Exception) {
            // 设备不允许切换显示模式时保持系统默认。
        }
    }

    private fun listBrowsers(requireCustomTabs: Boolean): List<Map<String, Any?>> {
        val pm = packageManager
        val viewIntent = Intent(Intent.ACTION_VIEW, Uri.parse("https://lostmedia.wikidot.com/"))
        val defaultPackage = pm.resolveActivity(viewIntent, PackageManager.MATCH_DEFAULT_ONLY)
            ?.activityInfo?.packageName
        val customTabsPackages = if (requireCustomTabs) {
            pm.queryIntentServices(
                Intent("android.support.customtabs.action.CustomTabsService"),
                0,
            ).mapNotNull { it.serviceInfo?.packageName }.toSet()
        } else {
            emptySet()
        }
        val resolved = if (requireCustomTabs) {
            pm.queryIntentActivities(viewIntent, 0)
                .filter { customTabsPackages.contains(it.activityInfo.packageName) }
        } else {
            pm.queryIntentActivities(viewIntent, 0)
        }
        return resolved
            .map { it.activityInfo.packageName }
            .distinct()
            .mapNotNull { pkg ->
                try {
                    val label = pm.getApplicationLabel(pm.getApplicationInfo(pkg, 0)).toString()
                    mapOf(
                        "package" to pkg,
                        "label" to label,
                        "isDefault" to (pkg == defaultPackage),
                        "supportsCustomTabs" to customTabsPackages.contains(pkg),
                    )
                } catch (_: Exception) {
                    null
                }
            }
    }

    private fun open(url: String?, pkg: String?, customTab: Boolean): Boolean {
        if (url.isNullOrBlank()) return false
        val uri = Uri.parse(url)
        if (uri.scheme != "https") return false
        val intent = Intent(Intent.ACTION_VIEW, uri).apply {
            addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
            if (!pkg.isNullOrBlank()) setPackage(pkg)
            if (customTab) {
                // 不绑定 CustomTabsService，仅请求浏览器以内嵌窗口样式打开。
                val extras = Bundle()
                extras.putBinder("android.support.customtabs.extra.SESSION", null)
                putExtras(extras)
                putExtra("android.support.customtabs.extra.TOOLBAR_COLOR", 0xFF1C1B18.toInt())
                putExtra("androidx.browser.customtabs.extra.SHARE_ENABLED", false)
                putExtra("android.support.customtabs.extra.EXTRA_ENABLE_INSTANT_APPS", true)
            }
        }
        return try {
            startActivity(intent)
            true
        } catch (_: ActivityNotFoundException) {
            false
        }
    }
}
