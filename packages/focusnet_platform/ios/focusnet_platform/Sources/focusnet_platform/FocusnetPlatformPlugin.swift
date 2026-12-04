import DeviceActivity
import FamilyControls
import Flutter
import ManagedSettings
import SwiftUI
import UIKit
import UserNotifications

/// iOS side of FocusNet.
///
/// iOS does not let a consumer app cut another app's internet access, and it
/// does not expose the installed-app list. The supported equivalent is Screen
/// Time: the user picks apps in Apple's FamilyActivityPicker, FocusNet applies
/// ManagedSettings shields to those opaque tokens, and a DeviceActivity
/// monitor extension removes the shields when the session's interval ends,
/// even if FocusNet is not running.
///
/// Requires the Family Controls capability (development entitlement works on
/// your own devices; App Store / TestFlight distribution needs Apple's
/// approval) and the App Group `group.io.github.bipulmgr.focusnet`, shared with
/// the extensions in `ios/ScreenTimeExtensions`.
public class FocusnetPlatformPlugin: NSObject, FlutterPlugin, FlutterStreamHandler {

  static let appGroup = "group.io.github.bipulmgr.focusnet"
  static let storeName = ManagedSettingsStore.Name("focusnet.session")
  static let activityName = DeviceActivityName("focusnet.session")
  /// DeviceActivity intervals must be at least 15 minutes long.
  static let minimumInterval: TimeInterval = 15 * 60

  private var sink: FlutterEventSink?

  private var defaults: UserDefaults { UserDefaults(suiteName: Self.appGroup) ?? .standard }

  public static func register(with registrar: FlutterPluginRegistrar) {
    let instance = FocusnetPlatformPlugin()
    let methods = FlutterMethodChannel(name: "focusnet/platform", binaryMessenger: registrar.messenger())
    registrar.addMethodCallDelegate(instance, channel: methods)
    let events = FlutterEventChannel(name: "focusnet/status", binaryMessenger: registrar.messenger())
    events.setStreamHandler(instance)
  }

  // MARK: - Events

  public func onListen(withArguments arguments: Any?, eventSink events: @escaping FlutterEventSink) -> FlutterError? {
    sink = events
    events(status())
    return nil
  }

  public func onCancel(withArguments arguments: Any?) -> FlutterError? {
    sink = nil
    return nil
  }

  private func emit() {
    let s = status()
    DispatchQueue.main.async { self.sink?(s) }
  }

  // MARK: - Methods

