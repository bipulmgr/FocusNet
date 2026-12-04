import DeviceActivity
import Foundation
import ManagedSettings

/// Removes FocusNet's shields when a session's DeviceActivity interval ends
/// (or, for sessions shorter than iOS's 15-minute minimum interval, when the
/// end warning fires). Runs even when the FocusNet app is not.
class DeviceActivityMonitorExtension: DeviceActivityMonitor {
  private let store = ManagedSettingsStore(named: ManagedSettingsStore.Name("focusnet.session"))
  private let defaults = UserDefaults(suiteName: "group.io.github.bipulmgr.focusnet")

  override func intervalDidEnd(for activity: DeviceActivityName) {
    super.intervalDidEnd(for: activity)
    endSession()
  }

  override func intervalWillEndWarning(for activity: DeviceActivityName) {
    super.intervalWillEndWarning(for: activity)
    endSession()
  }

  private func endSession() {
    store.clearAllSettings()
    guard let defaults, let s = defaults.dictionary(forKey: "session") else { return }
    let now = Date().timeIntervalSince1970 * 1000
    let started = (s["startedAt"] as? Double) ?? now
    let ends = (s["endsAt"] as? Double) ?? now
    let endedAt = min(now, ends)
    var entry: [String: Any] = [
      "sessionId": s["sessionId"] as? String ?? "",
      "name": s["sessionName"] as? String ?? "Focus",
      "startedAt": Int(started),
      "endedAt": Int(endedAt),
      "focusedMs": Int(max(0, endedAt - started - ((s["pausedTotalMs"] as? Double) ?? 0))),
      "packages": [String](),
      "endReason": "expired",
    ]
    if let p = s["profileId"] { entry["profileId"] = p }
    var list = defaults.array(forKey: "pending_history") ?? []
    list.append(entry)
    defaults.set(list, forKey: "pending_history")
    defaults.removeObject(forKey: "session")
    defaults.set("expired", forKey: "last_end_reason")
  }
}
