package community.lmwiki.lmwiki_app

import android.content.ActivityNotFoundException
import android.content.Intent
import android.content.pm.PackageManager
import android.net.Uri
import android.os.Bundle
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

/**
 * 浏览器选择桥：只暴露「列出已安装浏览器」与「按包名打开 https 链接」。
 *
 * 不读取 Cookie、不注入脚本、不替换 System WebView 内核；
 * Custom Tabs 只是浏览器提供的内嵌窗口。
 */
class MainActivity : FlutterActivity() {
    private val channelName = "community.lmwiki.lmwiki_app/web"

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
