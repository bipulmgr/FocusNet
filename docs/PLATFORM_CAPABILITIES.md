# Platform capability matrix

| Capability | Android 10+ (FocusNet) | iPhone, iOS 16+ (FocusNet) |
| --- | --- | --- |
| List installed apps | Yes: apps with a launcher icon, via a `<queries>` intent (no `QUERY_ALL_PACKAGES`) | No. Apple's `FamilyActivityPicker` only; FocusNet receives opaque tokens |
| App names and icons | Yes | Shown inside Apple's picker and shield only |
| Cut internet for chosen apps | **Yes**: local `VpnService`, traffic discarded on device | **No.** Not possible for consumer apps (per-app VPN needs MDM) |
| Wi-Fi and mobile data | Both (one VPN covers every network) | n/a |
| Separate Wi-Fi-only / cellular-only blocking | Not implemented (not verified leak-free) | n/a |
| Shield apps so they can't be opened | No | **Yes**: ManagedSettings shields |
| Block list / allow list modes | Both | Both (`.specific` / `.all(except:)`) |
| Timed sessions that end while the app is closed | Yes: AlarmManager (exact if allowed) | Yes: DeviceActivity monitor extension (15-minute minimum interval, worked around with `warningTime`) |
| Pause / resume / extend | Yes | Yes |
| Recurring schedules | Yes (native alarms) | Not yet (planned via repeating DeviceActivity schedules) |
| Dismiss notifications of restricted apps | Optional, with Notification access | No. Users configure iOS Focus |
| Survives reboot | Yes (boot receiver, if VPN consent still held) | Shields persist; monitor still fires |
| Coexists with another VPN | No: Android allows one VPN; starting either ends the other | Unaffected |
| Root / jailbreak | Not required | Not required |
| Store requirements | Play VPN declaration, foreground-service declaration, prominent disclosure | Family Controls (Distribution) entitlement approval from Apple |

Sources checked December 2026: Android `VpnService.Builder` reference, Android 14 foreground-service types (`systemExempted` lists VPN apps), Google Play target API (API 36 required from 31 Aug 2026), Apple Family Controls / ManagedSettings / DeviceActivity documentation.
