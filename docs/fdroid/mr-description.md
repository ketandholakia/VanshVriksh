# fdroiddata merge request — description draft

Copy into the GitLab merge request when submitting the new app to
https://gitlab.com/fdroid/fdroiddata. Commit message convention: `New app: io.github.ketandholakia.vanshvriksh`

---

## New app: io.github.ketandholakia.vanshvriksh (VanshVriksh)

**What it is:** An offline, local-first family tree & genealogy app for Android.
Add people and relationships, record events, attach photos, view an interactive
tree, fan chart and genogram, import GEDCOM, detect duplicates, run integrity
checks, and create encrypted backups — all stored on the device.

- **Source code:** https://github.com/ketandholakia/VanshVriksh
- **License:** GPL-3.0-or-later (LICENSE in repo)
- **Built with:** Flutter 3.44.0 (stable), NDK r28c, OpenJDK 17
- **Tags:** v1.0.0, v1.1.0

### Checklist

- [x] Public source code
- [x] Free license, `LICENSE` committed
- [x] Builds with free software only — no Google Play Services, Firebase, ads, or trackers
- [x] All data stays on device; no accounts, no telemetry
- [x] fastlane metadata committed in-repo (`fastlane/metadata/android/en-US/`)
- [x] CI (format / analyze / tests) green at the tagged commit

### Build recipe notes

- Flutter recipe follows `templates/build-flutter.yml`.
- Flutter SDK pinned via `srclibs: flutter@3.44.0` (matches the project's CI).
- NDK pinned on the build entry (`ndk: r28c`), matching `ndkVersion` in
  `android/app/build.gradle.kts`.
- Location is a small platform channel over the platform `LocationManager`
  (`MainActivity.kt` + `lib/services/current_location_service.dart`) — no
  `geolocator`, no Google Play Services; the release APK's dex greps clean of
  `com.google.android.gms`.
- No foojay toolchain resolver / `gradle-daemon-jvm.properties` pin: that setup
  downloads a JDK at configuration time, which fails in F-Droid's offline build
  step. The build server's OpenJDK 17 satisfies the Java 17 toolchain.
- `PUB_CACHE` kept inside the checkout and listed in `scandelete`.
- Only universal release APK for now; split-per-ABI can be added later.

### Testing

- `flutter build apk --release` verified locally; project CI runs
  `dart format --set-exit-if-changed`, `flutter analyze`, `flutter test`.
- Happy to iterate on the recipe if the build server needs adjustments (Java/NDK).
