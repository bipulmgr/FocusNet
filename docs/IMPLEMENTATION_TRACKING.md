# Implementation tracking

Updated 4 December 2026.

| Phase | Status | Notes |
| --- | --- | --- |
| 1. Architecture + Android firewall proof of concept | ✅ code complete, ☐ device-verified | Kotlin VpnService firewall with addAllowedApplication, IPv4/IPv6 routes, in-tunnel DNS, poll-based drain, empty-list guard. Compiles in CI; real blocking must be verified on a phone (TESTING.md #1–8). |
| 2. Core app (listing, search, filters, toggles, VPN consent, status, restore) | ✅ | Live switches when a session runs; checkboxes + "Take N apps offline" otherwise. |
| 3. Focus mode (profiles, timer, expiry, background, persistence, override) | ✅ | Presets, custom modes, duplicate/delete, durations incl. until-time/custom/indefinite, pause/resume/extend, AlarmManager expiry, boot recovery, notification actions. |
| 4. iOS | ◐ | Plugin (auth, picker, shields, monitoring) done and built in CI. Extension targets must be added in Xcode; distribution entitlement pending Apple. See IOS_SETUP.md. |
| 5. Advanced (notifications, schedules, stats, history, dark mode, a11y) | ✅ Android | Schedules not on iOS yet. |
| 6. Testing + deployment | ◐ | 19 Dart tests + Kotlin unit tests + CI builds. Real-device checklist not yet run. Signing needs your upload key. |

## Not done / next
* Run the device checklist and fix what it finds.
* iOS schedules via repeating DeviceActivity schedules.
* Store listing assets from real devices.
