# Testing

This document lists the automated tests in the AQUA COMMUNICA repository and how to run them. It describes the files as they are in the code. Test names are quoted from the files; no counts are given here except the one run recorded in section 4.

Test folders:

- `test/`: unit, widget and contract tests, run by `flutter test` on the host. No device needed.
- `integration_test/`: on-device tests, run with `flutter drive` on an Android or iOS device or emulator.
- `test_driver/`: the host side of `flutter drive`. It saves screenshots.

`test/licensed.dart` is a helper, not a test. It provides a staff phone whose licence is already validated, for widget tests.

## 1. Unit and widget tests (`test/`)

### 1.1 Sign-in, sessions, licence

- `login_flow_test.dart`: widget flow for a new customer registering and then signing in; the staff app has no registration; the customer app drops a stored staff session; a customer signs in with OTP and sees tanks.
- `e2e_app_test.dart`: walks the screens against the dummy APIs (fake auth and fake data). Time is faked. Covers the customer email then OTP flow, the customer app turning away staff accounts, the staff app turning away customer accounts, and staff form validation.
- `license_test.dart`: staff licence. Last valid day, a new day ends the licence, a renewal reopens the app, a clock set by hand blocks until it is automatic again, and a valid answer without an expiry date does not unlock.
- `low2_a_test.dart`: date reading as written, unreadable or impossible dates, a time ahead of the phone clock, and a licence that cannot be saved.
- `session_resilience_test.dart`: unreadable secure storage goes to sign-in, closing a screen during a level fetch raises no error, and an unexpected reply to a pump command ends the busy state.
- `fix_auth_review_test.dart`, `low_a1_test.dart`: refresh-token edge cases (unreadable token keeps the session; a server error on refresh; replies without a refresh token or user; a failed user write leaves no new tokens).
- `low_e_test.dart`: an OTP past its 5-minute window is not submitted.
- `api_client_test.dart`: 401 triggers one refresh for parallel calls and stores the rotated refresh token; retries keep the same Idempotency-Key; a failed refresh clears tokens and signals session end; a GET with no answer is sent again.
- `api_error_test.dart`: error messages from Django REST field errors, detail fields, the APK envelope and bodies without errors.
- `device_info_test.dart`: reporting defaults to true, and a false value is read from the server.

### 1.2 HTTP contract and server reply shapes

- `http_contract_test.dart`: a dummy HTTP server checks what the HTTP auth and data APIs send (registration body, login fields, no token where none is sent) and reads the documented replies.
- `medium_aqua_test.dart`: a wrong-shape 2xx reply on the data API is an ApiError, not a TypeError (for example, a captive portal HTML page).
- `medium_a_test.dart`: empty 204 and 200 bodies for reset and replace are success; an empty 2xx login body is an ApiError; a good point parses as before.
- `medium_b_test.dart`: a 500 on a status poll does not fail an accepted pump command; a 401 on a status poll ends the command; a malformed 2xx reply becomes an ApiError.
- `low_a2_test.dart`: `Site.fromJson` rejects a missing siteId, keeps valid data, rejects a non-object device entry, and reads numeric strings.
- `low_b_test.dart`: reading of all three fields, missing field is an error, acknowledging an unknown alert id is a 404 ApiError, and the level history count is bounded.
- `low2_c_test.dart`: fractional values are refused, whole numbers as doubles are accepted, values outside the contract range are refused, and a missing or empty siteId is an error.
- `fix_data_review_test.dart`: even-length hex parsing; a customer list keeps good sites when one site is bad; a device without a uid is a bad reply; a pump command for another customer's Receiver is not found.
- `mobile_mismatches_test.dart`: the proof and licence start and end are read from server answers; a replace answer without a proof still parses; a non-configurable device stops with the re-issue message.
- `open_points_31_12_test.dart`: items A-4 (a slow phone clock allows START), A-5 and A-6 (active and full-flow fields are read), A-7 (503 handling), A-9 (a running pump is shown with COMM_LOSS).
- `a4_a5_test.dart`: whether a device may get a new number (`can_recreate`, `recreate_problem`), the tank refusal, and the warning text.
- `a6_error_codes_test.dart`: texts for the server's pump and Bluetooth error codes; an unknown code keeps the server message; a 409 conflict without a code keeps its message.
- `fake_api_pump_test.dart`: the demo API's START and STOP answers, FULL and NO_FRESH_DATA, the same Idempotency-Key returning the same command, and a demo site with a tank and pump.
- `medium_fake_test.dart`: a demo customer cannot read, acknowledge or command another customer's site.
- `pump_controller_test.dart`: a dropped or busy status poll does not fail an accepted command; a refusal fails it at once; leaving the screen during a status poll is not an error.

