# focusnet_platform

Local Flutter plugin used by FocusNet. One Dart API (`FocusNetPlatform`) over:

* **Android (Kotlin)**: `FocusVpnService` local per-app firewall, `FocusEngine` sessions, alarms, boot recovery, schedules, optional notification filter.
* **iOS (Swift)**: Screen Time authorization, FamilyActivityPicker, ManagedSettings shields, DeviceActivity monitoring.

See `../../docs/ARCHITECTURE.md`.
