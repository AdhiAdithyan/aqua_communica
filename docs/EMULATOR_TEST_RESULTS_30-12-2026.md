# Emulator and simulator test results, 30-12-2026

Run on `main` at `9ff2be1` (merge of PR #206).

Devices:
- Android: `Medium Phone API 36.1`, `emulator-5554`, Android 16 (API 36).
- iOS: `iPhone 17 Pro` simulator, iOS 26.3.

Mode: demo (`USE_FAKE_AUTH=true`, `USE_FAKE_DATA=true`). No live server, no Bluetooth hardware.

Command per file and flavor: `flutter test integration_test/<file>.dart -d <device> --flavor <customer|staff>` (Android); iOS runs without `--flavor` (flavor from the build).

## Results

| Test file                   | Android customer | Android staff | iOS simulator               |
| --------------------------- | ---------------- | ------------- | --------------------------- |
| `device_roles_test.dart`    | 16 of 16 pass    | not run       | 16 of 16 pass               |
| `device_smoke_test.dart`    | 5 of 5 pass      | not run       | 5 of 5 pass                 |
| `production_flow_test.dart` | not run          | 2 of 2 pass   | 2 of 2 pass                 |
| `screenshots_test.dart`     | not run          | not run       | 6 of 6 pass                 |
| `live_app_test.dart`        | not run          | not run       | skipped (needs live server) |

Unit suite on `main` `9ff2be1`: `flutter analyze` no issues; `flutter test` 501 passed, 8 skipped.

## Known issue in the run

Each Android run printed `adb uninstall failed ... Failure [DELETE_FAILED_INTERNAL_ERROR]` before the tests. Flutter's pre-run uninstall of the old app failed. Tests still passed. Likely a leftover install on the emulator. Uninstall the app manually before a clean run. Not an app failure.

## Not run

- `live_app_test.dart` and `live_server_test.dart` against a live server.
- Any Bluetooth test (no Receiver, TX, FR2, Gateway on the bench).
- Staff flavor for `device_roles_test` and `device_smoke_test` on Android.
