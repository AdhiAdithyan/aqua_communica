# Role test results, 30-12-2026

Run on `main` at `0a3c381` (merge of PR #209). Demo mode: `USE_FAKE_AUTH=true`, `USE_FAKE_DATA=true`. No live server, no Bluetooth hardware.

Scope: every user type (customer, family child_user, dealer, dealer_executive, executive, production, refused roles superadmin and technician) on the customer and staff apps. Test files: `integration_test/device_roles_test.dart`, `integration_test/production_flow_test.dart`.

## Results

| Check                                    | Device                        | Result                          |
| ---------------------------------------- | ----------------------------- | ------------------------------- |
| `flutter analyze`                        | host                          | no issues                       |
| `flutter test` (unit)                    | host                          | 502 passed, 8 skipped, 0 failed |
| `device_roles_test` (all user types)     | iOS simulator (iPhone 17 Pro) | 16 passed                       |
| `production_flow_test` (production user) | iOS simulator                 | 2 passed                        |
| `device_roles_test` (customer flavor)    | Android emulator (API 36)     | 16 passed                       |
| `production_flow_test` (staff flavor)    | Android emulator              | 2 passed                        |

## Not run

- Live server role login. The test server account used earlier returns "not verified". Needs a verified staff account (server team).
- Bench Bluetooth tests.
- Transfer flow against the live server (routes exist in `Backend.zip`).

## Notes

- Android runs earlier in the day overlapped with an iOS run and failed to start ("did not complete" in 0.1 s). Rerun alone passed. Results above are from sequential runs.
- Each Android run prints `adb uninstall failed ... DELETE_FAILED_INTERNAL_ERROR` before tests. Tests still pass.
