# FocusNet

**Control your connection. Protect your focus.**

FocusNet takes chosen apps offline for a set time (WhatsApp, Instagram, Telegram…) while everything else (Gmail, Chrome, Teams, calls) stays connected. When the timer ends, access comes back on its own.

* **Android 10+**: a real per-app firewall built on a local `VpnService`. Restricted apps' traffic is discarded on the device; nothing is sent to any server.
* **iPhone (iOS 16+)**: the closest thing Apple allows, Screen Time shields. Picked apps can't be opened during a session. iPhone does not allow per-app internet blocking, and FocusNet does not claim it.

One Flutter/Dart codebase drives both. The only native code is the local plugin in `packages/focusnet_platform` (Kotlin for Android, Swift for iOS) behind a single typed Dart API.

| Home, idle | Home, focusing | Session | Apps |
| --- | --- | --- | --- |
| ![](docs/screenshots/home_idle.png) | ![](docs/screenshots/home_active.png) | ![](docs/screenshots/session.png) | ![](docs/screenshots/apps.png) |

| Modes | Stats | Dark | Permissions |
| --- | --- | --- | --- |
| ![](docs/screenshots/modes.png) | ![](docs/screenshots/stats.png) | ![](docs/screenshots/home_active_dark.png) | ![](docs/screenshots/permissions.png) |

_These images are widget-test renders with sample apps (`test/screenshots`), not device screenshots._

## Features

* App list with search, filters, system-app toggle, select all / none / common distractions; protected apps (phone, settings, emergency, FocusNet) can never be restricted.
* Block-list and allow-list modes.
* Focus modes: Meeting, Work, Study, Deep focus, Sleep, Personal time, plus custom modes (create, edit, duplicate, delete).
* Timer: 5 min to 4 hr, until a time, custom, or until you turn it off. Pause, resume, extend, end.
* Sessions end on time even if FocusNet is closed, survive reboots, and stop cleanly if VPN access is revoked or another VPN starts.
* Ongoing notification with time left, Pause and End buttons. "Restore all internet" everywhere.
* Hides notifications from offline apps (Android, on by default, needs Notification access; never reads content). Apps like Instagram, Messenger and Telegram still receive messages through Google's push service while offline, so without this their notifications keep appearing.
* Recurring schedules (Android): weekdays, nights, overnight windows, DST and time-zone aware.
* Local statistics: today, week, streak, completion, average, most-restricted apps.
* Light and dark themes, dynamic type, haptics, accessible labels. No account, no analytics, no network permission in release.

## Run it

```bash
flutter pub get
flutter run                 # Android device/emulator (API 29+)
flutter test                # Dart tests
cd android && ./gradlew :focusnet_platform:testDebugUnitTest   # Kotlin tests
flutter build appbundle     # release AAB (see docs/RELEASE_ANDROID.md for signing)
```

### UI preview in a browser

```bash
flutter run -d chrome
```

The browser build is a preview of the screens only. Modes, schedules and settings are saved in the browser, but sessions can't start because a web page can't take other apps offline. A banner says so at the top.

### On an Android phone or emulator (Windows, macOS or Linux)

The firewall only runs on Android 10+.

* **Phone:** turn on Developer options (Settings › About phone › tap *Build number* 7 times), then turn on *USB debugging*. Plug the phone in, accept the prompt on the phone, and check that `flutter devices` lists it. On Windows you may need your phone maker's USB driver.
* **Emulator:** in Android Studio open *Device Manager*, create a Pixel device with a recent system image (API 34+), start it, and check `flutter devices`.
* Then run `flutter run` (or `flutter run -d <device id>`). To install a build without a cable, download `app-debug.apk` from the `focusnet-android` artifact of a CI run and open it on the phone.

Requires Flutter 3.50.1 (Dart 3.14) and JDK 17+. CI (`.github/workflows/ci.yml`) analyzes, tests, builds the APK/AAB and builds iOS without codesigning on every push.

## Docs

* [Architecture](docs/ARCHITECTURE.md)
* [Platform capability matrix](docs/PLATFORM_CAPABILITIES.md)
* [Play Internal testing release checklist](docs/RELEASE_ANDROID.md)
* [iOS setup, entitlements, App Store checklist](docs/IOS_SETUP.md)
* [Testing: automated suites and real-device checklist](docs/TESTING.md)
* [Known limitations and troubleshooting](docs/TROUBLESHOOTING.md)
* [Privacy policy draft](docs/PRIVACY_POLICY.md), [Terms draft](docs/TERMS.md)
* [Implementation tracking](docs/IMPLEMENTATION_TRACKING.md)

Fonts: Bricolage Grotesque and Figtree, bundled under the SIL Open Font License (`assets/fonts`).
