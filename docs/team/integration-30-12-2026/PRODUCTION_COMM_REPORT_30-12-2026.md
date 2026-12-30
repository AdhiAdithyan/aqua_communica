# Production user: communication report (30-12-2026)

Checked: app `main` `cf3011d`; server GitHub `itsoftland/AquaCommunica` `master` `0939c56`; firmware `Firmware codes.zip` (18:03, 30-12-2026), 29-12 builds and 30-12 source zips.

Scope: production role (Give Life, Register, Reset, Replace, Recreate, Release) and the Bluetooth identity write they depend on. Other roles are in [APP_PENDING_30-12-2026.md](APP_PENDING_30-12-2026.md).

Method: grep and diff on named files. Static only; no bench or live run. Verify before acting.

Status key: **Open** = not fixed; **Decision** = owner must choose; **Done** = fixed on `main`; **Verify** = needs hardware or live server.

## Summary by developer

| Developer | Open items | Blocked on |
| --- | --- | --- |
| Firmware | 8 (F1 to F8) | Factory-record fix, config service, build choice |
| Server | 5 (S1 to S5) | Key fingerprint, repo visibility, legacy routes, zip |
| App | 7 (A1 to A7) | Firmware (F1, F2, F3), server test server (S-test) |
| Product owner | 4 (P1 to P4) | Decisions only |
| QA | 2 (Q1, Q2) | Receiver test server, bench |

---

## Firmware developers

