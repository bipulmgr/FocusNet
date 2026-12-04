# Android release: Google Play Internal testing

Status legend: ☐ to do by you, ✅ done in the repo.

## 1. One-time: create the upload key (on your computer)

```bash
keytool -genkeypair -v -keystore focusnet-upload.jks -keyalg RSA -keysize 4096 \
  -validity 10000 -alias focusnet-upload
```

Keep `focusnet-upload.jks` and its passwords outside the repository (the repo is **public**; `*.jks` and `android/key.properties` are git-ignored). Back it up. Play App Signing will hold the real app-signing key; this is only the upload key.

### Option A: build locally

Create `android/key.properties` (git-ignored):

```properties
storeFile=/absolute/path/to/focusnet-upload.jks
storePassword=…
keyAlias=focusnet-upload
keyPassword=…
```

On Windows, write the path with forward slashes, for example `storeFile=C:/Users/you/keys/focusnet-upload.jks`. Backslashes are read as escape characters and the key won't be found.

Then:

```bash
flutter build appbundle --release
# → build/app/outputs/bundle/release/app-release.aab
```

Check that the bundle is signed with your upload key and not the debug key:

```bash
keytool -printcert -jarfile build/app/outputs/bundle/release/app-release.aab
# Owner should be your name (CN=…), not "CN=Android Debug"
```

If the build says it is falling back to the debug key, Gradle didn't find `android/key.properties` or the `storeFile` path in it.

Windows: if a build fails with `Could not close incremental caches`, it is Kotlin's incremental compiler tripping over the project and the Flutter pub cache being on different drives. `android/gradle.properties` sets `kotlin.incremental=false` to avoid it; after pulling that change, run `flutter clean` once and build again.

### Option B: build on GitHub Actions

Add these repository secrets (Settings → Secrets and variables → Actions):

| Secret | Value |
| --- | --- |
| `FOCUSNET_UPLOAD_KEYSTORE_BASE64` | `base64 -w0 focusnet-upload.jks` (macOS: `base64 -i focusnet-upload.jks`) |
| `FOCUSNET_KEYSTORE_PASSWORD` | store password |
| `FOCUSNET_KEY_ALIAS` | `focusnet-upload` |
| `FOCUSNET_KEY_PASSWORD` | key password |

The `CI` workflow then uploads a signed `app-release.aab` artifact. Without the secrets it still builds, but signs with the debug key and prints a warning; Play rejects debug-signed bundles.

## 2. Versioning

`version: 0.1.0+1` in `pubspec.yaml` → versionName `0.1.0`, versionCode `1`. Bump the `+N` for every upload.

## 3. Play Console checklist

- ☐ Create the app (default language, app name **FocusNet**, type App, Free).
- ☐ Application ID is `io.github.bipulmgr.focusnet` (permanent after the first upload; change `applicationId` in `android/app/build.gradle.kts` first if you want another).
- ☐ Testing → Internal testing → create a release, upload `app-release.aab`, add tester emails/Google Group, roll out.
- ☐ **App content → VPN service declaration** (`VpnService`). Category: device security / firewall–style "app usage control". Suggested text:
  > FocusNet is a personal focus tool that lets the user take selected apps offline for a chosen time. It uses VpnService to create a local, on-device VPN that includes only the apps the user selects (addAllowedApplication). Packets from those apps are discarded on the device. No traffic is forwarded to any server, decrypted, inspected, logged, or shared, and apps the user did not select are not routed through the VPN. A prominent disclosure is shown in-app before Android's VPN consent dialog.
  Provide a short screen recording: disclosure sheet → Android consent → session → WhatsApp offline / Chrome online → End session.
- ☐ **App content → Foreground service permissions**: type `systemExempted` (used by the VPN service while a session runs). Explain: keeps the user-started focus firewall running and shows the session notification with an End button. Attach the same video.
- ☐ **Exact alarms**: FocusNet declares `SCHEDULE_EXACT_ALARM` (user-grantable, not `USE_EXACT_ALARM`). It works without it. If Play asks, the core function is "end a user-set timer on time and restore connectivity".
- ☐ **Data safety**: "No data collected" and "No data shared". All processing is on device; the app has no INTERNET permission in release builds. Encryption in transit: not applicable.
- ☐ Privacy policy URL: publish `docs/PRIVACY_POLICY.md` (e.g. GitHub Pages or the repo file URL) and paste the link.
- ☐ Content rating questionnaire (utility/productivity, no user content).
- ☐ Target audience: 18+ or 13+ (not designed for children; avoid the Families program because of VPN use).
- ☐ Store listing: short description, full description, 512×512 icon, feature graphic 1024×500, at least 2 phone screenshots (take on a device; the PNGs in `docs/screenshots` are widget-test renders).
- ☐ Ads: No.

✅ Done in the repo: targetSdk 36, minSdk 29, R8 shrinking, release signing config, adaptive + themed icon, no INTERNET permission in release, backup disabled, prominent VPN disclosure, foreground-service type declared, launcher-only package visibility.

## 4. Before inviting testers

Run the device checklist in [TESTING.md](TESTING.md). At minimum: scenarios 1, 5, 11, 12, 13, 15, 21, 22.
