# Build and release

## Prerequisites
- Flutter (Dart SDK ^3.14), Android SDK, Xcode for iOS.
- `../aqua_kit` cloned next to this folder (`aqua_codec` path dependency).

## Flavors

| Flavor     | App name       | Android application id               | iOS bundle id                        | Roles                                           |
| ---------- | -------------- | ------------------------------------ | ------------------------------------ | ----------------------------------------------- |
| `customer` | AQUA COMMUNICA | `in.co.softland.aquacommunica`       | `in.co.softland.aquacommunica`       | parent_user, child_user                         |
| `staff`    | AQUA Staff     | `in.co.softland.aquacommunica.staff` | `in.co.softland.aquacommunica.staff` | executive, dealer, dealer_executive, production |

- Android: `--flavor customer|staff` is required.
- iOS: schemes `customer` and `staff`, build configurations `Debug-`, `Release-`, `Profile-customer|staff`. Every configuration sets `FLAVOR`; the plain `Runner` scheme builds the customer app. On iOS the flavor always comes from the build, so `--dart-define=APP_FLAVOR` has no effect there.
- Both apps install side by side.

## Build settings (`--dart-define`)

| Name              | Default                                 | Meaning                                                                                                                                                                                                                                                                                                                |
| ----------------- | --------------------------------------- | ---------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| `API_ORIGIN`      | `https://aqua.example.in` (placeholder) | Server origin, `http://` or `https://`, with the port if it is not 80 or 443. The app uses exactly this one and never falls back from https to http. `https` needs a certificate from a public authority for that host name; a self-signed one is refused. `http` sends passwords and tokens unencrypted: testing only |
| `DATA_API_PATH`   | `/api/v1`                               | Base path of the spec v1.1 data API and customers API                                                                                                                                                                                                                                                                  |
| `USE_FAKE_DATA`   | `true`                                  | Tanks, alerts, internet pump commands and customers from the built-in demo. Bluetooth frame signing is refused (501), so Bluetooth control needs `false`                                                                                                                                                               |
| `USE_FAKE_AUTH`   | `false`                                 | Demo sign-in (any password, OTP 1234), kept in secure storage. Also a demo license: any Customer ID, except 404 (not found) and 999 (expired)                                                                                                                                                                          |
| `LICENSE_LIVE`    | `false`                                 | Staff app: `true` uses the LIVE Softland license server, `false` the QA one                                                                                                                                                                                                                                            |
| `LICENSE_PROJECT` | `Aqua_communica`                        | Staff app: product name at the license server                                                                                                                                                                                                                                                                          |

When the version in `pubspec.yaml` changes, change `AppConfig.appVersion` too (a test checks it).

## Run

```
flutter run --flavor customer --dart-define=API_ORIGIN=https://<server>     # real login, demo tank data, no Bluetooth control
flutter run --flavor customer --dart-define=USE_FAKE_AUTH=true                # offline demo
flutter run --flavor staff    --dart-define=USE_FAKE_AUTH=true                # staff demo
flutter run --flavor customer --dart-define=API_ORIGIN=https://<server> --dart-define=USE_FAKE_DATA=false   # all real
```

## Release builds

### Android
1. Create `android/key.properties` (not in git):
   ```
   storeFile=/path/to/upload-keystore.jks
   storePassword=…
   keyAlias=upload
   keyPassword=…
   ```
   Without it, release builds fall back to the debug key: never ship such a build.
2. Build each flavor:
   ```
   flutter build appbundle --release --flavor customer --dart-define=API_ORIGIN=https://<server> --dart-define=USE_FAKE_DATA=false
   flutter build appbundle --release --flavor staff    --dart-define=API_ORIGIN=https://<server> --dart-define=USE_FAKE_DATA=false
   ```
   Output: `build/app/outputs/bundle/<flavor>Release/app-<flavor>-release.aab`.

### iOS
```
flutter build ipa --release --flavor customer --dart-define=API_ORIGIN=https://<server> --dart-define=USE_FAKE_DATA=false
flutter build ipa --release --flavor staff    --dart-define=API_ORIGIN=https://<server> --dart-define=USE_FAKE_DATA=false
```
Or archive the `customer` / `staff` scheme in Xcode. Each app needs its own App Store Connect record (two bundle ids).

`build/ios/iphonesimulator/Runner.app` is shared by both flavors: install each right after building it.

### Version
`version: 1.0.0+1` in `pubspec.yaml` (name + build number), used by both flavors. Raise the build number for every store upload.

## Before a release
1. `flutter analyze` and `flutter test` pass.
2. Run the manual checklist in [TESTING.md](TESTING.md) on both flavors.
3. Set `USE_FAKE_DATA=false` only when the server has the data and customers APIs; otherwise customers see demo tanks (the Account tab says so).
4. Release signing key present (Android); distribution certificates and profiles for both bundle ids (iOS).