### 1.3 Pump command rules and roles

- `customer_permissions_test.dart`: the role permission matrix (`UserRole`), server role names, the saved session and which app it belongs to, and the account-holder screens for sites, devices and family.
- `low2_b_test.dart`: a pump command without a signed-in user is refused; production cannot start a pump; a Transmitter or Gateway UID cannot take pump commands; a Receiver UID still takes them with staff data. The file counts the commands that reach the server.
- `receiver_site_match_test.dart`: only the Receiver registered at the site is accepted; a site with no Receiver accepts none.
- `low2_d_test.dart`: a pump command whose answer never comes reads the pump state and reports it.
- `alerts_ack_role_test.dart`: a child_user sees alerts but has no Ack button; a parent_user keeps it.
- `fix_customers_review_test.dart`: Ack is disabled while an acknowledgement is in flight.
- `low_c_test.dart`: edited site and family names are sent trimmed; pump and alarm controls are locked while a save runs.
- `customers_test.dart`: staff "My customers": sites grouped by place, a transfer sends the new owner without a password and moves all sites once, tank material, shape and width are read, sent and validated. It also covers Receiver CONFIG over Bluetooth through the fake link.
- `low2_e_test.dart`, `medium_c_test.dart`: staff site set-up and family changes close or show messages correctly when a request is unconfirmed or fails.

### 1.4 Levels, tanks and screens

- `level_rules_test.dart`: the screen rules for level freshness (server decides), a running pump shown with old tank data (A-9), a long age alone does not mean no data.
- `level_bands_test.dart`: band labels for the five reported levels.
- `tank_gauge_test.dart`: the water animation moves while a level is shown, stands still when there is no level, and respects reduced motion.
- `brand_mark_test.dart`: the loading logo moves, stands still when the phone asks for less motion, and stops when less motion is turned on.
- `offline_test.dart`: the tank keeps its last reading when a refresh fails.
- `device_export_test.dart`: CSV export has one row per device, is safe to open in Excel, and has no secret code; the export shares the devices shown and a failure is reported.

### 1.5 Bluetooth: Receiver (pump, run limit, pump mode, Wi-Fi, restart)

- `rx_frames_test.dart`: AQRS version 1 parses; other versions and sizes are refused; a bad status notify is skipped and the stream goes on; no fresh data gives a null level and age.
- `ble_pump_flow_test.dart`: START then STOP with the challenge read again each time; result texts from the Receiver rules; a stale challenge is rejected; a result for another command is not taken as the answer. Uses a fake Receiver and a fake signing server.
- `ble_profile_test.dart`: run-limit write (AQRP) and restart (AQRC 0x30) against fake Receivers and a fake signing server. Covers reading the limit of a version 1 profile, rejecting values outside 1 to 60, the stored limit becoming active after a restart, and a refused write storing nothing.
- `rx_profile_pump_test.dart`: the CRC-32 (IEEE) check value, the profile body checksum, and refusal of a pulse outside 1 to 10 s.
- `rx_uid_zero_test.dart`: a blank Receiver (UID 0) is refused for signed commands; a configured UID passes unchanged.
- `wifi_setup_test.dart`: Receiver Wi-Fi (AQRW, command 0x11) against a fake Receiver and signing server. A refusal (11) is returned as the answer; BAD_CHALLENGE (5) is signed once more as a new request; a frame with the wrong magic or length is refused; a blank Receiver is not signed.
- `result_texts_test.dart`: BUSY means a stop hold for a pump command, the pump running or in stop hold for a restart, and the pump running for a settings write; the new codes 12 and 13 have their own text.
- `gateway_result_text_test.dart`: Gateway code 2 is a full sender list; the server text is shown when present; an empty server text falls back to the table; unknown codes. The function it tests (`gatewayResultText`) has no caller in the app.
- `fix_ble_review_test.dart`: a RESULT is kept when the status read after it fails; a CONFIG timeout says the settings may have been saved; a saved identity keeps its licence window and replaced serial.
- `ble_messages_test.dart`: a denied Bluetooth permission is explained; Bluetooth control without internet says why; a written message is shown with Reconnect.
- `medium_ble_test.dart`: a failed connect is dropped before the retry.
- `ble_name_alias_test.dart`: `SILRX` matches `SILRX` names only; `AQRX-` names match no set-up type (A-14).
- `tx_scanner_test.dart`: nearby classification with real Origin24 test vectors: a `0x2ED0` advert decodes, a corrupt one is flagged, a legacy `0x01D9` transmitter is recognised, and a `SILRX` Receiver is recognised by name.
- `a15_scan_test.dart`: when only an old Receiver is nearby, the user is told to update it.

