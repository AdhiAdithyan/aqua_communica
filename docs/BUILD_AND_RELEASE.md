# Build and release

This document describes how the AQUA COMMUNICA Flutter app is built, configured and signed. It is written from the code. Where something is not in the code, the text says "not in code".

## 1. Layout and dependencies

- Flutter app, Android and iOS only.
- `pubspec.yaml`: `version: 1.0.0+1` (version name `1.0.0`, build number `1`).
- Local path dependencies:
  - `aqua_codec` points to `../aqua_kit/dart`. The sibling folder `aqua_kit` must be cloned next to this repository.
  - `sil_license` points to `packages/sil_license`. It is a copy of the Softland license client from the `sil_whatsapp` project.
- Run `flutter pub get` after cloning. Run `flutter test` before a build.

## 2. Flavors

The app is built in two flavors. The Dart enum is `AppFlavor` in `lib/core/config.dart`.

| Flavor | Android application id | Android app label | iOS bundle id | iOS display name | Who signs in |
|---|---|---|---|---|---|
| `customer` | `in.co.softland.aquacommunica` | AQUA COMMUNICA | `in.co.softland.aquacommunica` | AQUA COMMUNICA | parent_user, child_user (email plus emailed code) |
| `staff` | `in.co.softland.aquacommunica.staff` | AQUA Staff | `in.co.softland.aquacommunica.staff` | AQUA Staff | executive, dealer, dealer_executive, production (email and password, no code) |

Source of each value:

- Android: `android/app/build.gradle.kts`.
  - `flavorDimensions += "audience"`.
  - `productFlavors` `customer` and `staff`, both in dimension `audience`.
  - `staff` sets `applicationIdSuffix = ".staff"`.
  - Each flavor sets the manifest placeholder `appName`, which the manifest uses as the label (`android/app/src/main/AndroidManifest.xml`).
  - The Kotlin `namespace` is `in.co.softland.aqua_communica`. This is the code namespace, not the install id.
- iOS: `ios/Runner.xcodeproj/project.pbxproj`.
  - Build settings `FLAVOR` (`customer` or `staff`), `APP_DISPLAY_NAME` (`AQUA COMMUNICA` or `AQUA Staff`) and `PRODUCT_BUNDLE_IDENTIFIER`.
  - `ios/Runner/Info.plist` reads `CFBundleDisplayName` from `$(APP_DISPLAY_NAME)` and `CFBundleIdentifier` from `$(PRODUCT_BUNDLE_IDENTIFIER)`.

### 2.1 Android flavor rule

Android builds need `--flavor customer` or `--flavor staff`. Without it, Gradle does not know which application id to use.

### 2.2 iOS schemes and build configurations

Shared schemes are in `ios/Runner.xcodeproj/xcshareddata/xcschemes/`:

- `Runner` (plain scheme). It builds the customer app. Its Debug, Release and Profile configurations are the plain `Debug`, `Release` and `Profile`.
- `customer`. Uses `Debug-customer`, `Release-customer` and `Profile-customer`.
- `staff`. Uses `Debug-staff`, `Release-staff` and `Profile-staff`. The `staff` configurations set the bundle id `in.co.softland.aquacommunica.staff` and the display name `AQUA Staff`.

Every Runner configuration sets `FLAVOR`. The plain `Debug`, `Release` and `Profile` set `FLAVOR = customer`. So an Xcode build or archive runs as the flavor of its own configuration, even when `ios/Flutter/Generated.xcconfig` was last written for the other flavor.

On iOS the flavor always comes from the build. `--dart-define=APP_FLAVOR=...` has no effect on iOS.

Rule for new build settings: add a new build setting to the flavor configurations too, or `--flavor` builds will miss it.

`ios/Flutter/Debug.xcconfig` and `ios/Flutter/Release.xcconfig` include `Generated.xcconfig`. That file is written by Flutter and is not to be edited or committed by hand.

## 3. Compile-time settings (dart-define)

All settings are read in `lib/core/config.dart` through `String.fromEnvironment` or `bool.fromEnvironment`. Nothing secret is stored there.

| Define | Default in code | Meaning |
|---|---|---|
| `API_ORIGIN` | a placeholder origin | Server origin, without a path. Auth lives under `/AQUACOMMUNICA/apk/`, token refresh under `/AQUACOMMUNICA/web/core/`. |
| `DATA_API_PATH` | `/api/v1` | Base path of the data API (sites, levels, alerts, commands, customers). |
| `USE_FAKE_AUTH` | `false` | Demo login with no server. The demo session is kept in secure storage. |
| `USE_FAKE_DATA` | same as `USE_FAKE_AUTH` | Tanks, alerts, history, customers and pump commands come from the fake APIs. Set it only to override the auth choice. |
| `APP_FLAVOR` | empty | Flavor for tests and platforms other than Android and iOS. Ignored on iOS. Falls back to `customer`. |
| `LICENSE_PROJECT` | `Aqua_communica` | Product name sent to the Softland license server (staff app). |
| `LICENSE_LIVE` | `false` | `true` uses the live license server. Otherwise the QA server is used. |
| `BLE_CONFIG` | `true` | Bluetooth identity steps (Give Life, Reset, Replace). `false` stops the Give Life screen at the scan. |

Other constants in the same file (not defines): poll interval 30 seconds, refresh path, `bleLicense = License.commercial` (the flutter_blue_plus licence choice on connect).

