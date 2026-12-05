# Testing

## Automated (run on every push by `.github/workflows/ci.yml`)

| Suite | Command | Covers |
| --- | --- | --- |
| Dart unit + widget | `flutter test` | statistics, streaks, DST-safe day math, formatting, SQLite repositories and preset seeding, session flow (native-confirmed status, empty selection never reaches native, VPN disclosure gate, history import), schedule push to native |
| Plugin channel | `cd packages/focusnet_platform && flutter test` | method-channel contract, error mapping, unsupported degradation, pause math |
| Kotlin unit | `cd android && ./gradlew :focusnet_platform:testDebugUnitTest` | `EnforcementPlanner` (never self/protected, empty plan, allowlist), `ScheduleMath` (weekday, overnight, DST spring-forward), session focus time with pauses |
| Builds | CI `android` and `ios` jobs | debug APK, release AAB, iOS release build without codesigning |
| On device | `flutter test integration_test/app_test.dart` | real plugin: capabilities, app discovery, self not listed, empty blocklist rejected natively |

UI renders: `FOCUSNET_SCREENSHOTS=1 flutter test test/screenshots --update-goldens` writes `docs/screenshots/*.png` using a test double. They are widget renders, not device screenshots.

## Real-device checklist (manual, not yet executed)

None of these have been run yet: they need a physical Android phone (and an iPhone with the Family Controls entitlement for 18–19). Record device, Android version and result.

| # | Scenario | Expected | Result |
| --- | --- | --- | --- |
| 1 | Block WhatsApp, use Chrome | WhatsApp can't send/receive; Chrome loads pages | ☐ |
| 2 | Block Instagram, use Gmail | Instagram feed fails to load; Gmail syncs | ☐ |
| 3 | Block 4 apps at once | All four offline, others online | ☐ |
| 4 | Direct IPv4/IPv6 from a blocked app (e.g. a network tool app added to the list) | No connection on either family | ☐ |
| 5 | Unrestricted apps during a session | Normal speed, no VPN routing (check in Settings > VPN: only selected apps) | ☐ |
| 6 | Wi-Fi only | Blocking holds | ☐ |
| 7 | Mobile data only | Blocking holds | ☐ |
| 8 | Switch Wi-Fi → mobile during a session | Blocking holds, no leak | ☐ |
| 9 | Lock the phone 10 min | Still blocked after unlock | ☐ |
| 10 | Minimise / swipe away FocusNet | Still blocked; notification stays | ☐ |
| 11 | Let a 5-minute session expire (screen off) | Access returns; "finished" notification; history recorded | ☐ |
| 12 | End session (app, then notification button) | Access returns immediately | ☐ |
| 13 | Disconnect FocusNet in Settings > VPN | Session ends as "VPN turned off", all apps online | ☐ |
| 14 | Start another VPN app during a session | FocusNet session ends cleanly; warning shown before starting | ☐ |
| 15 | Reboot during a session | Session resumes after boot (or ends if expired) | ☐ |
| 16 | Message to a blocked Instagram / Messenger / Telegram | Arrives via Google's push service; with Notification access on, its notification is hidden and the app can't load the content. Incoming calls from these apps are snoozed | ☐ |
| 17 | Deny notification permission | Session still works; no status notification | ☐ |
| 18 | iOS: pick apps and shield | Shield screen appears when opening them | ☐ |
| 19 | iOS: shields removed at session end, app closed | Apps open normally | ☐ |
| 20 | Battery / memory over a 2-hour session | Note % drain and RSS (Android Studio profiler) | ☐ |
| 21 | Restore all internet | Everything online, no session | ☐ |
| 22 | Start with an empty selection | Refused with a message; no VPN key icon appears | ☐ |

Performance numbers must come from these device runs; none are claimed yet.