### 1.6 Bluetooth: production identity (Give Life, Reset, Replace, mapping)

- `ble_config_test.dart`: worked examples of the production configuration document (17-12-2026). Covers reply timeouts (TX and Receiver 3 s, repeater and Gateway 6 s), the CRC32C check value, the checksum of the clear frame, and `enc_uid` of the TX, repeater and Gateway examples. The secret in the examples is a made-up test value (01 to 20).
- `receiver_vectors_test.dart`: TX and repeater frame checksum vectors (12-field and 11-field frames), from the firmware answers.
- `give_life_test.dart`: Give Life widget flows: a reset forgets an unfinished number kept on the phone (A-16); a dead or lost unit is ended without Bluetooth (A-2); type, device, create gives the device the new serial; a report for a reset number is dropped, not kept (A-10). It also decodes the label bytes (`labelBytes`) with a fake printer.
- `a1_site_link_test.dart`: device mapping over the site link: the right unit confirms after one that cannot be reached (A-1); another serial is refused; nothing nearby is refused; no name from the server is refused.
- `device_mapping_test.dart`: the mapping checks the serial, sends the details, then tells the server; FR#1 and FR#2 match the server's type "repeater"; a mapped or unknown device is not contacted.
- `a5_replace_confirm_test.dart`: the confirmed result keeps the server id, uuid and enc_uid (A-18); a written unit that moved is not confused with the old one (A-5); the unit at the written address is taken when it stays; after a move, a single unit with the name is the written one.
- `a25_ios_replaced_test.dart`: whether a device counts as replaced follows the server address, and on iPhone the address this phone recorded decides (A-25).

### 1.7 Test-only helpers and fakes

- `licensed.dart`: staff licence already validated (helper).
- Fake Receivers, signing servers and link fakes are declared inside the Bluetooth test files listed above (for example `ble_pump_flow_test.dart`, `ble_profile_test.dart`, `wifi_setup_test.dart`, `medium_ble_test.dart`, `low_d2_test.dart`). Their behaviour is described in those files.

### 1.8 Remaining small tests

- `low_d1_test.dart`: the first event of a stream is returned and the listener cancelled; a stream that ends first gives a StateError; only the first matching event counts.
- `low_d2_test.dart`: a write that failed is sent again on the next try; a missing serial number is an error, not "null"; a complete answer is read as before.
- `mobile_mismatches_test.dart`, listed above, also covers the server reply fields used by replace.

## 2. On-device tests (`integration_test/`)

These need a device or emulator (`flutter drive`, section 3.4). They use the demo APIs unless noted.

- `device_roles_test.dart`: on-device role matrix with demo data, for every user type in both apps: customer OTP and tabs, customer turned away from the staff app, superadmin with no access and no OTP step, technician with no access and no customer data. Bluetooth is not exercised.
- `device_smoke_test.dart`: smoke test on a real device: customer sign-in with OTP and every tab opens; a wrong email format is refused; production sees the Register tab and Give Life screen; a dealer sees the Customers tab.
- `production_flow_test.dart`: production user in the staff app: sign-in, the Register tab has no manual entry, Give Life to a device and see it completed, reset it, then log out. Bluetooth is replaced by a fake.
- `live_app_test.dart`: whole-app test against a real AQUA server (real providers, HTTP client, OTP mailed by the server and read through a test harness). Covers a wrong password showing the server message, a wrong code then the mailed code, and the customer and staff apps turning away the other role's account. Skipped unless `LIVE_HARNESS_URL` is set. Only the staff licence is pre-validated (`test/licensed.dart`).
- `screenshots_test.dart`: takes a screenshot of each screen, with demo data, for the customer, production and dealer roles. It is a capture run, not an assertion run.

