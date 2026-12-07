package com.bipulmgr.focusnet.platform

import android.Manifest
import android.app.Activity
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.net.Uri
import android.net.VpnService
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.provider.Settings
import io.flutter.embedding.engine.plugins.FlutterPlugin
import io.flutter.embedding.engine.plugins.activity.ActivityAware
import io.flutter.embedding.engine.plugins.activity.ActivityPluginBinding
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import io.flutter.plugin.common.PluginRegistry
import org.json.JSONArray
import org.json.JSONObject
import java.util.concurrent.Executors

/**
 * Flutter bridge. Translates channel calls into [FocusEngine] commands and
 * streams native status over `focusnet/status`. No business logic lives here.
 */
class FocusnetPlatformPlugin :
    FlutterPlugin,
    ActivityAware,
    MethodChannel.MethodCallHandler,
    PluginRegistry.ActivityResultListener,
    PluginRegistry.RequestPermissionsResultListener {

    private lateinit var context: Context
    private lateinit var methods: MethodChannel
    private lateinit var events: EventChannel
    private var activity: Activity? = null
    private var activityBinding: ActivityPluginBinding? = null
    private var pendingVpnResult: MethodChannel.Result? = null
    private var pendingNotifResult: MethodChannel.Result? = null
    private var statusListener: ((Map<String, Any?>) -> Unit)? = null
    private val io = Executors.newSingleThreadExecutor()
    private val main = Handler(Looper.getMainLooper())

    override fun onAttachedToEngine(binding: FlutterPlugin.FlutterPluginBinding) {
        context = binding.applicationContext
        FocusNotifications.ensureChannels(context)
        FocusNotificationFilter.ensureBound(context)
        methods = MethodChannel(binding.binaryMessenger, "focusnet/platform").also { it.setMethodCallHandler(this) }
        events = EventChannel(binding.binaryMessenger, "focusnet/status").also {
            it.setStreamHandler(object : EventChannel.StreamHandler {
                override fun onListen(arguments: Any?, sink: EventChannel.EventSink) {
                    val l: (Map<String, Any?>) -> Unit = { sink.success(it) }
                    statusListener = l
                    FocusEngine.addListener(l)
                    sink.success(FocusEngine.status(context))
                }

                override fun onCancel(arguments: Any?) {
                    statusListener?.let { FocusEngine.removeListener(it) }
                    statusListener = null
                }
            })
        }
        // The UI opening is a good moment to repair state (e.g. process was killed).
        FocusEngine.reconcile(context)
    }

    override fun onDetachedFromEngine(binding: FlutterPlugin.FlutterPluginBinding) {
        methods.setMethodCallHandler(null)
        events.setStreamHandler(null)
        statusListener?.let { FocusEngine.removeListener(it) }
        io.shutdown()
    }

    // ------------------------------------------------------------- activity

    override fun onAttachedToActivity(binding: ActivityPluginBinding) {
        activity = binding.activity
        activityBinding = binding
        binding.addActivityResultListener(this)
        binding.addRequestPermissionsResultListener(this)
    }

    override fun onDetachedFromActivityForConfigChanges() = onDetachedFromActivity()
    override fun onReattachedToActivityForConfigChanges(binding: ActivityPluginBinding) = onAttachedToActivity(binding)

    override fun onDetachedFromActivity() {
        activityBinding?.removeActivityResultListener(this)
        activityBinding?.removeRequestPermissionsResultListener(this)
        activityBinding = null
        activity = null
    }

    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?): Boolean {
        if (requestCode != REQ_VPN) return false
        pendingVpnResult?.success(VpnService.prepare(context) == null)
        pendingVpnResult = null
        return true
    }

    override fun onRequestPermissionsResult(requestCode: Int, permissions: Array<out String>, grantResults: IntArray): Boolean {
        if (requestCode != REQ_NOTIF) return false
        pendingNotifResult?.success(grantResults.firstOrNull() == PackageManager.PERMISSION_GRANTED)
        pendingNotifResult = null
        return true
    }

    // -------------------------------------------------------------- methods

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        try {
            when (call.method) {
                "getPlatformCapabilities" -> result.success(
                    mapOf(
                        "platform" to "android",
                        "supportsAppDiscovery" to true,
                        "supportsPerAppNetworkBlocking" to true,
                        "supportsApplicationShielding" to false,
                        "supportsNotificationDismissal" to true,
                        "supportsScheduledRestrictions" to true,
                        "supportsNativeAppPicker" to false,
                        "osVersion" to "Android ${Build.VERSION.RELEASE} (API ${Build.VERSION.SDK_INT})",
                    ),
                )
                "getInstalledApplications" -> {
                    val includeSystem = call.argument<Boolean>("includeSystem") ?: false
                    background(result) { AppCatalog.launchableApps(context, includeSystem).map { it.toMap() } }
                }
                "getAppIcon" -> {
                    val pkg = call.argument<String>("packageName") ?: return result.error("bad_args", "packageName missing", null)
                    val size = call.argument<Int>("sizePx") ?: 96
                    background(result) { AppCatalog.iconPng(context, pkg, size) }
                }
                "getPermissionStatus" -> result.success(permissionStatus())
                "requestVpnPermission" -> requestVpn(result)
                "requestNotificationPermission" -> requestNotifications(result)
                "openNotificationListenerSettings" -> {
                    val component = ComponentName(context, FocusNotificationFilter::class.java)
                    val detail = Intent(Settings.ACTION_NOTIFICATION_LISTENER_DETAIL_SETTINGS)
                        .putExtra(Settings.EXTRA_NOTIFICATION_LISTENER_COMPONENT_NAME, component.flattenToString())
                    if (Build.VERSION.SDK_INT < 30 || !launch(detail)) launch(Intent(Settings.ACTION_NOTIFICATION_LISTENER_SETTINGS))
                    result.success(null)
                }
                "setSilenceDuringSessions" -> {
                    RingSilencer.setSessionSilenceEnabled(context, call.argument<Boolean>("enabled") ?: true)
                    result.success(null)
                }
                "openAutostartSettings" -> {
                    OemAutostart.settingsIntents(context).firstOrNull { launch(it) }
                    result.success(null)
                }
                "openExactAlarmSettings" -> {
                    if (Build.VERSION.SDK_INT >= 31) {
                        launch(Intent(Settings.ACTION_REQUEST_SCHEDULE_EXACT_ALARM, Uri.parse("package:${context.packageName}")))
                    }
                    result.success(null)
                }
                "openVpnSettings" -> { launch(Intent(Settings.ACTION_VPN_SETTINGS)); result.success(null) }
                "requestScreenTimeAuthorization", "openNativeApplicationPicker" ->
                    result.error("unsupported", "Screen Time is an iOS feature. Android uses the per-app firewall.", null)
                "startFocusSession" -> engine(result) {
                    val args = call.arguments as? Map<*, *> ?: emptyMap<String, Any?>()
                    FocusEngine.start(context, JSONObject(args))
                }
                "updateRestrictedApplications" -> engine(result) {
                    FocusEngine.updatePackages(context, call.argument<List<String>>("packages") ?: emptyList())
                }
                "pauseFocusSession" -> engine(result) { FocusEngine.pause(context) }
                "resumeFocusSession" -> engine(result) { FocusEngine.resume(context) }
                "extendFocusSession" -> engine(result) {
                    val by = (call.argument<Number>("byMs") ?: 0).toLong()
                    if (by <= 0) throw EngineException("bad_args", "Extension must be positive.")
                    FocusEngine.extend(context, by)
                }
                "stopFocusSession" -> engine(result) { FocusEngine.stop(context, "user") }
                "restoreAllAccess" -> engine(result) { FocusEngine.restoreAll(context) }
                "getRestrictionStatus" -> result.success(FocusEngine.status(context))
                "drainHistory" -> {
                    val arr = SessionStore.get(context).drainHistory()
                    result.success((0 until arr.length()).map { jsonToMap(arr.getJSONObject(it)) })
                }
                "scheduleFocusSessions" -> {
                    val list = call.argument<List<Map<String, Any?>>>("schedules") ?: emptyList()
                    ScheduleManager.setAll(context, JSONArray(list.map { JSONObject(it) }))
                    result.success(null)
                }
                "cancelScheduledSession" -> {
                    ScheduleManager.cancel(context, call.argument<String>("id") ?: "")
                    result.success(null)
                }
                else -> result.notImplemented()
            }
        } catch (e: EngineException) {
            result.error(e.code, e.message, null)
        } catch (e: Exception) {
            result.error("native_error", e.message ?: e.javaClass.simpleName, null)
        }
    }

    private fun engine(result: MethodChannel.Result, block: () -> Unit) {
        block()
        result.success(FocusEngine.status(context))
    }

    private fun <T> background(result: MethodChannel.Result, work: () -> T) {
        io.execute {
            val outcome = runCatching(work)
            main.post {
                outcome.fold(
                    onSuccess = { result.success(it) },
                    onFailure = { result.error("native_error", it.message, null) },
                )
            }
        }
    }

    private fun permissionStatus(): Map<String, Any?> {
        val notifGranted = Build.VERSION.SDK_INT < 33 ||
            context.checkSelfPermission(Manifest.permission.POST_NOTIFICATIONS) == PackageManager.PERMISSION_GRANTED
        return mapOf(
            "vpn" to if (VpnService.prepare(context) == null) "granted" else "notRequested",
            "postNotifications" to if (notifGranted) "granted" else "denied",
            "notificationListener" to if (FocusNotificationFilter.isGranted(context)) "granted" else "notRequested",
            "exactAlarms" to if (FocusEngine.canScheduleExact(context)) "granted" else "denied",
            "familyControls" to "notApplicable",
            "otherVpnActive" to FocusEngine.otherVpnActive(context),
            "autostart" to OemAutostart.state(context),
        )
    }

    private fun requestVpn(result: MethodChannel.Result) {
        val intent = VpnService.prepare(context) ?: return result.success(true)
        val act = activity ?: return result.error("no_activity", "Open FocusNet to allow the VPN.", null)
        if (pendingVpnResult != null) return result.error("busy", "A VPN request is already showing.", null)
        pendingVpnResult = result
        act.startActivityForResult(intent, REQ_VPN)
    }

    private fun requestNotifications(result: MethodChannel.Result) {
        if (Build.VERSION.SDK_INT < 33) return result.success(true)
        if (context.checkSelfPermission(Manifest.permission.POST_NOTIFICATIONS) == PackageManager.PERMISSION_GRANTED) {
            return result.success(true)
        }
        val act = activity ?: return result.error("no_activity", "Open FocusNet to allow notifications.", null)
        if (pendingNotifResult != null) return result.error("busy", "A permission request is already showing.", null)
        pendingNotifResult = result
        act.requestPermissions(arrayOf(Manifest.permission.POST_NOTIFICATIONS), REQ_NOTIF)
    }

    private fun launch(intent: Intent): Boolean = runCatching {
        val act = activity
        if (act != null) act.startActivity(intent) else context.startActivity(intent.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK))
    }.isSuccess

    private fun jsonToMap(o: JSONObject): Map<String, Any?> = o.keys().asSequence().associateWith { k ->
        when (val v = o.get(k)) {
            JSONObject.NULL -> null
            is JSONArray -> (0 until v.length()).map { v.get(it) }
            else -> v
        }
    }

    companion object {
        private const val REQ_VPN = 0x4E01
        private const val REQ_NOTIF = 0x4E02
    }
}
