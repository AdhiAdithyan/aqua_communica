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

## Run 2: current main, after a clean start

Run on `main` at `bd475d2` (merge of PR #174), after `flutter clean` and `flutter pub get`.

Checks:

- `flutter analyze`: no issues.
- `flutter test` (unit): 492 pass.
- `flutter build apk --debug` for `customer` and `staff`: both built.

Device: `Medium Phone API 36.1`, emulator-5554, Android 16 (API 36).

| Test file | customer | staff |
|---|---|---|
| `device_roles_test.dart` | 16 of 16 pass | 16 of 16 pass |
| `device_smoke_test.dart` | 5 of 5 pass | 5 of 5 pass |
| `production_flow_test.dart` | 2 of 2 pass | 2 of 2 pass |

No `lib/`, `test/` or `integration_test/` code changed between run 1 and run 2 (last code change: PR #170, docs-only since).

Not covered: Bluetooth, the live server, iOS, release builds, and transition look and feel.

## Run 3: current main, same day

Run on `main` at `01b9f0a` (merge of PR #175). No `lib/`, `test/`, `integration_test/` or `test_driver/` code changed since run 2.

- `flutter analyze`: no issues.
- `flutter test` (unit): 492 pass.
- Android emulator (emulator-5554, Android 16), both flavors:
  - `device_roles_test.dart`: 16 of 16 pass on customer and staff.
  - `device_smoke_test.dart`: 5 of 5 pass on customer and staff.
  - `production_flow_test.dart`: 2 of 2 pass on customer and staff.

Not covered: Bluetooth, the live server, iOS, release builds, and transition look and feel.

## Run 4: current main, same day

Run on `main` at `b4207ae` (merge of PR #176). No `lib/`, `test/`, `integration_test/` or `test_driver/` code changed since run 3.

- `flutter analyze`: no issues.
- `flutter test` (unit): 492 pass.
- Android emulator (emulator-5554, Android 16), both flavors:
  - `device_roles_test.dart`: 16 of 16 pass on customer and staff.
  - `device_smoke_test.dart`: 5 of 5 pass on customer and staff.
  - `production_flow_test.dart`: 2 of 2 pass on customer and staff.

Not covered: Bluetooth, the live server, iOS, release builds, and transition look and feel.

## Run 5: current main, same day

Run on `main` at `ece13cd` (merge of PR #178, AQUA-RX receiver name). Code changed since run 4: `lib/ble/tx_scanner.dart`, `lib/features/ble/nearby_screen.dart` (comment), `test/tx_scanner_test.dart`.

- `flutter analyze`: no issues.
- `flutter test` (unit): 493 pass (includes the new AQUA-RX test).
- Android emulator (emulator-5554, Android 16), both flavors:
  - `device_roles_test.dart`: 16 of 16 pass on customer and staff.
  - `device_smoke_test.dart`: 5 of 5 pass on customer and staff.
  - `production_flow_test.dart`: 2 of 2 pass on customer and staff.

Not covered: Bluetooth on hardware, the live server, iOS, release builds, and transition look and feel.

## Run 6: current main, same day

Run on `main` at `57cb235` (merge of PR #184, app configuration items A1–A5 and A11). Code changed since run 5: `lib/ble/config_link.dart`, `lib/ble/device_mapping.dart`, `lib/ble/rx_config.dart`, `lib/ble/rx_frames.dart`, `lib/ble/rx_link.dart`, `lib/ble/rx_profile.dart`, `lib/features/devices/give_life_screen.dart`, and tests.

- `flutter analyze`: no issues.
- `flutter test` (unit): 498 pass.
- Android emulator (emulator-5554, Android 16), both flavors:
  - `device_roles_test.dart`: 16 of 16 pass on customer and staff.
  - `device_smoke_test.dart`: 5 of 5 pass on customer and staff.
  - `production_flow_test.dart`: 2 of 2 pass on customer and staff.

Known: `integration_test/screenshots_test.dart` does not build (`BackButton` undefined, line 62). Not part of this run.

Not covered: Bluetooth on hardware, the live server, iOS, release builds, and transition look and feel.
