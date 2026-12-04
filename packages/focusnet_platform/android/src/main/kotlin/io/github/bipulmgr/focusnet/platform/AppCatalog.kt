package io.github.bipulmgr.focusnet.platform

import android.content.Context
import android.content.Intent
import android.content.pm.ApplicationInfo
import android.content.pm.PackageManager
import android.graphics.Bitmap
import android.graphics.Canvas
import android.os.Build
import android.telecom.TelecomManager
import java.io.ByteArrayOutputStream

/** A launchable app as FocusNet sees it. */
data class CatalogApp(
    val packageName: String,
    val displayName: String,
    val isSystemApp: Boolean,
    val protectionReason: String?,
) {
    val isProtected: Boolean get() = protectionReason != null

    fun toMap(): Map<String, Any?> = mapOf(
        "packageName" to packageName,
        "displayName" to displayName,
        "isSystemApp" to isSystemApp,
        "isProtected" to isProtected,
        "protectionReason" to protectionReason,
    )
}

/**
 * Discovers launchable apps through a `<queries>` launcher-intent
 * declaration, so FocusNet does not need QUERY_ALL_PACKAGES (a Play
 * restricted permission). Apps without a launcher icon are background
 * services the user cannot meaningfully pick anyway.
 */
object AppCatalog {

    /** Packages that must stay online so the user never loses control or emergency access. */
    private val ALWAYS_PROTECTED = mapOf(
        "com.android.settings" to "System settings",
        "com.android.phone" to "Phone service",
        "com.android.server.telecom" to "Phone service",
        "com.android.emergency" to "Emergency information",
        "com.google.android.apps.safetyhub" to "Personal safety",
        "com.samsung.android.emergency" to "Emergency mode",
        "com.android.cellbroadcastreceiver" to "Emergency alerts",
        "com.google.android.cellbroadcastreceiver" to "Emergency alerts",
        "com.android.systemui" to "System UI",
    )

    fun protectedPackages(context: Context): Map<String, String> {
        val pm = context.packageManager
        val out = HashMap(ALWAYS_PROTECTED)
        out[context.packageName] = "FocusNet itself"
        val home = Intent(Intent.ACTION_MAIN).addCategory(Intent.CATEGORY_HOME)
        queryActivities(pm, home).forEach { out.putIfAbsent(it, "Home screen") }
        runCatching {
            (context.getSystemService(Context.TELECOM_SERVICE) as? TelecomManager)?.defaultDialerPackage
        }.getOrNull()?.let { out[it] = "Phone calls" }
        return out
    }

    fun launchableApps(context: Context, includeSystem: Boolean): List<CatalogApp> {
        val pm = context.packageManager
        val protected = protectedPackages(context)
        val launcher = Intent(Intent.ACTION_MAIN).addCategory(Intent.CATEGORY_LAUNCHER)
        val packages = queryActivities(pm, launcher).toSortedSet()
        return packages.asSequence()
            .filter { it != context.packageName }
            .mapNotNull { pkg ->
                val info = runCatching { appInfo(pm, pkg) }.getOrNull() ?: return@mapNotNull null
                if (!info.enabled) return@mapNotNull null
                val isSystem = (info.flags and ApplicationInfo.FLAG_SYSTEM) != 0 &&
                    (info.flags and ApplicationInfo.FLAG_UPDATED_SYSTEM_APP) == 0
                if (isSystem && !includeSystem && !protected.containsKey(pkg)) return@mapNotNull null
                CatalogApp(
                    packageName = pkg,
                    displayName = pm.getApplicationLabel(info).toString(),
                    isSystemApp = isSystem,
                    protectionReason = protected[pkg],
                )
            }
            .sortedBy { it.displayName.lowercase() }
            .toList()
    }

    fun isInstalled(context: Context, pkg: String): Boolean =
        runCatching { appInfo(context.packageManager, pkg) }.isSuccess

    fun iconPng(context: Context, pkg: String, sizePx: Int): ByteArray? = runCatching {
        val drawable = context.packageManager.getApplicationIcon(pkg)
        val size = sizePx.coerceIn(24, 256)
        val bmp = Bitmap.createBitmap(size, size, Bitmap.Config.ARGB_8888)
        val canvas = Canvas(bmp)
        drawable.setBounds(0, 0, size, size)
        drawable.draw(canvas)
        ByteArrayOutputStream().use { out ->
            bmp.compress(Bitmap.CompressFormat.PNG, 100, out)
            bmp.recycle()
            out.toByteArray()
        }
    }.getOrNull()

    private fun appInfo(pm: PackageManager, pkg: String): ApplicationInfo =
        if (Build.VERSION.SDK_INT >= 33) {
            pm.getApplicationInfo(pkg, PackageManager.ApplicationInfoFlags.of(0))
        } else {
            @Suppress("DEPRECATION")
            pm.getApplicationInfo(pkg, 0)
        }

    private fun queryActivities(pm: PackageManager, intent: Intent): List<String> {
        val list = if (Build.VERSION.SDK_INT >= 33) {
            pm.queryIntentActivities(intent, PackageManager.ResolveInfoFlags.of(0))
        } else {
            @Suppress("DEPRECATION")
            pm.queryIntentActivities(intent, 0)
        }
        return list.mapNotNull { it.activityInfo?.packageName }.distinct()
    }
}
