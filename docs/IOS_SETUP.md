# iOS (phase 4): Screen Time shielding

## What works from this repo

* `flutter build ios --no-codesign` compiles the app and the Swift plugin (checked in CI).
* The plugin implements authorization, Apple's app picker, shields (block list and allow list), pause/resume/extend, and in-app expiry.
* `Runner/Runner.entitlements` requests Family Controls and the App Group `group.io.github.bipulmgr.focusnet`.

## Blockers that need you (and a Mac)

1. **Apple Developer Program** membership and Xcode on a Mac.
2. **Family Controls entitlement.** Development use works for any team on your own devices. For TestFlight or the App Store, request *Family Controls (Distribution)* at https://developer.apple.com/contact/request/family-controls-distribution for the app **and each extension** bundle ID. Approval is Apple's decision and can take weeks.
3. **App Group** `group.io.github.bipulmgr.focusnet` registered in the developer portal and enabled on the app and all three extensions.
4. **Add the three extension targets** in Xcode (they cannot be generated reliably without Xcode):
   * File → New → Target → *Device Activity Monitor Extension* → name `DeviceActivityMonitorExtension`, replace its Swift file with `ios/ScreenTimeExtensions/DeviceActivityMonitorExtension/DeviceActivityMonitorExtension.swift`.
   * *Shield Configuration Extension* → `ShieldConfigurationExtension`, same pattern.
   * *Shield Action Extension* → `ShieldActionExtension`, same pattern.
   * For each: set deployment target iOS 16.0, use the matching `Info.plist` and `.entitlements` from `ios/ScreenTimeExtensions/…`, enable Family Controls + App Groups capabilities, embed in Runner.
5. Without the monitor extension, shields still lift when the user opens FocusNet after the end time, but not while the app stays closed.

## Limitations to state in App Review notes

* FocusNet does not block network access on iPhone. It shields apps using Screen Time.
* Shielded apps may still receive notifications; users silence them with iOS Focus (Settings → Focus).
* DeviceActivity intervals have a 15-minute minimum; shorter sessions use the interval warning to end on time, which iOS may deliver a little late.
* Recurring schedules are Android-only in this version.
* True per-app VPN on iOS requires MDM (supervised devices) and is out of scope; it could be an enterprise edition.

## App Store checklist

- ☐ Family Controls (Distribution) approved for all bundle IDs
- ☐ Extensions added and embedded; archive succeeds (`flutter build ipa`)
- ☐ Privacy nutrition label: Data Not Collected
- ☐ Review notes: explain Screen Time usage and that no data leaves the device
- ☐ Screenshots from a real iPhone
