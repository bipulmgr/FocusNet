# Known limitations and troubleshooting

## Known limitations
* **Push notifications** to restricted apps can still arrive via Google Play services (Android) or APNs (iOS). Android: enable Notification access and "Dismiss their notifications". iOS: use iOS Focus.
* **One VPN at a time** on Android. FocusNet warns before starting if another VPN is connected.
* **Always-on VPN / "Block connections without VPN"**: if another app is the always-on VPN, Android refuses FocusNet's VPN. If FocusNet itself is set as always-on with lockdown, apps outside a session are unaffected, but disable lockdown to avoid surprises.
* **Allow-list mode** covers apps with a launcher icon that existed when the session started. Apps installed mid-session are not blocked.
* **Timer precision** on Android depends on the "Alarms & reminders" permission; without it, Doze can delay the end by several minutes (FocusNet also re-checks when you unlock the phone).
* **Wi-Fi-only or mobile-only blocking** is not offered: it could not be verified to be leak-free.
* **iOS** cannot cut internet per app; FocusNet shields apps instead. Schedules are Android-only for now.
* **Cached content**: a restricted app may still show what it downloaded earlier.

## Troubleshooting
| Symptom | Fix |
| --- | --- |
| "Android refused to start the FocusNet firewall" | Another VPN is set as always-on. Settings → Network → VPN → turn off always-on for it. |
| Session ended by itself | Another VPN started or FocusNet's VPN was disconnected in Settings. |
| App still online | Check it shows *Offline* on the Apps tab. Protected apps (phone, settings, emergency) can't be restricted. |
| Need everything back now | *Restore all internet* (Home/Settings), *End session* in the notification, or Settings → Network → VPN → FocusNet → Disconnect. |
| Nothing restricted after reboot | VPN consent may have been revoked; open FocusNet and start again. |