## 3. Host driver (`test_driver/`)

- `test_driver/integration_test.dart`: host side of `flutter drive`. It saves each `binding.takeScreenshot(name)` as a PNG in `$SCREENSHOT_DIR` (default `build/screenshots`).

## 4. Running the tests

### 4.1 Unit and widget tests

```
flutter test
```

Runs everything in `test/`. Tests that need the live server are skipped without the live defines (section 4.2). `flutter test --reporter compact` gives a one-line summary.

Result recorded on 2026-12-31 with `flutter test --reporter compact` on the code in the working copy: 543 tests passed, 8 skipped, 0 failed. The 8 skipped tests are the live server tests in `test/live_server_test.dart`, which skip without `LIVE_ORIGIN` and `LIVE_TOKEN`. The run took under one minute. Counts change as tests are added; rerun to update.

### 4.2 Live server test

`test/live_server_test.dart` runs the app's HTTP API classes (`HttpAquaApi` and `HttpStaffApi`) against a real AQUA server. It is skipped unless both defines are given.

```
flutter test test/live_server_test.dart \
  --dart-define=LIVE_ORIGIN=http://127.0.0.1:8000 \
  --dart-define=LIVE_TOKEN=<access token of a parent_user with one site>
```

Defines:

- `LIVE_ORIGIN`: the server origin, for example a local test server. Use a placeholder in shared notes.
- `LIVE_TOKEN`: an access token of a parent_user who has one site. Keep it out of shared notes and commit history.
- `LIVE_PUMP=true`: also runs the pump and Bluetooth-signing tests, which act on the Receiver (a real pump start and a signed start frame). Set it only for a local test server. The file says never set it for a production server.

The site needs a Transmitter, a Receiver and a Gateway with a recent record. The file header names the test UIDs the backend's seed data uses. Without `LIVE_ORIGIN` and `LIVE_TOKEN` all 8 tests in the file are skipped with the message "set LIVE_ORIGIN and LIVE_TOKEN to run". Without `LIVE_PUMP=true` the pump tests are skipped with their own message, and the rest run when the first two defines are set.

### 4.3 Analyzer

```
flutter analyze
```

Uses `analysis_options.yaml` in the repository root. This document does not record an analyzer result.

### 4.4 On-device tests

Run one integration file on a connected device or emulator, with the flavor:

```
flutter drive --driver=test_driver/integration_test.dart \
  --target=integration_test/<file>.dart -d <device-id> --flavor customer
```

Replace `<file>` with one of the files in `integration_test/` and `<device-id>` with the device from `flutter devices`. Use `--flavor staff` for the staff app. The screenshot files are written to `build/screenshots` unless `SCREENSHOT_DIR` is set.

Some files give their own run line in the header and use `flutter test` instead:

```
flutter test integration_test/production_flow_test.dart -d <device-id> --flavor staff
flutter test integration_test/live_app_test.dart -d <device-id> \
  --dart-define=API_ORIGIN=http://<server-host>:8000 \
  --dart-define=LIVE_HARNESS_URL=http://<harness-host>:9000
```

`live_app_test.dart` needs a live server and a test harness; it is skipped unless `LIVE_HARNESS_URL` is set. Use placeholders for the hosts in shared notes. The file header gives the Android emulator address used for the local setup.

### 4.5 Demo login for manual checks

Manual checks outside the tests use the demo login, described in `CLAUDE.md`:

```
flutter run --flavor customer --dart-define=USE_FAKE_AUTH=true
flutter run --flavor staff --dart-define=USE_FAKE_AUTH=true
```

The demo login accepts any password. The customer OTP is 1234. Bluetooth in the demo uses the dummy links, not a device.

## 5. Facts not in code

- Test counts for each folder, and whether every test in `integration_test/` passes on current devices. Those were not run.
- The analyzer result. The command is given but was not run for this document.
- Whether the staff licence and Bluetooth tests pass on physical hardware. The Bluetooth unit tests use fake devices; physical device results are in the separate result documents under `docs/`, not in this file.
