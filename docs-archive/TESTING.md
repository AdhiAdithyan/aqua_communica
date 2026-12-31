# Testing

## Automated tests

Run everything:

```
flutter test        # 269 passed, 8 skipped, about 20 s (run 2026-12-22 on main, after PR #41)
flutter analyze     # must show no errors or warnings
```

| File                                             | Covers                                                                                                                                                                               |
| ------------------------------------------------ | ------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------ |
| `api_client_test.dart`                           | Single-flight token refresh, rotation, sign-out on refusal, session kept on no answer or 5xx, retries (GET, keyed POST, limit)                                                       |
| `api_error_test.dart`                            | Error envelopes (APK, spec, DRF), offline classification                                                                                                                             |
| `http_contract_test.dart`                        | Exact paths, headers and bodies of the APK auth API and the spec data API                                                                                                            |
| `login_flow_test.dart`                           | Sign-in per flavor, OTP, production landing, stored staff session dropped, superadmin                                                                                                |
| `e2e_app_test.dart`                              | Whole-app widget flows: login, OTP timer and resend, 409 session, tanks, history, alerts, pump, staff sign-in, production registration (dealer screens are in `customers_test.dart`) |
| `customer_permissions_test.dart`                 | Role permission table; Home tab for the account holder and the family member; refresh failure keeps the account                                                                      |
| `customers_test.dart`                            | FakeStaffApi rules, Receiver CONFIG 0x03 flow, dealer UI                                                                                                                             |
| `offline_test.dart`                              | Tank keeps its last reading with a note when a poll fails                                                                                                                            |
| `pump_controller_test.dart`                      | Internet pump command: dropped poll, busy gateway, refusal, screen closed mid-poll                                                                                                   |
| `receiver_vectors_test.dart`                     | TX, repeater and Receiver frame checksums, 12- and 11-field (firmware answers, part 4)                                                                                               |
| `rx_profile_pump_test.dart`                      | Run limit write: pump mode and starter pulse set in the profile body                                                                                                                 |
| `wifi_setup_test.dart`                           | Receiver Wi-Fi: round trip, refusal, re-sign on BAD_CHALLENGE, bad frame, blank UID, timeout, input checks |
| `fake_api_pump_test.dart`                        | Demo server pump rules, idempotency, demo scoping                                                                                                                                    |
| `ble_pump_flow_test.dart`                        | Bluetooth START/STOP flow, challenge re-read, re-sign once, stray results, timeout                                                                                                   |
| `ble_messages_test.dart`                         | Bluetooth and scan error texts, ErrorView with Reconnect                                                                                                                             |
| `rx_frames_test.dart`                            | AQRS / AQRA parsing, server frame check, result matching                                                                                                                             |
| `tx_scanner_test.dart`                           | Advert classification (0x2ED0, legacy 0x01D9, SILRX and AQRX- names)                                                                                                                 |
| `a6_error_codes_test.dart`                       | App text for each server error code (production, pump, Bluetooth)                                                                                                                    |
| `ble_name_alias_test.dart`                       | Receiver blank-scan name: SILRX matches; AQRX- (Receiver 1.2.0, refused as old firmware) matches no set-up type                                                                      |
| `level_rules_test.dart`, `level_bands_test.dart` | Spec section 15 screen rules and bands                                                                                                                                               |
| `give_life_test.dart`                            | Give Life To Device: choose, create, failed write, server refusal, a device that already has details; Reset Device; Replace device; label; Completed devices marks                   |
| `device_export_test.dart`                        | Completed devices CSV: columns, Excel-safe cells, no secret code; Export shares the devices shown                                                                                    |
| `device_mapping_test.dart`                       | Assign and Replace device: server check, Bluetooth step (missing command never confirms), saving on the server with retries                                                          |
| `brand_mark_test.dart`                           | Animated loading logo, and standing still when the phone asks for less motion                                                                                                        |
| `license_test.dart`                              | Staff license: last valid day, new day ends it, clock set by hand, refresh rules, customer app has none                                                                              |
| `session_resilience_test.dart`                   | Unreadable secure storage goes to sign-in; screens closed mid-request; unexpected pump replies                                                                                       |
| `tank_gauge_test.dart`                           | Tank gauge: water moves while a level shows, still with no level or less motion                                                                                                      |

Tests use the fakes (`FakeAuthRepository`, `FakeAquaApi`, `FakeStaffApi`) and in-memory token storage. Widget tests set `ProviderScope(retry: noRetry)` where retry behaviour matters, as `main.dart` does.

