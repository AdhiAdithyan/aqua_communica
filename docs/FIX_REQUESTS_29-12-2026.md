# Fix requests: backend, mobile app and firmware, 29-12-2026

For the developers who must change code. Each item says what is wrong, where, what to change, who owns it and whether it is blocked. Read the section for your team; the **Decisions** section needs people outside the code.

Sources: this repo on `main` (after PR #162), `Firmware codes.zip` (RECEIVER, GATEWAY ESP32, GATEWAY FR, REPEATER FR1, REPEATER FR2, TX, all 28-12-2026), `Backend.zip` (29-12-2026). Replies already sent: `REPLY_TO_APP_DEVELOPER_29-12-2026.md` and `REPLY_TO_FIRMWARE_DEVELOPERS_29-12-2026.md`, which list the server's changes and the firmware items in full. Items marked **not re-verified** were not checked against current source in this pass.

## 0. Deploy order (read first)

1. **The app must ship before the server enforces `old_unit`.** The app now sends it (PR #161). Old app builds send no `old_unit`, so every site replace from them fails with 409 `old_unit_not_cleared`. Confirm the app version in use by customers before enabling the rule.
2. **Pump control stays off** until the backend flag `PUMP_COMMANDS_ENABLED` is turned on deliberately (BE-1).
3. Firmware changes on FW-1 and FW-2 block production use of the Receiver over Bluetooth. Do not ship production Receivers before they are resolved.

## 1. Decisions (no code yet)

| ID  | Question                                                                                             | Options                                                                                                                                              | Owner                         |
| --- | ---------------------------------------------------------------------------------------------------- | ---------------------------------------------------------------------------------------------------------------------------------------------------- | ----------------------------- |
| D-1 | How does a production Receiver get the key that verifies server-signed commands (AQRC, AQRP, AQRW)?  | (a) per-device key written at Give Life; (b) one production key in firmware, built by the release pipeline; (c) other, agreed by firmware and server | Firmware lead and server lead |
| D-2 | May the device secret be read over BLE after configuration (`$0,config_check`)?                      | (a) no: reply `configured` without the secret; (b) yes, but only after an authenticated step                                                         | Firmware lead, with app team  |
| D-3 | Which side owns the battery warning threshold?                                                       | (a) server `<= 20` stays, app changes to `<= 20`; (b) app stays `< 20`, server changes                                                               | App lead and server lead      |
| D-4 | Firmware for ADD_SOURCE, REMOVE_SOURCE and FW_UPDATE: implement, or stop the server publishing them? | (a) implement in Gateway FR; (b) server stops publishing until implemented                                                                           | Gateway team and server lead  |
| D-5 | Must the app keep the stored secret after a device is given?                                         | (a) delete it once the label and export are done; (b) keep it (current behaviour)                                                                    | App lead and product owner    |

## 2. Firmware

### 2.1 Receiver (RECEIVER 28-12-2026, v1.2.1)

| ID        | Priority        | Problem                                                                                                                                                                       | Where                                                                | Fix                                                                                                      | Status         |
| --------- | --------------- | ----------------------------------------------------------------------------------------------------------------------------------------------------------------------------- | -------------------------------------------------------------------- | -------------------------------------------------------------------------------------------------------- | -------------- |
| FW-1      | High            | Command-verification key is `BENCH_APP_KEY`. The macro is defined in `bench_profile.h`, which is not in the package. A production unit cannot verify a server-signed command. | `main/app_main.c:107`; `components/aqua_mgmt/include/aqua_mgmt.h:15` | Implement D-1. Remove the bench key from production builds. Make the build fail when no key is provided. | Blocked on D-1 |
| FW-2      | High (security) | `$0,config_check` returns `configured,<serial>,<name>,<64-hex secret>` to any BLE client.                                                                                     | `components/aqua_config/src/aqua_config.c:300-314`                   | Implement D-2. Do not reply with the secret to an unauthenticated read.                                  | Blocked on D-2 |
| FW-3      | Low             | GATT device name is `AQUA-RX` when management is off. The app recognises only `SILRX` and `AQRX-`.                                                                            | `components/aqua_ble/src/aqua_ble.c:607`                             | Use the `SILRX` name, or confirm the advert name is always used for scanning.                            | Open           |
| X1, RX-D3 | Medium          | A blank unit with a built-in number (`0x50000001`) can carry the number of a customer's device.                                                                               | `components/aqua_mgmt/include/aqua_ident.h`; server reply §3         | Blank units show no number (option (a) of RX-D3).                                                        | Open           |
| X8        | Medium          | Start-up can erase the record (`nvs_flash_erase()` in `app_main.c`). The server still counts the number as in use.                                                            | `main/app_main.c`                                                    | Do not erase the identity on start-up.                                                                   | Open           |

### 2.2 Gateway ESP32 (GATEWAY ESP32 28-12-2026)

| ID       | Priority | Problem                                                                                                      | Fix                                                                                                    | Status        |
| -------- | -------- | ------------------------------------------------------------------------------------------------------------ | ------------------------------------------------------------------------------------------------------ | ------------- |
| G3       | High     | A set without proof is stored (`GWID_REQUIRE_PROOF 0`). An identity the server did not make can be stored.   | Set `GWID_REQUIRE_PROOF` to 1 and refuse a set without proof.                                          | Open          |
| G5, G-D5 | Medium   | Built-in number `GW_UID 0x40000001` (`gw_config.h`) can match a customer's device.                           | Blank units show no number (option (a) of G-D5).                                                       | Open          |
| G7       | Medium   | A lost reply after a save leaves the set-up unreported; the server then refuses to assign the device.        | Send the reply and restart only after the save is confirmed; keep the report until the server answers. | Open          |
| BE-4     | Medium   | The server publishes ADD_SOURCE, REMOVE_SOURCE and FW_UPDATE. The Gateway answers `12 UNKNOWN_CMD` for them. | Implement or agree D-4.                                                                                | Open, see D-4 |

### 2.3 Gateway FR (GATEWAY FR 28-12-2026)

| ID  | Priority | Problem                                     | Fix                                                                           | Status |
| --- | -------- | ------------------------------------------- | ----------------------------------------------------------------------------- | ------ |
| F1  | Medium   | A power cut during a save loses the record. | Write the record in a way that survives a power cut (write new, then switch). | Open   |

### 2.4 Repeater FR#1 (REPEATER FR1 28-12-2026)

| ID     | Priority | Problem                                                                                                                                                                     | Fix                                                    | Status |
| ------ | -------- | --------------------------------------------------------------------------------------------------------------------------------------------------------------------------- | ------------------------------------------------------ | ------ |
| R6     | High     | FR#1 expects the factory number; FR#2 sends the configured one. No readings reach the server from that site.                                                                | Use the same number rule as FR#2 (the configured one). | Open   |
| R1, R2 | Medium   | The factory number stays in use after a save. The server does not know factory numbers; records under an unknown number are stored as unregistered and do not reach a tank. | Stop using the factory number after a save.            | Open   |
| R4     | Medium   | Reply and restart after a save: a lost reply means the set-up may never be reported.                                                                                        | As G7.                                                 | Open   |

### 2.5 Repeater FR#2 (REPEATER FR2 28-12-2026)

| ID  | Priority | Problem                                                       | Fix                             | Status |
| --- | -------- | ------------------------------------------------------------- | ------------------------------- | ------ |
| R6  | High     | Sends the configured number; FR#1 expects the factory number. | Agree with FR#1 (see R6 above). | Open   |

### 2.6 Transmitter (TX 28-12-2026)

The TX items are in the TX section of `REPLY_TO_FIRMWARE_DEVELOPERS_29-12-2026.md`. Not re-checked in this pass. TX advert company ID `0x2ED0` matches the app.

## 3. Backend (server)

Items below are from the 28-12 backend comparison, re-checked against `Backend.zip` (29-12-2026) where marked.

| ID     | Priority | Problem                                                                                                                              | Where                                                                      | Fix                                                                      | Status           |
| ------ | -------- | ------------------------------------------------------------------------------------------------------------------------------------ | -------------------------------------------------------------------------- | ------------------------------------------------------------------------ | ---------------- |
| BE-1   | Medium   | Internet pump start and stop return 503 `pump_control_disabled` while `PUMP_COMMANDS_ENABLED` is false (default).                    | `apps/data_api/views.py:157`; `apps/data_api/commands.py:38-39`            | Set the flag when pump control is approved. Not a code bug.              | Config, verified |
| BE-4   | Medium   | `COMMANDS` publishes ADD_SOURCE, REMOVE_SOURCE and FW_UPDATE, which the Gateway does not implement.                                  | `apps/mqtt/services/commands.py:29-33`                                     | See D-4.                                                                 | Verified, open   |
| BE-5   | Medium   | Levels are fanned out to every Receiver of a record set (`level_topic(rx)` per `receiver_uid`), with no path check in the code read. | `apps/mqtt/services/ingest.py:437-446`                                     | Add the path check (or confirm it exists elsewhere). Not fully verified. | Partly verified  |
| BE-6   | Low      | Battery warning: server raises at `batt <= 20` (`BATTERY_LOW_PCT = 20`); app warns at `< 20`.                                        | `apps/data_api/alerts.py:26, 48`; app `lib/data/level_rules.dart:53`       | See D-3.                                                                 | Verified, open   |
| BE-8   | Low      | Profile CRC repair and the "set by the app" audit entry.                                                                             | `apps/data_api/ble.py:105-111`                                             | The CRC repair is present now. Confirm the audit entry.                  | Partly verified  |
| BE-2   | High     | Receiver must refuse a command with no `exp`, no clock, or `exp` more than 60 s after `t` before internet pumping is enabled.        | Firmware doc `FIRMWARE_REQUEST_PUMP_LIMIT_AND_STATE.md` (not in this repo) | Firmware and server to agree the check.                                  | Not re-verified  |
| BE-3   | Medium   | Receiver server connection needs `srv_ca.h`; password loading is undecided.                                                          | Same firmware document                                                     | Firmware and server to decide.                                           | Not re-verified  |
| BE-7   | Low      | A retry after 503 reuses the Idempotency-Key; the user sees "expired" instead of "could not be sent".                                | App `lib/data/pump_controller.dart:66`                                     | Fix in app (see App 4.4).                                                | Not re-verified  |
| BE-9   | Low      | Firmware doc omits the < 5 site refusal (409 `pump_limit_out_of_range`) and cites a missing file.                                    | Firmware doc §2, §8                                                        | Update the firmware doc.                                                 | Not re-verified  |
| S1–S28 | —        | Server answers for the configuration items.                                                                                          | `SERVER_ANSWERS_CONFIGURATION_29-12-2026.md` (not provided)                | Check that the answers are deployed.                                     | Not checked      |

Also for the server team: the reply says `device-registration-status/` answers 200 for a repeat, `release-device/` exists, `device_type` is required on reset and replace, and `old_unit` is required on site replace. The app now follows these (PR #161).

## 4. Mobile app

| ID    | Priority | Problem                                                                                                                                                                                                                                                     | Where                                                                       | Fix                                                                                                  | Status       |
| ----- | -------- | ----------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- | --------------------------------------------------------------------------- | ---------------------------------------------------------------------------------------------------- | ------------ |
| APP-A | Low      | Battery warning threshold differs from the server.                                                                                                                                                                                                          | `lib/data/level_rules.dart:53`                                              | See D-3.                                                                                             | Open         |
| APP-B | Low      | Legacy manufacturer ID `0x01D9` is accepted. No firmware uses it.                                                                                                                                                                                           | `lib/ble/tx_scanner.dart:36, 48`                                            | Remove when no legacy unit is in the field.                                                          | Open         |
| APP-C | Medium   | Stored secret is kept after use (reply A1).                                                                                                                                                                                                                 | `lib/data/given_devices.dart`                                               | See D-5.                                                                                             | Decision     |
| APP-D | Low      | Serial number is not checked for case and format in every call (reply A11). The device service screen does check it; assign and replace do not appear to.                                                                                                   | `lib/features/customers/site_config_screen.dart`, `lib/data/customers.dart` | Check the 16-character form (YYYYMM, type, 8 digits) before sending.                                 | Not verified |
| APP-E | Medium   | Error texts for the new 409 codes (`device_not_registered`, `device_not_configurable`, `device_reserved`, `pump_running`, `reissue_open`, `device_type_mismatch`, `device_not_cleared`). The app shows only `device_assigned` and `device_on_tank` by name. | `lib/data/customers.dart`, `lib/features/devices/*`                         | Check that `ApiError` shows the server `message` for every code.                                     | Not verified |
| APP-F | Low      | Pump retry after 503 reuses the Idempotency-Key (BE-7).                                                                                                                                                                                                     | `lib/data/pump_controller.dart:66`                                          | On 503 `pump_control_disabled` or other "not sent" answers, show "could not be sent", not "expired". | Open         |
| APP-G | Info     | Reset and replace send `device_type` and `release-device/` is called (PR #161). Not yet tested against the live server.                                                                                                                                     | `lib/data/auth_repository.dart`                                             | Run against the server test environment.                                                             | Open         |

Done in the app, no action: `old_unit` on site replace (PR #161); `device_type` on reset and replace (PR #161); `can_release` and `cleared` read (PR #161); 200 repeat for registration (PR #161); CONFIG read-back (matches firmware, verified); reset and replace `sl_no` (fixed earlier); result texts 9–12 for Receiver results (PR #160); CSV UUID column removed (PR #162).

## 5. Test and verification status

- App: `flutter test` 491 passed; `flutter analyze lib test` clean (PR #162 state).
- Firmware: not built or flashed; checked by reading source only.
- Server: checked by reading `Backend.zip` only; no live tests.
- No live device or live server test was run for any item.