| # | Item | Where | Explanation | Example | Pros of fix | Cons of fix | Action |
| --- | --- | --- | --- | --- | --- | --- | --- |
| F1 | Factory-record check, set and clear disagree (critical) | 29-12 `components/aqua_config/src/aqua_config.c` lines 310, 348, 429 | Check, set and clear answer differently for the same record state. App flow breaks at the first mismatch. | Blank unit: check → `$0,not_configured#`. Same unit after factory record: set → `$1,already_configured#`. Clear → `$2,not_configured#`. App reads each as a different state. | One answer per state. App flow stays simple. | Firmware change and reflash. Needs bench test. | Decide one reply per state. Send the table to the app team. |
| F2 | Config service `843c5052` / write `843c3001` / reply `843c3002` missing from 30-12 Receiver source | 30-12 `RECEIVER_SOURCE_30-12-2026` (0 hits) | Identity write uses this service. The 29-12 build has it; the 30-12 source does not. | App writes `$1,config,...#` to `843c3001`; no reply on `843c3002` → app timeout, identity not written. | App identity write works. Matches 29-12 build. | Source and build must match what ships. | Confirm which source ships. Restore the service if it ships. |
| F3 | Restart `0x30` (AQRC command 48) removed | 30-12 `aqua_mgmt.h` (`AM_CMD_RESTART` absent) | Old firmware accepted restart. New source does not define it. | App restart → firmware answers BAD_FRAME or no result. | App restart works without change. | Firmware change. | Restore `AM_CMD_RESTART`, or confirm app uses server cmd 48 only. |
| F4 | Advertised name changed to `AQRX-<uid>` | 30-12 `aqua_ble.c:469` | Old name `SILRX`. New name has no type word. | Give Life scan by `SILRX` finds nothing. | No firmware change needed if app accepts both. | Name no longer shows the type. | App accepts both (done, PR #215). Confirm on hardware. |
| F5 | Header says "key ships inside the app" | 30-12 `aqua_mgmt.h` header comment (line number not checked) | Contradicts the rule: no key in app or firmware; server signs. | Reader of header thinks a key is shipped. | Doc matches the rule. | None. | Correct the comment. If the key really ships, it is a security issue. |
| F6 | 30-12 source is partial | 30-12 Receiver zip: 78 files vs 193 in the 29-12 build | Some files are missing, e.g. `aqua_config.c`. | Build from 30-12 source fails or lacks F1 and F2 code. | Full source gives a full check. | Work to supply it. | Send the full source tree. |
| F7 | `enc_uid` byte order not verified end to end | Server `device.py` (`device_enc_uid`), firmware decrypt, app `encryptUid` | XOR with 4 bytes of HMAC. Byte order must match on all three sides. | Server gives `enc_uid` `1A2B3C4D`; firmware reads it reversed → wrong UID. | Confirmed match. | Needs test vector. | Give a test vector: input, key, expected `enc_uid`. |
| F8 | `$0,mismatch#` devices | Q8 in `QUESTIONS_FIRMWARE.md` | Some units answer mismatch on check. App handles it; firmware path unclear. | Unit answers mismatch after replace. | Clear reason for the user. | Unknown which build sends it. | Confirm which build sends it and when. |

Also for firmware (not production, listed for completeness):
- TX, FR2 and Gateway phone services `843c504d`, `843c1001`–`843c1009`: no app screens (App A9).
- Wi-Fi `0x11` and OTA `0x20` on Receiver: no frame spec yet (Q3, FIRMWARE-3).

---

## Server developers

| # | Item | Where | Explanation | Example | Pros of fix | Cons of fix | Action |
| --- | --- | --- | --- | --- | --- | --- | --- |
| S1 | Key fingerprint match not confirmed (critical) | `ble_key_fingerprint` command; test server `BLE_APP_KEY_HEX` not set | Server key must equal the Receiver key. No check run. | Wrong key → every signed AQRC refused by Receiver. | Proves key match before bench. | Needs server shell access. | Run fingerprint command on test server; compare with Receiver. |
| S2 | Legacy `transfer-ownership/<pk>/` and `/verify/` still routed | `apps/apk/urls.py` lines 47–52 | One-call transfer deletes holder login. App does not use it. | `POST` to old route → holder logged out, no OTP. | Closes a path that breaks the OTP decision. | Any old client using it breaks. | Disable the routes. |
| S3 | Repo PUBLIC | `gh repo view itsoftland/AquaCommunica` → PUBLIC | Server team reported private (SERVER-16). | Anyone can read server code and history. | Private repo: no exposure. | Some CI or forks may break. | Set private, or confirm visibility. |
| S4 | Local `Backend.zip` holds `.env` and 4 `.dump` files | Desktop `AquaCammunica_Sanju/Backend.zip` (not the repo) | Secrets in a shared zip. | `.env` lists DB password and secret key. | Removes secret exposure. | Rebuild takes time. | Delete. Rebuild with `deploy/make_source_zip.sh`. Rotate if it left the company. |
| S5 | Local server copy differs from GitHub `master` | `scratchpad/backend2/Backend` vs `master` (40 files) | Unknown which is deployed. | Fix made in one copy, missing in the other. | One source of truth. | Needs check. | Confirm deployed commit. |

---

## App developers

| # | Item | Where | Explanation | Example | Pros of fix | Cons of fix | Action |
| --- | --- | --- | --- | --- | --- | --- | --- |
| A1 | `replace_problem` not read; replace gate shows fixed text | `device_service_screen.dart` `_runReplace`; `auth_repository.dart` | Gate uses `can_replace` only and always shows the transmitter text. | New server reason → transmitter text shown wrongly. | Right text for every reason. | Small change. | Read `replace_problem`, map each code to text. |
| A2 | `recreate_problem`: only two codes have text | `device_activation.dart` `recreateRefusal` | Server sends `device_assigned` and `device_on_tank`. Others fall to generic text. | New code → "The server will not give this device a new number." | Clear text for all cases. | Needs server code list. | Add text when server adds codes. Low priority. |
| A3 | `configure_problem` not read | `auth_repository.dart` | `configurable` and `configure_message` already cover it. | None today. | Explicit code. | Redundant. | Optional. |
| A4 | Restart `0x30` still sent | `rx_profile.dart` (`restartRxReceiver`) | Firmware 30-12 removed it. | App restart → refused. | App matches firmware. | Depends on F3. | Wait for F3, or switch to server cmd 48. |
| A5 | Identity write blocked on F2 | `config_link.dart`, `config_frames.dart` | Needs config service. | Give Life stops at write. | Done once F2 ships. | Blocked. | None until F2. |
| A6 | Reset read-back not run on hardware | `device_service_screen.dart` `_clear`; `config_link.dart` clear switch | Logic checked: `$2,not_configured#` = success; check `$0,not_configured#` skips clear. | Reset on blank unit → no error, read-back blank. | Logic right on paper. | Not run. | Bench run (APP-3). |
| A7 | Live tests for production not run | APP-7 (replace, release, reset), APP-10 (write bodies) | No test server with Receiver. | Replace live call not sent. | Catches body mismatch. | Needs S-test and Receiver. | Run after F2 and S-test exist. |

Done (no action): error texts for all production codes (#199, #214, #216); `AQRX-` blank scan (#215); config reply parser covers all 29-12 codes; device-details fields match server.

---

## Product owner decisions

| # | Decision | Options | Pros | Cons | Needed by |
| --- | --- | --- | --- | --- | --- |
| P1 | Which Receiver build ships | 29-12 build; 30-12 source | 29-12: config service, restart. 30-12: `AQRX-` name, newer code. | 29-12: old name. 30-12: missing config service and restart. | F2, F3, A4, A5 |
| P2 | Restart: firmware restores `0x30`, or app uses server cmd 48 | Restore in firmware; app switch | Restore: app unchanged. Switch: no firmware change. | Restore: firmware work. Switch: app work and server path. | A4 |
| P3 | START 600 s age rule | Accept with patch 1; reject | Accept: stale levels blocked. Reject: keeps state-only rule (D4). | Accept: conflicts with D4. Reject: stale data can start pump. | Patch 1 |
| P4 | Assign by serial without Bluetooth check | Accept patch 2; keep check | Accept: faster assign. Keep: device confirmed by Bluetooth. | Accept: unconfirmed device can be assigned. Keep: needs Bluetooth on site. | Patch 2 |

---

## QA

| # | Item | Explanation | Needed |
| --- | --- | --- |
| Q1 | Live production calls not run | Needs test server with a Receiver (SERVER-10). | Server team |
| Q2 | Bench Bluetooth checks not run (APP-3) | Needs Receiver on bench: identity write, reset, `AQRX-` scan, restart. | Hardware and firmware build (P1) |

Emulator results: [EMULATOR_TEST_RESULTS_30-12-2026_main_1f56cd5.md](../../EMULATOR_TEST_RESULTS_30-12-2026_main_1f56cd5.md) (demo mode only).
