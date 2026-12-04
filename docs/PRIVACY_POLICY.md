# FocusNet privacy policy

_Last updated: 4 December 2026. Draft: have it reviewed before publishing._

FocusNet works entirely on your device. It has no account, no servers, no analytics, no advertising and no tracking SDKs. The Android release build does not even request internet permission.

## The local VPN (Android)
FocusNet uses Android's VpnService to create a VPN that exists only on your device. Traffic from the apps you choose to restrict is routed into it and discarded. FocusNet does not forward, decrypt, inspect, log, store or transmit that traffic, and installs no certificates. Apps you did not choose are not routed through the VPN.

## Data stored on your device
Focus modes, schedules, settings, and session history (start/end time, duration, which apps were restricted). Deleting the app deletes this data. It is excluded from cloud backup.

## App list
FocusNet reads the names and icons of apps with a home-screen icon so you can choose them. The list never leaves your device.

## Notification access (optional, Android)
If enabled, FocusNet checks which app posted a notification and dismisses it during a session when that app is restricted. It never reads or stores notification titles or content.

## iPhone
FocusNet uses Apple's Screen Time APIs. Apple provides opaque tokens, not the identity of the apps you pick. Data stays on your device.

## Sharing
FocusNet does not collect personal data, so it shares none.

## Children
FocusNet is not directed at children under 13.

## Contact
Use the support contact on the store listing.