Release builds: `AppConfig.originMissingInRelease` is true when a release build does not set `API_ORIGIN`. The file comment says `buildDio` checks it, so the placeholder origin does not ship. Always pass `API_ORIGIN` for release builds. The exact runtime behaviour of `buildDio` is not verified in this document.

Keep `AppConfig.appVersion` (currently `'1.0.0'`, sent to the license server) in step with `pubspec.yaml` by hand. Not in code: an automatic link between the two.

## 4. Build commands

Replace `<origin>` with the server origin for the environment. Do not commit real origins into docs.

Android, debug run:

```
flutter run --flavor customer --dart-define=API_ORIGIN=<origin>
flutter run --flavor staff --dart-define=API_ORIGIN=<origin>
```

Offline demo (no server):

```
flutter run --flavor customer --dart-define=USE_FAKE_AUTH=true
flutter run --flavor staff --dart-define=USE_FAKE_AUTH=true
```

Android release packages:

```
flutter build apk --flavor customer --dart-define=API_ORIGIN=<origin>
flutter build apk --flavor staff --dart-define=API_ORIGIN=<origin>
flutter build appbundle --flavor customer --dart-define=API_ORIGIN=<origin>
flutter build appbundle --flavor staff --dart-define=API_ORIGIN=<origin>
```

iOS release archive (macOS, Xcode, signing set up in Xcode):

```
flutter build ipa --flavor customer --dart-define=API_ORIGIN=<origin>
flutter build ipa --flavor staff --dart-define=API_ORIGIN=<origin>
```

The `--flavor` value selects the Xcode scheme of the same name. The `--dart-define` values are passed to the Dart build on both platforms.

Tests:

```
flutter test
flutter test test/live_server_test.dart --dart-define=LIVE_ORIGIN=<origin> --dart-define=LIVE_TOKEN=<access token>
```

The live test needs a running server and a valid access token. Do not store the token in the repository.

## 5. Android signing

Source: `android/app/build.gradle.kts`.

- The file `android/key.properties` is read when it exists. It is not committed. `android/key.properties.example` lists the keys to fill in.
- The four keys read by name are: `storeFile`, `storePassword`, `keyAlias`, `keyPassword`.
- The `release` signing config uses those keys when the file exists.
- The `release` build type uses the `release` signing config when `key.properties` exists. If the file is missing, it falls back to the debug key so that a local `flutter run --release` still works. A build signed with the debug key must not be shipped.

Steps to sign a release build:

1. Copy `android/key.properties.example` to `android/key.properties`.
2. Fill in the four keys. The store file path is resolved relative to the `android/app` folder (`file(...)` in the Gradle script).
3. Run one of the release build commands above.

Do not print, paste or commit the values of these keys.

## 6. Version

- Source of truth for the release version: `version:` in `pubspec.yaml` (`1.0.0+1`).
- Android: `versionName = flutter.versionName` and `versionCode = flutter.versionCode`. Both come from the pubspec through the Flutter Gradle plugin.
- iOS: `CFBundleShortVersionString` is `$(FLUTTER_BUILD_NAME)` and `CFBundleVersion` is `$(FLUTTER_BUILD_NUMBER)`. Both come from the pubspec through Flutter.
- To bump the version, change `pubspec.yaml`, and update `AppConfig.appVersion` in `lib/core/config.dart`.

## 7. Android permissions

Source: `android/app/src/main/AndroidManifest.xml`.

| Permission | Note |
|---|---|
| `INTERNET` | Server calls. |
| `BLUETOOTH_SCAN` | Android 12 and newer. Flagged `neverForLocation`. |
| `BLUETOOTH_CONNECT` | Android 12 and newer. |
| `BLUETOOTH` | Android 11 and older only (`maxSdkVersion` 30). |
| `BLUETOOTH_ADMIN` | Android 11 and older only (`maxSdkVersion` 30). |
| `ACCESS_FINE_LOCATION` | Android 11 and older only (`maxSdkVersion` 30). Needed for Bluetooth scans on those versions. |

Other manifest settings:

- `android.hardware.bluetooth_le` is declared with `required="false"`. The app still installs on phones without BLE.
- `android:usesCleartextTraffic="true"` is set on the application element. Not in code: the reason for it. Review it before a release.

## 8. iOS usage descriptions

Source: `ios/Runner/Info.plist`.

- `NSBluetoothAlwaysUsageDescription`: "Used to read nearby water-level sensors and control your pump receiver".
- No location usage key is set in `Info.plist`.
- `ITSAppUsesNonExemptEncryption` is `false`, so no export-compliance answer is needed for the standard HTTPS use.

## 9. Local packages and external licences

- `aqua_codec`: path dependency `../aqua_kit/dart`. Clone `aqua_kit` next to this folder. Without it, `flutter pub get` fails.
- `sil_license`: a copy in `packages/sil_license`, taken from the `sil_whatsapp` project. Used by the staff app license check (`lib/data/license.dart`, `lib/features/license/`).
- `flutter_blue_plus` 2.x requires a licence choice on connect. The app passes `License.commercial` (`lib/core/config.dart`). The company must hold a commercial FlutterBluePlus licence for release. Not in code: where that licence is recorded.

## 10. Checklist before a release

1. `flutter test` passes.
2. `pubspec.yaml` version and `AppConfig.appVersion` agree.
3. `API_ORIGIN` is passed for the release build.
4. `android/key.properties` exists and points to the release keystore. The release is not signed with the debug key.
5. The flavor is correct: `customer` for AQUA COMMUNICA, `staff` for AQUA Staff.
6. iOS: the flavor's scheme and its configurations (`Release-customer` or `Release-staff`) are used for the archive.
