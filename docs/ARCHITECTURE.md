# FocusNet architecture

## One codebase, two native halves

```
FocusNet/
  lib/                         Flutter app (all UI, state, storage) – shared by Android and iOS
    app/                       MaterialApp, GoRouter, theme tokens
    core/                      Riverpod providers, shared widgets, formatting
    data/                      models, SQLite (sqflite), repositories, SharedPreferences
    domain/                    pure logic: statistics, duration presets
    features/                  onboarding, dashboard, applications, focus, schedules, statistics, settings
  packages/focusnet_platform/  local Flutter plugin = the only native code
    lib/                       typed Dart API (FocusNetPlatform) + models
    android/…/platform/        Kotlin: VpnService firewall, engine, alarms, boot, notification filter
    ios/…/Sources/             Swift: Screen Time authorization, picker, shields, DeviceActivity
  ios/ScreenTimeExtensions/    Swift sources for the 3 iOS app extensions (added as Xcode targets on a Mac)
  android/, ios/               Flutter host projects (manifest, Gradle, Xcode)
```

The app imports one interface, `FocusNetPlatform`, and never knows which OS it is on beyond `PlatformCapabilities`. `flutter build appbundle` and `flutter build ipa` build from the same repository.

## Flutter ↔ native contract

* `MethodChannel('focusnet/platform')` for request/response (see `focusnet_platform_api.dart`).
* `EventChannel('focusnet/status')` streams `RestrictionStatus` whenever the native engine changes state.
* The UI renders `RestrictionStatus` exactly as native reports it. `enforcedPackages` is filled only after Android has established the tunnel, so the app never shows "offline" for something that is not.
* Unsupported calls return `FocusPlatformException('unsupported', …)`; a missing plugin degrades to `PlatformCapabilities.unsupported`, never to a fake success.

## Android: local per-app firewall

```
 restricted app ──► VPN tunnel (tun) ──► FocusVpnService drain loop ──► discarded
 every other app ─────────────────────► normal Wi-Fi / mobile data (not in the VPN)
```

* `VpnService.Builder.addAllowedApplication()` is called **only** for restricted packages; other apps are outside the VPN entirely. `addDisallowedApplication()` is never used.
* Routes `0.0.0.0/0` and `::/0`, plus in-tunnel DNS servers, so IPv4, IPv6, TCP, UDP, QUIC and DNS from restricted apps all land in the tunnel, on any network.
* The drain loop uses `poll(2)` on the tunnel fd plus a wake pipe: it sleeps in the kernel until packets arrive (no busy loop) and stops instantly.
* **Empty list guard**: `EnforcementPlanner` returns an empty list when nothing can be restricted, and the service refuses to `establish()` in that case (an empty allowed list would capture every app).
* FocusNet itself and protected packages (dialer, telecom, settings, emergency, cell broadcast, launcher, System UI) are never added.
* Reconfiguration builds the new tunnel before closing the old one, so there is no gap.
* Fail-safe: if the process dies or the tunnel closes, Android removes the VPN and all apps are online again.

### Session engine (`FocusEngine`)

The persisted `ActiveSession` (device-protected SharedPreferences) is the source of truth. Every entry point goes through the engine: Flutter calls, notification actions, alarms, boot, `onRevoke()`.

| Event | Handling |
| --- | --- |
| Expiry | `AlarmManager` exact alarm if the user allowed it, otherwise inexact allow-while-idle. Backed up by checks on screen-on/unlock and while draining packets. |
| Pause / resume | Pause closes the tunnel (all online) and cancels the alarm; resume shifts `endsAt` by the paused time. |
| Reboot / app update / time or zone change | `FocusBootReceiver` → `reconcile()`: resume an unexpired session if VPN consent still holds, end expired ones, re-arm schedules. |
| VPN revoked or another VPN starts | `onRevoke()` ends the session (reason `vpn_revoked`) and notifies; connectivity is already restored. |
| Uninstalled app | Skipped when building the tunnel; the rest stay blocked. |
| Process killed | Tunnel disappears (all online). `START_STICKY` and the next app open call `reconcile()`. |

History is queued natively (`pending_history`) because sessions often end while the UI is closed; the app drains it into SQLite on launch/resume.

### Schedules

`ScheduleManager` keeps one alarm per enabled schedule for its next start, computed with `java.time` in the device's current zone (DST gaps/overlaps handled; overnight windows end the next day). When it fires it starts a session whose end is pinned to the window end, then arms the following occurrence. If a session is already running, that occurrence is skipped.

### Notification management (optional)

`FocusNotificationFilter` (NotificationListenerService) cancels non-ongoing notifications posted by packages currently enforced, only when the session opted in. It reads package name, flags and category only, never content. Alarms, foreground-service notifications and protected apps are never touched.

## iOS: Screen Time shielding

iOS does not let a consumer app control another app's network access or enumerate installed apps. FocusNet therefore:

1. Requests `AuthorizationCenter.requestAuthorization(for: .individual)`.
2. Presents `FamilyActivityPicker` (SwiftUI) and stores the opaque `FamilyActivitySelection` in the App Group.
3. Applies `ManagedSettingsStore(named: "focusnet.session")` shields (blocklist: `.specific`; allowlist: `.all(except:)`).
4. Starts a `DeviceActivity` interval for the session; the monitor extension clears shields at the end. Sessions shorter than iOS's 15-minute minimum use a 15-minute interval with a `warningTime` that fires at the real end.

The UI calls this "shield", never "block internet".

## State management and storage

* Riverpod 3 (`Notifier`, `AsyncNotifier`, `StreamProvider`).
* SQLite (`sqflite`): `profiles`, `sessions`, `schedules`.
* SharedPreferences: theme, defaults, onboarding flag, manual app selection.
* No network access at all in release builds: the Android release manifest has no `INTERNET` permission.
