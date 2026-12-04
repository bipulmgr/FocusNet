import ManagedSettings

/// Handles taps on the shield. "Back to focus" closes the shielded app.
/// Ending the session is only possible from FocusNet itself (or by revoking
/// Screen Time access in Settings), so the user always keeps control.
class ShieldActionExtension: ShieldActionDelegate {
  override func handle(action: ShieldAction, for application: ApplicationToken, completionHandler: @escaping (ShieldActionResponse) -> Void) {
    completionHandler(.close)
  }

  override func handle(action: ShieldAction, for webDomain: WebDomainToken, completionHandler: @escaping (ShieldActionResponse) -> Void) {
    completionHandler(.close)
  }

  override func handle(action: ShieldAction, for category: ActivityCategoryToken, completionHandler: @escaping (ShieldActionResponse) -> Void) {
    completionHandler(.close)
  }
}
