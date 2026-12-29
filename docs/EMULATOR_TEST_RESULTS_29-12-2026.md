# Android emulator test results, 29-12-2026

Run on `main` at `6f6cbaf` (merge of PR #170).

Device: `Medium Phone API 36.1`, emulator-5554, Android 16 (API 36).
Command per file and flavor: `flutter test integration_test/<file>.dart -d emulator-5554 --flavor <customer|staff>`.

| Test file | customer | staff |
|---|---|---|
| `device_roles_test.dart` (every user type) | 16 of 16 pass | 16 of 16 pass |
| `device_smoke_test.dart` | 5 of 5 pass | 5 of 5 pass |
| `production_flow_test.dart` | 2 of 2 pass | 2 of 2 pass |

Not covered: Bluetooth (the emulator has no radio), the live server (`live_app_test.dart`), iOS, and how transitions look and feel.

Screenshots of the demo screens: `integration_test/screenshots_test.dart` (run with `flutter drive`, see the file header).
