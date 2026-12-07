package com.bipulmgr.focusnet.platform

import android.app.AppOpsManager
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.net.Uri
import android.os.Build
import android.provider.Settings

/**
 * Xiaomi (MIUI/HyperOS) "Autostart". While it is off, MIUI refuses to start
 * FocusNet in the background: the notification listener can't be bound
 * again after MIUI closes the app (so offline apps' notifications show), and
 * sessions don't resume after an update or restart.
 */
object OemAutostart {
    private const val MIUI_OP_AUTO_START = 10008

    fun isXiaomi(): Boolean = Build.MANUFACTURER.equals("Xiaomi", true) ||
        Build.BRAND.equals("Xiaomi", true) || Build.BRAND.equals("Redmi", true) || Build.BRAND.equals("POCO", true)

    /** "granted" | "denied" | "notRequested" (state unknown) | "notApplicable". */
    fun state(context: Context): String {
        if (!isXiaomi()) return "notApplicable"
        return runCatching {
            val ops = context.getSystemService(AppOpsManager::class.java)
            val m = AppOpsManager::class.java.getMethod(
                "checkOpNoThrow", Int::class.javaPrimitiveType, Int::class.javaPrimitiveType, String::class.java,
            )
            val mode = m.invoke(ops, MIUI_OP_AUTO_START, context.applicationInfo.uid, context.packageName) as Int
            if (mode == AppOpsManager.MODE_ALLOWED) "granted" else "denied"
        }.getOrDefault("notRequested")
    }

    fun settingsIntents(context: Context): List<Intent> = listOf(
        Intent().setComponent(ComponentName("com.miui.securitycenter", "com.miui.permcenter.autostart.AutoStartManagementActivity")),
        Intent(Settings.ACTION_APPLICATION_DETAILS_SETTINGS, Uri.parse("package:${context.packageName}")),
    )
}
