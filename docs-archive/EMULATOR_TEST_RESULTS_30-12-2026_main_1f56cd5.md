# Android emulator results, main 1f56cd5, 30-12-2026

Run on `main` at `1f56cd5` (merge of PR #211). Earlier run on `9ff2be1`: `docs/EMULATOR_TEST_RESULTS_30-12-2026.md`.

Device: `Medium Phone API 36.1`, `emulator-5554`, Android 16 (API 36).
Mode: demo (`USE_FAKE_AUTH=true`, `USE_FAKE_DATA=true`). No live server, no Bluetooth hardware.
Command: `flutter test integration_test/<file>.dart -d emulator-5554 --flavor <customer|staff> ...`, run one file at a time.

| Test file                                     | Flavor   | Result                      |
| --------------------------------------------- | -------- | --------------------------- |
| `device_roles_test.dart` (all user types)     | customer | 16 passed                   |
| `device_smoke_test.dart`                      | customer | 5 passed                    |
| `production_flow_test.dart` (production user) | staff    | 2 passed                    |
| `screenshots_test.dart`                       | customer | 6 passed                    |
| `live_app_test.dart`                          | -        | not run (needs live server) |

Each run printed `adb uninstall failed ... DELETE_FAILED_INTERNAL_ERROR` before the tests. Tests still passed. Uninstall the app manually before a clean run.

Not run: live server tests, Bluetooth on bench hardware.
