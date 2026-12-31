# Production user: communication report (30-12-2026, updated)

Checked: app `main` `0c19a0c` (PR #224 merged); server GitHub `itsoftland/AquaCommunica` `master` `0939c56`; firmware `Firmware codes.zip` (18:03, 30-12-2026), 29-12 builds and 30-12 source zips.

Scope: production role (Give Life, Register, Reset, Replace, Recreate, Release) and the Bluetooth identity write they depend on. Other roles: [APP_PENDING_30-12-2026.md](APP_PENDING_30-12-2026.md).

Method: grep and diff on named files. Static only; no bench or live run. Examples are illustrative, not captured from a device or server run. Verify before acting.

Status key: **Open** = not fixed; **Decision** = owner must choose; **Done** = fixed on `main`; **Verify** = needs hardware or live server.

Changes since the previous version (#222): START 600 s rule accepted and merged (#224, P3); patch 2 (assign by serial without Bluetooth check) rejected (P4); `Backend.zip` no longer at the Desktop path (S4 to confirm); patch folder `APP_PATCH_30-12-2026/` no longer on the Desktop.

## Summary by developer

| Developer     | Open items   | Blocked on                                           |
| ------------- | ------------ | ---------------------------------------------------- |
| Firmware      | 8 (F1 to F8) | Factory-record fix, config service, build choice     |
| Server        | 5 (S1 to S5) | Key fingerprint, repo visibility, legacy routes, zip |
| App           | 7 (A1 to A7) | F1, F2, F3; test server                              |
| Product owner | 2 (P1, P2)   | Receiver build choice, restart path                  |
| QA            | 2 (Q1, Q2)   | Receiver test server, bench                          |

---

## Firmware developers

| #   | Item (where)                                                                                                               | Explanation                                                            | Example                                                                                                               | Pros of fix                                 | Cons of fix                          | Action                                                             |
| --- | -------------------------------------------------------------------------------------------------------------------------- | ---------------------------------------------------------------------- | --------------------------------------------------------------------------------------------------------------------- | ------------------------------------------- | ------------------------------------ | ------------------------------------------------------------------ |
| F1  | Factory-record check, set, clear disagree (critical). 29-12 `components/aqua_config/src/aqua_config.c` lines 310, 348, 429 | Same record state gives different replies per step                     | Check blank → `$0,not_configured#`; set after factory record → `$1,already_configured#`; clear → `$2,not_configured#` | One reply per state; app flow simple        | Firmware change, reflash, bench test | Decide one reply per state; send to app team                       |
| F2  | Config service `843c5052` / write `843c3001` / reply `843c3002` missing from 30-12 Receiver source (0 hits)                | Identity write uses it. Present in 29-12 build, absent in 30-12 source | App writes `$1,config,...#` → no reply on `843c3002` → timeout, identity not written                                  | Identity write works                        | Source and build must match          | Confirm shipped source; restore the service if it ships            |
| F3  | Restart `0x30` (AQRC 48) removed (`AM_CMD_RESTART`: 0 hits in 30-12 source)                                                | Old firmware accepted restart                                          | App restart → BAD_FRAME or no result                                                                                  | App restart works unchanged                 | Firmware change                      | Restore `AM_CMD_RESTART`, or app uses server cmd 48 only           |
| F4  | Advertised name `AQRX-<uid>` (`aqua_ble.c:469`) vs `SILRX` in 29-12                                                        | New name has no type word                                              | Give Life scan by `SILRX` finds nothing                                                                               | App accepts both (#215); no firmware change | Name does not show the type          | Confirm on hardware                                                |
| F5  | Header says "key ships inside the app" (`aqua_mgmt.h` header comment; line not checked)                                    | Contradicts rule: no key in app or firmware; server signs              | Reader thinks a key is shipped                                                                                        | Doc matches rule                            | None                                 | Correct the comment. If a key really ships, it is a security issue |
| F6  | 30-12 source partial: 78 files vs 193 in the 29-12 build                                                                   | Files missing, e.g. `aqua_config.c`                                    | Build from 30-12 source lacks F1 and F2 code                                                                          | Full check possible                         | Work to supply                       | Send full source tree                                              |
| F7  | `enc_uid` byte order not verified end to end                                                                               | XOR with 4 HMAC bytes; order must match server, firmware and app       | Server `1A2B3C4D`; firmware reads reversed → wrong UID                                                                | Confirmed match                             | Needs test vector                    | Send test vector: input, key, expected `enc_uid`                   |
| F8  | `$0,mismatch#` devices (Q8)                                                                                                | Some units answer mismatch; firmware path unclear                      | Unit answers mismatch after replace                                                                                   | Clear reason to user                        | Unknown which build                  | Confirm build and when it answers                                  |

Also open, not production: TX, FR2 and Gateway phone services `843c504d`, `843c1001`–`843c1009` (no app screens, D2); Wi-Fi `0x11` and OTA `0x20` on Receiver (no frame spec, D1 and Q3).

---

## Server developers

| #   | Item (where)                                                                                           | Explanation                                                   | Example                                           | Pros of fix               | Cons of fix               | Action                                                                                                                  |
| --- | ------------------------------------------------------------------------------------------------------ | ------------------------------------------------------------- | ------------------------------------------------- | ------------------------- | ------------------------- | ----------------------------------------------------------------------------------------------------------------------- |
| S1  | Key fingerprint not confirmed (critical). `ble_key_fingerprint`; test server `BLE_APP_KEY_HEX` not set | Server key must equal Receiver key; no check run              | Wrong key → every signed AQRC refused by Receiver | Proves match before bench | Needs server shell access | Run fingerprint command; compare with Receiver                                                                          |
| S2  | Legacy `transfer-ownership/<pk>/` and `/verify/` still routed (`apps/apk/urls.py` lines 47–52)         | One-call transfer deletes holder login. App does not use them | POST to old route → holder logged out, no OTP     | Closes OTP bypass         | Old clients break         | Disable the routes                                                                                                      |
| S3  | Repo `itsoftland/AquaCommunica` PUBLIC (`gh`)                                                          | Server team said private (SERVER-16)                          | Anyone reads code and history                     | Private: no exposure      | CI or forks may break     | Set private, or confirm visibility                                                                                      |
| S4  | `Backend.zip` with `.env` and `.dump` files (earlier copy)                                             | Secrets in a shared zip. Not at the Desktop path now          | `.env` holds DB password and secret key           | Removes exposure          | Rebuild takes time        | Confirm deleted or moved. Check any other copy. Rebuild with `deploy/make_source_zip.sh`. Rotate if it left the company |
| S5  | Local server copy `scratchpad/backend2` differs from `master` (40 files)                               | Deployed version unknown                                      | Fix made in one copy only                         | One source of truth       | Needs check               | Confirm deployed commit                                                                                                 |

---

## App developers

| #   | Item (where)                                                                                                 | Explanation                                                                           | Example                                            | Pros of fix           | Cons of fix                    | Action                                        |
| --- | ------------------------------------------------------------------------------------------------------------ | ------------------------------------------------------------------------------------- | -------------------------------------------------- | --------------------- | ------------------------------ | --------------------------------------------- |
| A1  | `replace_problem` not read (`device_service_screen.dart` `_runReplace`)                                      | Gate uses `can_replace` and always shows the transmitter text                         | New server reason → transmitter text shown wrongly | Right text per reason | Small change                   | Read `replace_problem`; map each code to text |
| A2  | `recreate_problem`: only two codes have text (`device_activation.dart` `recreateRefusal`)                    | Server sends `device_assigned` and `device_on_tank` only                              | New code → generic message                         | Clear text            | Needs server code list         | Add text when server adds codes               |
| A3  | `configure_problem` not read                                                                                 | `configurable` and `configure_message` cover it                                       | None today                                         | Explicit code         | Redundant                      | Optional                                      |
| A4  | Restart `0x30` still sent (`rx_profile.dart`)                                                                | Firmware 30-12 removed it                                                             | Restart refused by Receiver                        | Matches firmware      | Depends on F3                  | Wait for F3, or switch to server cmd 48 (P2)  |
| A5  | Identity write blocked on F2 (`config_link.dart`, `config_frames.dart`)                                      | Needs config service                                                                  | Give Life stops at the write                       | Works once F2 ships   | Blocked                        | None until F2                                 |
| A6  | Reset read-back not run on hardware (`device_service_screen.dart` `_clear`; `config_link.dart` clear switch) | Logic checked: `$2,not_configured#` = success; check `$0,not_configured#` skips clear | Reset on blank unit → no error, read-back blank    | Logic right on paper  | Not run                        | Bench run (APP-3)                             |
| A7  | Live production tests not run (APP-7 replace, release, reset; APP-10 write bodies)                           | No test server with a Receiver                                                        | Replace live call untested                         | Catches body mismatch | Needs test server and Receiver | Run after F2 and test server exist            |

Done, no action: error texts for all production and pump codes (#199, #214, #216); `AQRX-` blank scan (#215, reversed by #227: Receiver 1.2.0 refused as old firmware); config reply parser covers all 29-12 codes; device-details fields match server response; START 600 s rule (P3, #224).

---

## Product owner

| #   | Decision                                           | Options                                               | Pros                                                            | Cons                                                              | Status                      |
| --- | -------------------------------------------------- | ----------------------------------------------------- | --------------------------------------------------------------- | ----------------------------------------------------------------- | --------------------------- |
| P1  | Receiver build to ship                             | 29-12 build; 30-12 source                             | 29-12: config service, restart. 30-12: `AQRX-` name, newer code | 29-12: old name. 30-12: no config service, no restart             | Open. Blocks F2, F3, A4, A5 |
| P2  | Restart path                                       | Firmware restores `0x30`; app uses server cmd 48 only | Restore: app unchanged. Switch: no firmware change              | Restore: firmware work. Switch: app and server work               | Open (A4)                   |
| P3  | START 600 s age rule                               | Accept; reject                                        | Accept: stale levels cannot start the pump                      | Conflicts with D4 if applied to "No data" (it is not: START only) | Accepted, #224              |
| P4  | Assign by serial without Bluetooth check (patch 2) | Accept; keep check                                    | Accept: faster assign                                           | Unconfirmed device can be assigned                                | Rejected, not applied       |

---

## QA

| #   | Item                                   | Explanation                                   | Needed                           |
| --- | -------------------------------------- | --------------------------------------------- | -------------------------------- |
| Q1  | Live production calls not run          | Needs test server with a Receiver (SERVER-10) | Server team                      |
| Q2  | Bench Bluetooth checks not run (APP-3) | Identity write, reset, `AQRX-` scan, restart  | Receiver and firmware build (P1) |

Emulator results (demo mode only): [EMULATOR_TEST_RESULTS_30-12-2026_main_1f56cd5.md](../../EMULATOR_TEST_RESULTS_30-12-2026_main_1f56cd5.md).
