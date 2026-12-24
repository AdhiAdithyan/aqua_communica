# AQUA COMMUNICA: developer handoff

**Date:** 2026-12-23 (checked 2026-12-24)
**For:** the app developer (Flutter, Android and iOS) and the server team
**App:** `aqua_communica`, branch `main` at `c7ac29e` (PR #100 merged; app code changed by PR #99 since `fe04099`)
**Server:** `Backend.zip` (file time 2026-12-23 15:42)
**Task source:** `APP DEVELOPER TASKS 23-12-2026.md` (server team to app developer)

This document says what is done, what is still open, and what must be checked on hardware. Read it with `docs/BACKEND_MISMATCHES.md` (full server-to-app comparison) and `docs/API.md` (every call the app makes).

---

## 1. Summary

| Area                           | Status                                                                                      |
| ------------------------------ | ------------------------------------------------------------------------------------------- |
| Task file A-1 to A-7           | Done in the app, merged to `main`                                                           |
| Server mismatches M-01 to M-06 | Closed                                                                                      |
| Server mismatch M-07           | Closed: `apk/create-child-user/` removed from the server source (`Backend.zip`, 24-12-2026) |
| Hardware checks                | Not done (see section 4)                                                                    |
| Product decision F-SITE-5      | Open: spec says 5–120 min, server and app use 5–60                                          |

Test status on `main`: `flutter analyze` clean, `flutter test` passes (450 tests, 8 skipped). Server tests were not run (the server venv does not run in the review sandbox).

---

## 2. Task file items (A-1 to A-7)

| No  | Task                                       | App change                                                                                                                    | PR  |
| --- | ------------------------------------------ | ----------------------------------------------------------------------------------------------------------------------------- | --- |
| A-1 | Run-limit write shows a false failure      | Result 0 is success. No read-back compare. `RxProfileMismatch` removed. Test fake keeps old limit until restart.              | #76 |
| A-2 | No restart step                            | `restartRxReceiver` (command 48, signed by server). "Restart receiver now" with confirmation. Reconnect after the link drops. | #76 |
| A-3 | Result texts for codes 3, 11, 12, 13       | `resultText(code, cmd:)`. Code 3 depends on the command. Codes 12 and 13 have text. `docs/API.md` table.                      | #77 |
| A-4 | Read `can_recreate` and `recreate_problem` | `RegisteredDevice.canRecreate`, `recreateRefusal`. Give Life stops before clearing the device.                                | #78 |
| A-5 | Show `warningText` on the device card      | `DeviceInfo.warningText` read from `GET /devices/<uid>`. Shown on the tank screen device row.                                 | #78 |
| A-6 | New server error codes                     | `ApiError.fromDio` maps the 7 codes to the A-6 texts. Other codes keep the server message.                                    | #79 |
| A-7 | Stale lines in the mismatch reports        | S-2, S-3, S-4 set to "server done, waiting for firmware" in `docs/MISMATCH_REPORT.md`.                                        | #80 |

Earlier related PRs: #70 (M-01 run limit 5–60), #74 (write run limit over BLE), #71 (mismatch document), #72, #73 and #75 (M-03, M-04 and M-06 fixes).

---

## 3. Open items

### 3.1 App

| ID    | Item                                                            | Detail                                                                                             | Action                                      |
| ----- | --------------------------------------------------------------- | -------------------------------------------------------------------------------------------------- | ------------------------------------------- |
| APP-1 | Run limit, restart and reconnect not checked on a real Receiver | A-1 and A-2 rest on the firmware 1.2.1 description in the task file only.                          | Hardware test (section 4)                   |
| APP-2 | Gateway clock warning not shown from the gateway list           | The app never calls `tank/<pk>/gateway-command/`. That route returns `warning` and `warning_text`. | Decide whether the app needs this list      |
| APP-3 | Give Life refusal path not tested                               | A-4 refusal (on a site, on a tank) needs a Bluetooth link. Only model tests exist.                 | Hardware test (section 4)                   |
| APP-4 | Documentation cosmetic                                          | `docs/MISMATCH_REPORT.md` header now names `main` at `c7ac29e`.                                    | Done: header now names `c7ac29e`            |
| APP-6 | Child user can reach the Ack button (A-12)                      | Child users see Home only, but the Ack button has no role check.                                   | Done: D-11 = no; Ack hidden for child users |
| APP-7 | Password change at first sign-in not built (A-13)               | Customers sign in with email and OTP only (PR #109). The emailed password still needs D-12.        | Decide D-12                                 |

### 3.2 Server

| ID    | Item                                                             | Detail                                                                                                                                                                    | Action                           |
| ----- | ---------------------------------------------------------------- | ------------------------------------------------------------------------------------------------------------------------------------------------------------------------- | -------------------------------- |
| SRV-1 | M-07: `apk/create-child-user/` still in the server source        | Removed from the server source (no references in `Backend.zip`). The data API `add_family_member` enforces the slot count. App does not call the route.                   | None: done on the server side    |
| SRV-2 | Task file A-5 is wrong about the site `devices` list             | Task file says the site level `devices` list carries `warning` and `warningText`. `site_json` uses `_device_json`, which has neither. Only `GET /devices/<uid>` has them. | Fix the task file or the server  |
| SRV-3 | Gateway command list key style                                   | `tank/<pk>/gateway-command/` uses `warning` and `warning_text` (snake_case). `GET /devices/<uid>` uses `warningText` (camelCase).                                         | Align key style, or document it  |
| SRV-4 | `WAIT_FRESH` not emitted                                         | The app treats `WAIT_FRESH` as a no-data state. The server checks it in `alerts.py` but `level_json` never sends it. Harmless.                                            | Remove the dead check or emit it |
| SRV-5 | Sign-in codes and new-user passwords not arriving by email (S-7) | Mail domain owner fault. The server accepts every message (8 tested on 24-12). Customers cannot sign in.                                                                  | Mail domain owner fixes delivery |
| SRV-6 | `check-device-serial` roles for staff (S-6)                      | 24-12 audit says dealer, executive and dealer_executive may call it. The staff app calls it. Not checked live.                                                            | Live check with a dealer token   |

### 3.3 Product

| ID    | Item                                    | Detail                                                                                | Action                          |
| ----- | --------------------------------------- | ------------------------------------------------------------------------------------- | ------------------------------- |
| PRD-1 | F-SITE-5 pump run limit range           | `docs/SRS.md` F-SITE-5 still says 5–120 min. Server, Receiver and app use 5–60.       | Product owner corrects the spec |
| PRD-2 | Family member ack (D-11)                | Server allows it. The app does not show Alerts to child users.                        | Product owner decides           |
| PRD-3 | Password change at first sign-in (D-12) | Customers no longer type a password (PR #109). The emailed password still needs D-12. | Product owner decides           |

---

### 3.4 Firmware (24-12 audit)

| ID       | Item                                               | Detail                                                                                       | Action                               |
| -------- | -------------------------------------------------- | -------------------------------------------------------------------------------------------- | ------------------------------------ |
| G-3      | Command cache keeps ids, not answers               | `gw_cmdcache` keeps 32 ids. A repeat is ignored; a lost reply ends as "expired" after 60 s.  | Gateway team keeps the answer per id |
| G-7      | `ADD_SOURCE` and `REMOVE_SOURCE` answers           | Server uses them in place of `SET_SOURCE`. Expected answers 0, 2, 13, 12.                    | Gateway team confirms                |
| G-8      | `rcv` is `null` while the Gateway clock is not set | No level sent to Receivers. Last reading time is arrival time.                               | Gateway team fills `rcv`             |
| Q-1      | Transmitter session wraps 7 to 0                   | Server keys records by (transmitter, session, sequence). A wrap can overwrite a newer level. | Transmitter team answers             |
| Q-2      | UID in upper case on topics                        | Server publishes upper case. A lower-case subscriber would miss commands (not tested).       | Gateway team confirms                |
| Q-3      | `status` published retained                        | A stale status can look current.                                                             | Gateway team does not retain         |
| Q-4      | `FW_UPDATE` checks                                 | Server cannot prove the sender.                                                              | Gateway team and project owner       |
| Q-5      | Rising counter in Receiver `status`                | Old status can look live after an outage.                                                    | Receiver team                        |
| Q-6      | Receiver refuses unusable profile bodies           | Server rewrites only the run limit.                                                          | Receiver team confirms               |
| Q-7      | Journal number on a resend                         | Needed for tests only.                                                                       | Gateway team confirms                |
| R-1, R-2 | Receiver commands over the internet                | `PUMP_COMMANDS_ENABLED` off.                                                                 | Receiver and server teams            |
| R-7      | Restart in the stop hold                           | App shows "busy, try later".                                                                 | Decision                             |
| P-1      | Records can be forged                              | CRC is not a signature.                                                                      | Project owner and Gateway team       |
| P-2      | Proof of possession                                | Server trusts the serial number.                                                             | Decision                             |


## 4. Hardware checks (not done)

Run these on a real Receiver before release. Nothing in this list has been tested on hardware.

1. **Run limit write:** change the site run limit (for example 10 to 30 min). Expect "Stored on the receiver". The old limit stays active.
2. **Restart:** tap "Restart receiver now" and confirm. The Bluetooth link drops. Tap Reconnect after a few seconds. The new limit is active (profile read shows it).
3. **Restart during a pump run or stop hold:** expect "The Receiver is busy: the pump is running or in stop hold. Restart when it is idle." The stored limit stays pending.
4. **Power cycle:** power-cycle the Receiver without the restart button. The new limit is active.
5. **Give Life, device on a site or tank:** expect the A-4 refusal text. The device is not cleared.
6. **Gateway clock not set:** the tank screen device row shows the `warningText`.
7. **Receiver not connected to server:** Receiver shows "Not reported", not "Offline".
8. **Pump phase UNKNOWN:** shows "—".

---

## 5. Commands

```
flutter analyze
flutter test
flutter test test/ble_profile_test.dart test/result_texts_test.dart test/a4_a5_test.dart test/a6_error_codes_test.dart
```

Live server tests (read paths only) need a running server:

```
flutter test test/live_server_test.dart --dart-define=LIVE_ORIGIN=http://127.0.0.1:8000 --dart-define=LIVE_TOKEN=<access token>
```

---

## 6. Limits of this review

- Static review of code and the server zip. No request was sent to a live server. No Receiver was used.
- The task file describes Receiver firmware 1.2.1 from source. Not checked against the firmware binary.
- The server tests were not run. Verification of server behaviour is by reading the code.
- Not re-checked in this pass: the N-03 production bodies (`reset-device`, `replace-device`, `device-registration-status`) and the M-items already closed. See `docs/BACKEND_MISMATCHES.md`.

---

## 7. Related documents

| Document                     | Content                                            |
| ---------------------------- | -------------------------------------------------- |
| `docs/BACKEND_MISMATCHES.md` | Server-to-app comparison, M-items and N-items      |
| `docs/MISMATCH_REPORT.md`    | Earlier review: S-items (server) and M-items (app) |
| `docs/API.md`                | Every server call the app makes                    |
| `docs/SRS.md`                | Specification (F-SITE-5 open)                      |
| `docs/TESTING.md`            | Automated tests and manual checklist               |
