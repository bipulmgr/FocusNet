# Google Play default store listing

Everything for **Grow users › Store presence › Main store listing** in Play Console, ready to paste. Each text block below is plain text: copy what is inside the box.

## App details

### App name (8/30)

```
FocusNet
```

### Short description (73/80)

```
Take chosen apps offline for a set time. Everything else stays connected.
```

### Full description (3149/4,000)

```
FocusNet takes the apps you choose offline for a set time, so you can focus without deleting anything or switching your phone off. Messaging and social apps go quiet, while the apps you need for work, such as email, your browser, maps and calls, stay connected. When the timer ends, access comes back on its own.

HOW IT WORKS
Pick a focus mode or a few apps, choose how long, and tap Start. FocusNet uses Android's VpnService to create a local VPN that runs only on your phone. Only the apps being taken offline are routed into it, and their traffic is discarded on the device. Apps that stay online are not routed through the VPN at all.

YOUR DATA STAYS ON YOUR PHONE
• The VPN does not connect to any server. No traffic leaves your device through FocusNet.
• FocusNet does not read, decrypt, log, store or share the traffic of any app, and installs no certificates.
• No account, no ads, no analytics, no tracking. The app does not request internet permission.
• Your modes, schedules and session history are stored only on your device and are deleted when you uninstall the app.

FOCUS SESSIONS
• Timer from 5 minutes to 4 hours, until a set time, or until you turn it off
• Pause, resume, extend or end a session at any time
• A notification shows the time left, with Pause and End buttons
• "Restore all internet" is always one tap away
• Sessions end on time even when FocusNet is closed and continue after a restart

FOCUS MODES
• Ready-made modes: Meeting, Work, Study, Deep focus, Sleep and Personal time
• Create, edit, duplicate and delete your own modes
• Block list (take chosen apps offline) or allow list (keep only chosen apps online)

YOUR APPS
• Search, filter and see at a glance which apps are online or offline
• Select all, none, or common distractions in one tap
• Phone, Settings, emergency apps and FocusNet itself can never be taken offline

SCHEDULES
• Recurring sessions on weekdays, at night, or across midnight
• Time zone and daylight saving time aware

STATISTICS
• Time focused today and this week, your streak, completed sessions, average session length and most restricted apps, all calculated on your device

OPTIONAL: QUIETER NOTIFICATIONS
Some apps can still receive notifications through Google services while they are offline. If you grant Notification access, FocusNet dismisses notifications from restricted apps during a session. It only checks which app posted a notification and never reads its content.

ALSO
• Light and dark themes, large text support, screen reader labels and haptic feedback
• Works on Android 10 and newer

GOOD TO KNOW
• Android allows only one VPN at a time. If you start another VPN, FocusNet ends the session and all apps go back online.
• Phone calls and SMS are never affected.
• You can turn the VPN off at any time from FocusNet or from Android's VPN settings.

ABOUT THE VPN PERMISSION
FocusNet's core feature, taking selected apps offline, is built on Android's VpnService. Before Android asks for VPN permission, FocusNet explains what the VPN does. The VPN is local: it is not used to change your location, hide your IP address, redirect traffic, or show or block ads.
```

## Graphics

| Play Console field | File | Spec it meets |
| --- | --- | --- |
| App icon | [`icon_512.png`](icon_512.png) | 512 x 512 PNG, under 1 MB. Full square, Play rounds the corners. |
| Feature graphic | [`feature_graphic_1024x500.png`](feature_graphic_1024x500.png) | 1024 x 500 PNG, 24-bit, no alpha |
| Phone screenshots | [`screenshots/phone/`](screenshots/phone) (8) | 1080 x 1920 (9:16), 24-bit PNG. At least 4 at 1080 px, so the listing qualifies for large-format promotion. |
| 7-inch tablet screenshots | [`screenshots/tablet_7in/`](screenshots/tablet_7in) (5) | 1080 x 1920 (9:16), 720 x 1280 dp |
| 10-inch tablet screenshots | [`screenshots/tablet_10in/`](screenshots/tablet_10in) (5) | 1440 x 2560 (9:16), 800 x 1422 dp |
| Foldable screenshots | [`screenshots/foldable/`](screenshots/foldable) (6) | Inner square 2208 x 2208 (1:1) x2, inner wide 2560 x 1920 (4:3) x2, outer 1080 x 1728 (10:16) x2 |

Upload screenshots in file-name order. The phone set opens with a running session because that is the core of the app.

**Feature graphic alt text** (112/140):

```
FocusNet app icon and a focus session timer, with the text: Take distracting apps offline. Keep the rest online.
```

### About the screenshots

They are the app's real screens, rendered by widget tests (`test/store/store_screens_test.dart`) with sample apps, so app icons show as letters. FocusNet has no separate tablet layout yet, so the tablet and foldable shots show the phone layout stretched to the wider screen, which is what those devices show today. Tablet and foldable screenshots are optional in Play Console; leave them out if you prefer until a wide-screen layout exists.

## Other listing fields

* **App category:** Productivity
* **Tags:** pick from Play's list, for example Productivity, Time management
* **Contact email:** your support address (required)
* **Privacy policy URL:** a public link to `docs/PRIVACY_POLICY.md`

## Why the copy fits Google Play's VPN policy

* Play requires apps that use `VpnService` to document it in the listing. The full description explains under "How it works" and "About the VPN permission" that the VPN is local, which apps are routed into it, and that traffic is discarded on the device.
* It says no data leaves the device and nothing is read, logged or shared, which matches the Data safety answer "No data collected".
* It states the VPN is not used to redirect traffic or to show or block ads (Play rejects VPN apps that manipulate ads or traffic for monetization).
* No ranking or price words ("best", "#1", "free", "new"), no calls to action, no emoji or symbols in the short description, no claims about other apps' content.

## Rebuilding the assets

```bash
store/source/build.sh
```

It renders the screenshots with Flutter, the icon (`source/icon.svg`) and feature graphic (`source/feature.html`) with Playwright's Chromium, strips alpha with ImageMagick, and regenerates the iOS and web app icons from the same master.