## Demo builds

```
flutter run --flavor customer --dart-define=USE_FAKE_AUTH=true
flutter run --flavor staff    --dart-define=USE_FAKE_AUTH=true
```

| Email                      | Role                                       | App            | Sign-in                |
| -------------------------- | ------------------------------------------ | -------------- | ---------------------- |
| `customer@demo.in`         | parent_user (Anil Kumar, account C1)       | AQUA COMMUNICA | any password, OTP 1234 |
| `family@demo.in`           | child_user on account C1                   | AQUA COMMUNICA | any password, OTP 1234 |
| `dealer@demo.in`           | dealer                                     | AQUA Staff     | any password           |
| `executive@demo.in`        | executive                                  | AQUA Staff     | any password           |
| `dealer_executive@demo.in` | dealer_executive (same rights as a dealer) | AQUA Staff     | any password           |
| `production@demo.in`       | production                                 | AQUA Staff     | any password           |

Demo rules: a site takes at most one TX, one GW and one RX (repeaters are not limited) and is complete with a TX and an RX; serials starting `USED` are on another site (409), `NONE` are not registered (404). Demo data makes no network calls, so weak-network behaviour is tested only by the automated tests. Demo data also refuses Bluetooth frame signing (501), so Bluetooth pump control and Receiver pump mode need `USE_FAKE_DATA=false` and the real server.

## Live server tests

Run against a real backend (local seeded copy), not the fakes. Test data only.

- `integration_test/live_app_test.dart`: whole app on a device: login with the emailed OTP, tanks and level, pump start completed on the server, alert acknowledge, logout, staff customer list and detail, production device types. Skipped unless `LIVE_HARNESS_URL` is set. Last run (2026-12-22): 23 of 23 on the Android emulator (`emulator-5554`), local backend at `http://10.0.2.2:8000`, harness at `http://10.0.2.2:9000`. An earlier run on a physical phone failed with connection timeouts to the Mac's test-runner port (macOS firewall on), so it did not test the app.
- `test/live_server_test.dart`: the HTTP API classes against a server, with a session token. Pump and signing tests are skipped unless `LIVE_PUMP=true` (test servers only). Last run (2026-12-22): 8 of 8 with `LIVE_PUMP=true` against the local backend.

Setup, seed and run steps: `tool/live/README.md`. The emulator run needs cleartext http in debug builds; this is not yet committed.

Board tests (a real Gateway over Bluetooth) are a separate checklist: [BOARD_TEST_CHECKLIST.md](BOARD_TEST_CHECKLIST.md).

## Manual test checklist

Run on a phone or emulator for each flavor before a release.

### Both apps
- [ ] Each app's own roles sign in; the other app's roles get the "use the other app" message.
- [ ] Session survives closing and reopening the app.
- [ ] Log out asks first and returns to sign-in.
- [ ] Nearby: deny the Bluetooth permission → plain message; allow → scan runs 20 s.

### Customer app
- [ ] Account holder: Tanks, Home, Alerts, Nearby, Account tabs.
- [ ] Home: add a site, assign TX, GW, RX, settings save, the site appears under Tanks.
- [ ] Live tank: level band, data age, Start / Stop shows the result.
- [ ] History: 24 h and 7 days.
- [ ] Alerts: only own tanks; Ack with note.
- [ ] Add and remove a family member; the holder has no remove button.
- [ ] Transfer ownership: own email refused; after the transfer Home has no sites, and the new owner signs in and sees them all.
- [ ] Family member: Home read-only (note, greyed controls, no Add buttons); Start / Stop works.

### Staff app
- [ ] Dealer / executive: customer list and search, customer page, site set-up, alerts with customer names.
- [ ] Production: Completed devices, Export with and without a filter; the file opens in Excel.
- [ ] Production: Give Life To Device, also with a device that does not confirm, and again with a device that already has details (prints both).
- [ ] Production: Reset Device and Replace device with the serial number of a device given life since the app was opened. After Replace, Reset clears the old device only.

### Real server and devices (not possible with demo data)
- [ ] Weak network: turn on airplane mode while a tank is open → last reading stays with "No connection"; turn it off → it updates.
- [ ] Pump command on a weak network reaches a result or the 70 s message, never a false failure.
- [ ] Token expiry while offline does not sign the user out.
- [ ] Bluetooth START / STOP next to a real Receiver; walk out of range → link lost + Reconnect.
- [ ] Receiver pump mode: send and read-back.
