# Mismatches: backend, mobile app and firmware, 28-12-2026

One place for what is still wrong between the three sides. It replaces the 24-12 reports, which describe older code.

Read each item as: **what differs**, **where** (file and line), **effect**, **who fixes it**, and **status**.

- **Verified today**: checked by reading the source in this repo (`main`, after PR #158) and the Receiver firmware package `RECEIVER 28-12-2026.zip`.
- **Not re-verified**: taken from an earlier report. The server source could not be checked: `Backend.zip` on the Desktop is not a readable zip (its central directory is damaged).

## 1. Scope and sources

| Side                   | Source checked                                                   | Basis                                                                     |
| ---------------------- | ---------------------------------------------------------------- | ------------------------------------------------------------------------- |
| Mobile app             | `lib/`, `main` at PR #158                                        | Verified today                                                            |
| Receiver firmware      | `Firmware codes.zip` > `RECEIVER 28-12-2026.zip` (version 1.2.1) | Verified today                                                            |
| Backend (server)       | `Backend.zip`, 24-12-2026                                        | Not readable; items from the 28-12 backend comparison are not re-verified |
| Gateway, repeaters, TX | Firmware package                                                 | Not compared in this document                                             |

Nothing was built, flashed or run against a live server.

## 2. Summary

| ID          | Side                   | Item                                                                                  | Severity        | Status                          |
| ----------- | ---------------------- | ------------------------------------------------------------------------------------- | --------------- | ------------------------------- |
| FW-1        | Firmware               | Command-signing key is not in the delivered source; no production key path            | High            | Open, verified                  |
| FW-2        | Firmware               | `$0,config_check` returns the device secret to any BLE client                         | High (security) | Open, verified                  |
| APP-1       | App                    | Receiver result codes 9, 10, 11 use texts that do not match the firmware              | Medium          | Fixed (`receiverResultText`)    |
| APP-2       | App                    | Result codes 12 and 13 are shown for Receiver results; the Receiver never sends them  | Low             | Open, verified                  |
| FW-3        | Firmware               | GATT name `AQUA-RX` when management is off; app does not recognise it                 | Low             | Open, verified (impact limited) |
| APP-3       | App                    | Legacy manufacturer ID `0x01D9` is accepted; no firmware uses it                      | Info            | Open, verified                  |
| APP-4       | App                    | Reset and replace bodies had no `device.sl_no` (H-1, H-2 of the 28-12 backend report) | —               | **Fixed**, verified             |
| APP-5       | App                    | CONFIG read-back of `[10]`/`[11]`                                                     | —               | **Not a mismatch**, verified    |
| BE-1 … BE-9 | Backend and cross-side | See section 5                                                                         | Mixed           | Not re-verified                 |

## 3. Firmware (Receiver)

### FW-1. Command-signing key is not in the delivered source (High, open)

- **Firmware:** `main/app_main.c:107`: `s_app_key = BENCH_APP_KEY`. `components/aqua_mgmt/include/aqua_mgmt.h:15` says the production key "must exist only on the server that signs the frames". `BENCH_APP_KEY` is defined nowhere in the package. The package README says `bench_profile.h` (which holds the bench key bytes) was left out on purpose.
- **App and server:** the app holds no key. The server signs every AQRC, AQRP and AQRW frame (`POST /devices/{rx}/ble-command`, `ble-profile`).
- **Effect:** a production Receiver cannot verify a server-signed command. The package does not build as delivered. Only bench builds can run commands.
- **Who fixes:** firmware and server teams agree how the per-device or production key reaches the Receiver. Nothing in the app changes.

### FW-2. Config check returns the device secret (High, security, open)

- **Firmware:** `components/aqua_config/src/aqua_config.c:300-314`: `$0,config_check` answers `$0,configured,<serial>,<name>,<64-hex secret>` to any connected client. There is no authentication on this read.
- **App:** `lib/ble/config_link.dart` reads the secret from this reply. The Give Life flow depends on it.
- **Effect:** anyone within BLE range can read the secret of a configured Receiver.
- **Who fixes:** firmware decides whether the secret may be read after configuration. If it may not, the app must stop asking for it and use another check.

### FW-3. GATT name `AQUA-RX` when management is off (Low, open)

- **Firmware:** `components/aqua_ble/src/aqua_ble.c:607` sets the GATT device name to `AQUA-RX` when `s_mgmt_on` is false. The advert name is `s_name` (`SILRX`, line 494).
- **App:** `lib/ble/tx_scanner.dart:23` recognises `SILRX` and `AQRX-` only.
- **Effect:** probably none, because the advert carries `SILRX`. Confirm with a scan of a unit with management off.

### Firmware facts checked (no mismatch)

- Frame sizes: AQRS 32, AQRC 32, AQRA 12, AQRP 64, profile read 26.
- UUIDs: service `843c86a9`, characteristics `0001`–`0004`; production `843c5052`, `3001`, `3002`.
- Status states, flag bits, relay-to-level mapping (R5 = flow).
- Command codes `0x01`, `0x02`, `0x03`, `0x30`; profile body offsets; mode bits `0x01` start hold, `0x02` stop until start.
- Config frames `$0`, `$1`, `$2`: field counts, `enc_uid` derivation, proof, serial 16, name 9, secret 64 hex, UID class `5`.
- The CONFIG answer echoes the active mode bits and pulse in AQRA `[10]` and `[11]` (`app_main.c:391-393`).

## 4. Mobile app

### APP-1. Result texts for codes 9, 10, 11 (Medium, fixed)

- **App:** `lib/core/result_texts.dart:25-31`: 9 "Invalid settings", 10 "Could not save", 11 "Command expired, or the device clock is not set".
- **Receiver firmware** (`aqua_mgmt.h:60-100, 128`): 9 `AM_R_BAD_PROFILE`, 10 `AM_R_STORE_FAILED`, 11 `AM_R_BAD_SETTINGS`. The Receiver has no expiry or clock result.
- **Effect:** code 11 from the Receiver reads as a clock problem when the settings are invalid. A user is sent to the wrong fix.
- **Note:** `resultText` is also used for server results. Whether 11 means "expired" for the server is not checked here (server not readable). Keep one text per source: a Receiver result text and a server result text.
- **Fix:** `receiverResultText` in `lib/core/result_texts.dart` gives Receiver results the firmware meaning (9 and 11 "Settings out of range", 10 "could not save"). `resultText` keeps the server meaning (11 = expired, per `docs/API.md` `EXPIRED`). Receiver screens use `receiverResultText`.

### APP-2. Codes 12 and 13 for Receiver results (Low, open)

- **App:** `result_texts.dart:29-30`: 12 "does not support that command", 13 "values are not accepted".
- **Firmware:** the Receiver's result enum stops at 11. Codes 12 and 13 are not defined in the Receiver source. The Gateway uses its own codes (`gw_uartlink.h`).
- **Effect:** none unless a server sends them for a Receiver command.
- **Who fixes:** app, after checking the server.

### APP-3. Legacy manufacturer ID `0x01D9` (Info, open)

- **App:** `lib/ble/tx_scanner.dart:36, 48`: accepts `0x01D9` as a legacy TX advert.
- **Firmware:** no TX, Receiver, repeater or Gateway source uses `0x01D9`. TX uses `0x2ED0` since 4 Nov 2026, which the app also uses (verified).
- **Effect:** none for current units. Remove when no legacy unit is in the field.

### APP-4. Reset and replace bodies (fixed)

- The 28-12 backend comparison (H-1, H-2) says the reset and replace bodies lack `device.sl_no` and the server returns 400.
- **Today:** `lib/data/auth_repository.dart:469` and `:480` send `'device': {'sl_no': ...}`. Fixed.

### APP-5. CONFIG read-back (not a mismatch)

- An earlier review said the app compares a read-back the Receiver does not send. That was wrong. The firmware echoes `[10]` mode bits and `[11]` pulse (section 3). `RxConfig.fromResult` and `runRxConfig` are correct. Existing tests pass (`test/customers_test.dart`, `test/fix_ble_review_test.dart`).

## 5. Backend and cross-side (not re-verified)

These come from `docs/mismatch-reports/BACKEND_ZIP_COMPARISON_28-12-2026.md`. Treat each as a claim to check against the server source.

| ID   | Side                   | Claim                                                                                                                                                       | Where it says to look                                                  |
| ---- | ---------------------- | ----------------------------------------------------------------------------------------------------------------------------------------------------------- | ---------------------------------------------------------------------- |
| BE-1 | Server vs app          | Internet pump start and stop return 503 `pump_control_disabled` while the flag is off                                                                       | `lib/data/aqua_api.dart:148-165` (app), server config                  |
| BE-2 | Firmware doc vs server | Receiver must refuse commands with no `exp`, no clock, or `exp` more than 60 s after `t` before internet pumping is enabled                                 | `FIRMWARE_REQUEST_PUMP_LIMIT_AND_STATE.md` §4.1, §8 (not in this repo) |
| BE-3 | Firmware doc vs server | Receiver server connection needs `srv_ca.h`; password loading undecided                                                                                     | same document, §4.1, §9                                                |
| BE-4 | Server vs firmware     | Gateway: ADD_SOURCE, REMOVE_SOURCE, FW_UPDATE, RESEND, REBOOT, STATUS_NOW are built and published, but the doc says ADD, REMOVE and FW_UPDATE are not built | `apps/mqtt/...` (server)                                               |
| BE-5 | Server vs firmware doc | Levels are sent to every Receiver of a tank with no path check                                                                                              | `apps/mqtt/services/ingest.py:437-446`; flag `settings.py:113`         |
| BE-6 | Server vs app          | Battery low alert: server raises at `batt <= 20`, app warns at `< 20`                                                                                       | `apps/data_api/alerts.py:48`; app `level_rules.dart`                   |
| BE-7 | App vs server          | Retry after 503 reuses the Idempotency-Key; user sees "expired" instead of "could not be sent"                                                              | `lib/data/pump_controller.dart:66`                                     |
| BE-8 | Server vs app          | Server does not repair the profile CRC; "set by the app" audit entry is never written                                                                       | `apps/data_api/ble.py:109-110`, `views.py:270, 299-305`                |
| BE-9 | Firmware doc           | Doc omits the < 5 site refusal (409 `pump_limit_out_of_range`); cites a missing file `APP DEVELOPER TASKS 23-12-2026.md`; dated inconsistently              | firmware doc §2, §4.1, §8                                              |

Also not re-verified: the app's restart is a manual tap (`receiver_config_screen.dart`). The 28-12 report lists this as a firmware-doc mismatch (L-5).

## 6. Decisions needed

1. **FW-1:** who owns the Receiver command key, and how it is provisioned.
2. **FW-2:** may the device secret be read over BLE after configuration?
3. **APP-1:** is code 11 "expired" for the server, and for the Receiver "BAD_SETTINGS"? Confirm, then split the texts.
4. **Backend:** repair or re-send `Backend.zip` so BE-1 … BE-9 can be checked.

## 7. Documents removed

The 24-12 reports below were deleted from the repo (recoverable from git history). They described older code or refer to zip files that are no longer current:

- `docs/BACKEND_MISMATCHES.md`
- `docs/BACKEND_MISMATCHES_24-12-2026.md`
- `docs/MISMATCH_REPORT.md`
- `docs/OPEN_ISSUES.md`
- `docs/OPEN_ITEMS_REPORT.md`
- `docs/FIRMWARE_SERVER_APP_REPORT.md`
- `docs/FIRMWARE_SERVER_REQUESTS.md`
- `docs/mismatch-reports/APK aqua_communica_4 vs FIRMWARE MISMATCHES 24-12-2026.md`
- `docs/mismatch-reports/APP aqua_communica_4 VS RECEIVER FIRMWARE MISMATCHES 24-12-2026.md`
- `docs/mismatch-reports/GATEWAY CHECK OF APK aqua_communica_4 - APP SIDE 24-12-2026.md`

`docs/mismatch-reports/BACKEND_ZIP_COMPARISON_28-12-2026.md` is kept but is stale for H-1 and H-2 (fixed).

Keep `docs/mismatch-reports/CONFIG_MISMATCH_*.md` and `PENDING_BY_DEVELOPER_28-12-2026.md` until someone has checked their items against this document.