  public func handle(_ call: FlutterMethodCall, result: @escaping FlutterResult) {
    let args = call.arguments as? [String: Any] ?? [:]
    switch call.method {
    case "getPlatformCapabilities":
      result([
        "platform": "ios",
        "supportsAppDiscovery": false,
        "supportsPerAppNetworkBlocking": false,
        "supportsApplicationShielding": true,
        "supportsNotificationDismissal": false,
        "supportsScheduledRestrictions": false,
        "supportsNativeAppPicker": true,
        "osVersion": "iOS \(UIDevice.current.systemVersion)",
      ])
    case "getPermissionStatus":
      let auth: String
      switch AuthorizationCenter.shared.authorizationStatus {
      case .approved: auth = "granted"
      case .denied: auth = "denied"
      default: auth = "notRequested"
      }
      UNUserNotificationCenter.current().getNotificationSettings { settings in
        let notif = settings.authorizationStatus == .authorized || settings.authorizationStatus == .provisional
        DispatchQueue.main.async {
          result([
            "vpn": "notApplicable",
            "postNotifications": notif ? "granted" : "notRequested",
            "notificationListener": "notApplicable",
            "exactAlarms": "notApplicable",
            "familyControls": auth,
            "otherVpnActive": false,
          ])
        }
      }
    case "requestScreenTimeAuthorization":
      Task { @MainActor in
        do {
          try await AuthorizationCenter.shared.requestAuthorization(for: .individual)
          result(AuthorizationCenter.shared.authorizationStatus == .approved)
        } catch {
          result(FlutterError(code: "screen_time_denied", message: Self.describe(error), details: nil))
        }
      }
    case "requestNotificationPermission":
      UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound]) { granted, _ in
        DispatchQueue.main.async { result(granted) }
      }
    case "openNativeApplicationPicker":
      presentPicker(result: result)
    case "startFocusSession":
      result(guarded { try self.start(args) })
    case "stopFocusSession":
      finish(reason: "user")
      result(status())
    case "restoreAllAccess":
      finish(reason: "restore_all")
      ManagedSettingsStore(named: Self.storeName).clearAllSettings()
      result(status())
    case "pauseFocusSession":
      result(guarded { try self.pause() })
    case "resumeFocusSession":
      result(guarded { try self.resume() })
    case "extendFocusSession":
      let by = (args["byMs"] as? NSNumber)?.doubleValue ?? 0
      result(guarded { try self.extend(byMs: by) })
    case "getRestrictionStatus":
      expireIfNeeded()
      result(status())
    case "drainHistory":
      let list = defaults.array(forKey: Keys.history) ?? []
      defaults.removeObject(forKey: Keys.history)
      result(list)
    case "getInstalledApplications", "getAppIcon", "updateRestrictedApplications",
         "openNotificationListenerSettings", "openExactAlarmSettings", "openVpnSettings",
         "scheduleFocusSessions", "cancelScheduledSession":
      result(FlutterError(code: "unsupported", message: "This is not available on iPhone.", details: nil))
    case "requestVpnPermission":
      result(false)
    default:
      result(FlutterMethodNotImplemented)
    }
  }

  // MARK: - Session engine

  enum Keys {
    static let session = "session"
    static let selection = "selection"
    static let history = "pending_history"
    static let lastEnd = "last_end_reason"
  }

  struct EngineError: Error {
    let code: String
    let message: String
  }

  private func guarded(_ body: () throws -> Void) -> Any {
    do {
      try body()
      return status()
    } catch let e as EngineError {
      return FlutterError(code: e.code, message: e.message, details: nil)
    } catch {
      return FlutterError(code: "native_error", message: Self.describe(error), details: nil)
    }
  }

  private var selection: FamilyActivitySelection {
    get {
      guard let data = defaults.data(forKey: Keys.selection),
            let s = try? JSONDecoder().decode(FamilyActivitySelection.self, from: data) else {
        return FamilyActivitySelection()
      }
      return s
    }
    set { defaults.set(try? JSONEncoder().encode(newValue), forKey: Keys.selection) }
  }

  private var session: [String: Any]? {
    get { defaults.dictionary(forKey: Keys.session) }
    set { defaults.set(newValue, forKey: Keys.session) }
  }

  private func nowMs() -> Double { Date().timeIntervalSince1970 * 1000 }

  private func start(_ args: [String: Any]) throws {
    guard AuthorizationCenter.shared.authorizationStatus == .approved else {
      throw EngineError(code: "screen_time_denied", message: "Allow Screen Time access to shield apps.")
    }
    let sel = selection
    let total = sel.applicationTokens.count + sel.categoryTokens.count + sel.webDomainTokens.count
    if total == 0 {
      throw EngineError(code: "empty_selection", message: "Choose apps with Screen Time first.")
    }
    if session != nil { finish(reason: "replaced") }
    let now = nowMs()
    let durationMs = (args["durationMs"] as? NSNumber)?.doubleValue
    var s: [String: Any] = [
      "sessionId": args["sessionId"] as? String ?? "s\(Int(now))",
      "sessionName": args["name"] as? String ?? "Focus",
      "mode": args["mode"] as? String ?? "blocklist",
      "startedAt": now,
      "pausedTotalMs": 0.0,
    ]
    if let p = args["profileId"] as? String { s["profileId"] = p }
    if let d = durationMs, d > 0 { s["endsAt"] = now + d; s["plannedMs"] = d }
    session = s
    defaults.removeObject(forKey: Keys.lastEnd)
    applyShields(mode: s["mode"] as? String ?? "blocklist")
    try monitorEnd()
    emit()
  }

  private func applyShields(mode: String) {
    let sel = selection
    let store = ManagedSettingsStore(named: Self.storeName)
    if mode == "allowlist" {
      // Shield everything except the picked apps.
      store.shield.applicationCategories = .all(except: sel.applicationTokens)
      store.shield.webDomainCategories = .all()
    } else {
      store.shield.applications = sel.applicationTokens.isEmpty ? nil : sel.applicationTokens
      store.shield.applicationCategories = sel.categoryTokens.isEmpty ? nil : .specific(sel.categoryTokens)
      store.shield.webDomains = sel.webDomainTokens.isEmpty ? nil : sel.webDomainTokens
    }
  }

  /// Arms the DeviceActivity interval whose end (or end warning) makes the
  /// monitor extension remove the shields while FocusNet is not running.
  private func monitorEnd() throws {
    let center = DeviceActivityCenter()
    center.stopMonitoring([Self.activityName])
    guard let s = session, let endsAt = s["endsAt"] as? Double, s["pausedAt"] == nil else { return }
    let start = Date()
    let end = Date(timeIntervalSince1970: endsAt / 1000)
    let length = end.timeIntervalSince(start)
    let cal = Calendar.current
    let comps: (Date) -> DateComponents = { cal.dateComponents([.year, .month, .day, .hour, .minute, .second], from: $0) }
    let schedule: DeviceActivitySchedule
    if length >= Self.minimumInterval {
      schedule = DeviceActivitySchedule(intervalStart: comps(start), intervalEnd: comps(end), repeats: false)
    } else {
      // Short session: use a 15-minute interval and a warning that fires at the real end.
      let padded = start.addingTimeInterval(Self.minimumInterval)
      let warning = cal.dateComponents([.minute, .second], from: end, to: padded)
      schedule = DeviceActivitySchedule(
        intervalStart: comps(start), intervalEnd: comps(padded), repeats: false, warningTime: warning)
    }
    do {
      try center.startMonitoring(Self.activityName, during: schedule)
    } catch {
      throw EngineError(
        code: "scheduling_failed",
        message: "iOS could not schedule the end of this session (\(Self.describe(error))). End it manually from FocusNet.")
    }
  }

  private func pause() throws {
    guard var s = session else { throw EngineError(code: "no_session", message: "There is no active focus session.") }
    if s["pausedAt"] != nil { return }
    s["pausedAt"] = nowMs()
    session = s
    ManagedSettingsStore(named: Self.storeName).clearAllSettings()
    DeviceActivityCenter().stopMonitoring([Self.activityName])
    emit()
  }

  private func resume() throws {
    guard var s = session else { throw EngineError(code: "no_session", message: "There is no active focus session.") }
    guard let pausedAt = s["pausedAt"] as? Double else { return }
    let pausedFor = max(0, nowMs() - pausedAt)
    s["pausedAt"] = nil
    s["pausedTotalMs"] = ((s["pausedTotalMs"] as? Double) ?? 0) + pausedFor
    if let end = s["endsAt"] as? Double { s["endsAt"] = end + pausedFor }
    session = s
    applyShields(mode: s["mode"] as? String ?? "blocklist")
    try monitorEnd()
    emit()
  }

  private func extend(byMs: Double) throws {
    guard var s = session else { throw EngineError(code: "no_session", message: "There is no active focus session.") }
    guard let end = s["endsAt"] as? Double, byMs > 0 else { return }
    s["endsAt"] = end + byMs
    s["plannedMs"] = ((s["plannedMs"] as? Double) ?? 0) + byMs
    session = s
    try monitorEnd()
    emit()
  }

  private func expireIfNeeded() {
    guard let s = session, s["pausedAt"] == nil, let end = s["endsAt"] as? Double, nowMs() >= end else { return }
    finish(reason: "expired")
  }

  private func finish(reason: String) {
    ManagedSettingsStore(named: Self.storeName).clearAllSettings()
    DeviceActivityCenter().stopMonitoring([Self.activityName])
    if let s = session {
      let now = nowMs()
      let endedAt = reason == "expired" ? min(now, (s["endsAt"] as? Double) ?? now) : now
      let started = (s["startedAt"] as? Double) ?? now
      let paused = (s["pausedTotalMs"] as? Double) ?? 0
      var entry: [String: Any] = [
        "sessionId": s["sessionId"] as? String ?? "",
        "name": s["sessionName"] as? String ?? "Focus",
        "startedAt": Int(started),
        "endedAt": Int(endedAt),
        "focusedMs": Int(max(0, endedAt - started - paused)),
        "packages": [String](),
        "endReason": reason,
      ]
      if let p = s["profileId"] { entry["profileId"] = p }
      if let planned = s["plannedMs"] as? Double { entry["plannedMs"] = Int(planned) }
      var list = defaults.array(forKey: Keys.history) ?? []
      list.append(entry)
      defaults.set(list, forKey: Keys.history)
    }
    session = nil
    defaults.set(reason, forKey: Keys.lastEnd)
    emit()
  }

  private func status() -> [String: Any?] {
    let lastEnd = defaults.string(forKey: Keys.lastEnd)
    guard let s = session else {
      return ["state": "idle", "lastEndReason": lastEnd]
    }
    let paused = s["pausedAt"] != nil
    let sel = selection
    let tokens = sel.applicationTokens.count + sel.categoryTokens.count + sel.webDomainTokens.count
    // Tokens are opaque; report placeholders so the UI can show a count.
    let placeholders = (0..<tokens).map { "shield.\($0)" }
    return [
      "state": paused ? "paused" : "active",
      "sessionId": s["sessionId"],
      "sessionName": s["sessionName"],
      "profileId": s["profileId"],
      "mode": s["mode"] ?? "blocklist",
      "selectedPackages": placeholders,
      "enforcedPackages": paused ? [String]() : placeholders,
      "startedAt": (s["startedAt"] as? Double).map { Int($0) },
      "endsAt": (s["endsAt"] as? Double).map { Int($0) },
      "pausedAt": (s["pausedAt"] as? Double).map { Int($0) },
      "pausedTotalMs": Int((s["pausedTotalMs"] as? Double) ?? 0),
      "notificationManagement": false,
      "lastEndReason": lastEnd,
    ]
  }

  // MARK: - Picker

  private func presentPicker(result: @escaping FlutterResult) {
    guard AuthorizationCenter.shared.authorizationStatus == .approved else {
      result(FlutterError(code: "screen_time_denied", message: "Allow Screen Time access first.", details: nil))
      return
    }
    guard let root = Self.topViewController() else {
      result(FlutterError(code: "no_activity", message: "Open FocusNet to choose apps.", details: nil))
      return
    }
    let model = PickerModel(selection: selection)
    var host: UIHostingController<PickerView>?
    let view = PickerView(model: model) { [weak self] saved in
      if saved, let self {
        self.selection = model.selection
        if let s = self.session, s["pausedAt"] == nil { self.applyShields(mode: s["mode"] as? String ?? "blocklist") }
      }
      host?.dismiss(animated: true)
      let sel = self?.selection ?? FamilyActivitySelection()
      result([
        "applications": sel.applicationTokens.count,
        "categories": sel.categoryTokens.count,
        "webDomains": sel.webDomainTokens.count,
      ])
    }
    host = UIHostingController(rootView: view)
    root.present(host!, animated: true)
  }

  private static func topViewController() -> UIViewController? {
    let scene = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first
    var top = scene?.windows.first(where: { $0.isKeyWindow })?.rootViewController
    while let presented = top?.presentedViewController { top = presented }
    return top
  }

  static func describe(_ error: Error) -> String {
    (error as NSError).localizedDescription
  }
}

final class PickerModel: ObservableObject {
  @Published var selection: FamilyActivitySelection
  init(selection: FamilyActivitySelection) { self.selection = selection }
}

struct PickerView: View {
  @ObservedObject var model: PickerModel
  let done: (Bool) -> Void

  var body: some View {
    NavigationView {
      FamilyActivityPicker(selection: $model.selection)
        .navigationTitle("Apps to shield")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
          ToolbarItem(placement: .cancellationAction) { Button("Cancel") { done(false) } }
          ToolbarItem(placement: .confirmationAction) { Button("Done") { done(true) } }
        }
    }
  }
}
