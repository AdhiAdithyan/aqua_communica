# App pending items: detail, examples, options (31-12-2026)

Status: app `main` `4fbc4ad` (PRs #227 and #228 merged). Summary list: [integration-30-12-2026/APP_PENDING_30-12-2026.md](integration-30-12-2026/APP_PENDING_30-12-2026.md). Older per-item notes: [APP.md](APP.md).

**Source gap.** The explanations for items A-1 to A-11 are in `APP_DEVELOPER_RESULT_31-12-2026.md` and `APP_DEVELOPER_REPLY_31-12-2026.md`. Neither file is in the repo or on the Desktop. Each item below therefore gives:

- the matching repo evidence, where one exists;
- an example or a "Not in repo" note, where it does not;
- options with pros and cons, derived from the repo where possible. Options marked *proposed* are not in any repo document.

Do not treat a "Not in repo" example as confirmed. Check it against the 31-12 files first.

Note on naming: the repo's `APP.md` uses its own A-numbers (A1 to A12, A-12 to A-17 and so on). Those are not the same items as the 31-12 A-1 to A-11 list. This document uses the 31-12 numbers.

---

## Quick index

Updated 31-12-2026 after PRs #230 (app fixes), #231 (docs A-8) and #232 (Receiver Wi-Fi, A-11). The per-item sections below are the analysis from before the fixes: read this index for the current state.

| #    | Priority | Item                                                               | Status                                              | Still to do                                                                 |
| ---- | -------- | ------------------------------------------------------------------ | --------------------------------------------------- | --------------------------------------------------------------------------- |
| A-1  | High     | Assign and Replace on a site always stop with the real server      | Done, PR #230 (`SiteDeviceLink`)                    | Test on a real unit                                                         |
| A-2  | High     | Dead or lost unit cannot be released or reset                      | Done, PR #230 (server option B, live)               | Test on a real unit                                                         |
| A-3  | Medium   | `device_not_cleared` text does not mention dead or lost units      | Done, PR #230                                       | None                                                                        |
| A-4  | Medium   | START can be blocked by a wrong phone clock                        | Done, PR #230 (server `ageS`)                       | None                                                                        |
| A-5  | Medium   | A switched-off site looks normal                                   | Done, PR #230 (`"active": false`)                   | None                                                                        |
| A-6  | Medium   | No warning when tank is full and water still flows (`fullFlow`)    | Done, PR #230                                       | None; source is `GET /sites/<id>/level`                                     |
| A-7  | Low      | 503 `pump_control_disabled` and `ble_signing_disabled` are retried | Done, PR #230                                       | None                                                                        |
| A-8  | Low      | Old text about family email and one-step transfer                  | Done, PR #231 (docs)                                | None                                                                        |
| A-9  | Medium   | Running pump is hidden when tank reading is old                    | Done, PR #230                                       | None                                                                        |
| A-10 | Low      | "Receiver state" shows the tank level state                        | Done, PR #230 (row renamed "Level data")            | None                                                                        |
| A-11 | Medium   | Wi-Fi settings over Bluetooth are missing                          | Receiver done, PR #232                              | Gateway Wi-Fi (`AQGW`, 843c1007); hardware test; firmware frame size (178 or 64 bytes) |
| A-12 | Medium   | Gateway retry: fixed for a failed store, not a power cut           | Done (#227, and PR #230)                            | None                                                                        |
| A-13 | Low      | Unknown warnings are shown                                         | Closed: no change needed                            | None                                                                        |
| A-14 | Low      | `AQRX-` Receiver refused as old firmware                           | Done (#227); see A-15                               | None                                                                        |
| A-15 | High     | One old Receiver nearby stops set-up of every good Receiver        | Done, PR #230                                       | None                                                                        |
| A-16 | Medium   | After Reset Device, the app offers the ended number again          | Done, PR #230                                       | None                                                                        |

Not on the list, still open: real-device tests of assign, replace, Receiver set-up and reset; live server tests (Wi-Fi returns 503 `ble_signing_disabled` until the server Bluetooth key is set; the 8 live tests need `LIVE_TOKEN`); one run with the real `aqua_kit` instead of the stand-in for `aqua_codec`.

---

## A-1. Assign and Replace on a site always stop with the real server (High)

**Repo evidence.** `docs/team/APP.md` item APP-D1 (CD7): "the device link is a stub in the live build" (`lib/data/providers.dart`, about lines 80–84). The Bluetooth confirmation before assignment is required (P4 decision, `APP_PENDING_30-12-2026.md`). The stub would stop the flow before the server call completes.

**Example.** A technician assigns a Receiver to a customer site with the real server. The app asks for the Bluetooth confirmation. The live build has no real device link, so the step stops and the user sees a generic failure. Nothing is assigned.

**Likely cause (to confirm against the 31-12 file):** the device link stub in the live build, not the server.

| Option                                                                   | Pros                                  | Cons                                        |
| ------------------------------------------------------------------------ | ------------------------------------- | ------------------------------------------- |
| Connect the real device link in the live build (APP-D1, after CD7 = yes) | Assign and Replace work on real units | Needs the Bluetooth link tested on hardware |
| Skip the Bluetooth confirmation for assignment (P4, rejected 30-12)      | Simple, no hardware needed            | Rejected: a wrong unit could be assigned    |

**Check.** Live assign and replace against the test server with a Receiver (blocked by SERVER-10).

---

## A-2. Dead or lost unit cannot be released or reset (High)

**Repo evidence.** `docs/team/SERVER.md` (lines 52–53), `config-close` (line 158), `SERVER_TEAM_ANSWERS_30-12-2026.md` (lines 58–71). The server accepts `old_unit: "released"` only after the user confirms the unit is dead or lost. `cleared: false` alone is refused with 409.

**Example.** A unit was never cleared and still advertises `SILRX0004`. It cannot be reached over Bluetooth. The technician taps Reset. The app cannot send a clear, and it does not offer the confirmation that releases the unit, so the technician has no way forward.

| Option                                                                                                                                               | Pros                      | Cons                                                              |
| ---------------------------------------------------------------------------------------------------------------------------------------------------- | ------------------------- | ----------------------------------------------------------------- |
| A. Allow reset of any unit (current server behaviour)                                                                                                | Technician is never stuck | A dead number is still advertised; the number can never be reused |
| B. Refuse reset unless the unit was cleared, or the technician confirms it is dead or lost (`old_unit: "released"`) (**recommended** in `SERVER.md`) | Prevents orphan numbers   | Technician must confirm; needs the confirmation screen            |
| C. *Proposed:* show the confirmation only when the clear fails                                                                                       | Normal path unchanged     | Two code paths to test                                            |

**App work.** Show the dead-or-lost confirmation when the clear cannot reach the unit, then send `old_unit: "released"`. Test: `release-device/` returns 200 on the test server (`APP.md`, APP-G).

**Check.** Live test with a dead unit (blocked by SERVER-10).

---

## A-3. `device_not_cleared` text does not mention dead or lost units (Medium)

**Repo evidence.** `docs/API.md` and `SERVER_TEAM_ANSWERS_30-12-2026.md` name the error code. The exact user text is in the app, not in these docs.

**Example.** Reset is refused with `device_not_cleared`. The text says the unit must be cleared first. A technician whose unit is dead or lost has no clear to run, so the text gives no next step.

| Option                                                            | Pros                   | Cons                                                |
| ----------------------------------------------------------------- | ---------------------- | --------------------------------------------------- |
| Add "If the unit is dead or lost, confirm it on the next screen." | Points to the A-2 path | Text is longer                                      |
| Keep the text; A-2 handles dead units                             | No text change         | Technician still sees the clear-first wording first |

**Check.** Widget test: the text on `device_not_cleared` names the dead-or-lost path.

---

## A-4. START can be blocked by a wrong phone clock (Medium)

**Repo evidence.**
- `docs/FLOWCHARTS.md` line 33: the phone clock must be automatic on Android.
- `docs/API.md` line 434: error 11 (BAD_SETTINGS) means "command expired, or the device clock is not set".
- `docs/user-guides/ACCOUNT_HOLDER.md` line 36: START is unavailable when data is old.
- `lib/data/level_rules.dart`, `LevelView._tooOldToStart`: 600 s age rule (P3, accepted 30-12).

**Example.** The phone clock is 20 minutes slow. The app compares the level reading's time with the phone clock. The reading looks old, so START is blocked with "data is old", although the tank data is fresh.

| Option                                                                           | Pros                        | Cons                                       |
| -------------------------------------------------------------------------------- | --------------------------- | ------------------------------------------ |
| Compare the server's own timestamp with the server's clock (server sends an age) | Phone clock does not matter | Server change                              |
| Show a "check your phone clock" message when the age is negative or over a day   | No server change            | Does not fix the block itself              |
| Keep as is; document the automatic-clock requirement                             | No change                   | Technicians with wrong clocks stay blocked |

**Check.** Unit test: a phone clock 20 minutes behind does not block START when the server age is fresh.

---

## A-5. A switched-off site looks normal (Medium)

**Repo evidence.** None found. No document or code names a site-level off switch.

**Example.** Not in repo. Expected: a site the owner has switched off shows the same as a running site.

| Option                                            | Pros        | Cons                                            |
| ------------------------------------------------- | ----------- | ----------------------------------------------- |
| Show an "off" badge on the site and disable Start | Clear state | Needs the server's off flag (confirm it exists) |
| Keep as is                                        | No work     | Users read a stopped site as healthy            |

**Check.** Confirm with the 31-12 file what "switched off" means on the server.

---

## A-6. No warning when the tank is full and water still flows (`fullFlow`) (Medium)

**Repo evidence.** `docs/API.md` line 426: pump result code 2 is "Tank is full". No `fullFlow` name appears in repo code or docs.

**Example.** Not in repo in full. Expected: the tank reads full, but the inlet keeps running, so water overflows and the app shows nothing.

| Option                                                                     | Pros                        | Cons                                           |
| -------------------------------------------------------------------------- | --------------------------- | ---------------------------------------------- |
| Show a warning when the level is full and the inlet flow is still reported | Alerts the user to overflow | Needs a flow reading from the server or device |
| Use the existing "Tank is full" result (code 2) only                       | No new data                 | Does not cover flow with no pump run           |

**Check.** Confirm with the 31-12 file where `fullFlow` comes from.

---

## A-9. Running pump is hidden when the tank reading is old (Medium)

**Repo evidence.** `docs/user-guides/ACCOUNT_HOLDER.md` line 36: START is not available when the data is old. `level_rules.dart` 600 s rule.

**Example.** Expected, not confirmed in code: the pump is running. The tank reading is 12 minutes old. The pump card hides the running state, so the user sees "no data" and no Stop button.

| Option                                                                 | Pros                         | Cons                                         |
| ---------------------------------------------------------------------- | ---------------------------- | -------------------------------------------- |
| Always show a running pump, with the data age, and keep Stop available | User can stop a running pump | Card shows more while data is old            |
| Keep hiding when data is old                                           | Simpler screen               | Running pump cannot be stopped from the card |

**Check.** Widget test: a running pump with an old reading shows Stop.

---

## A-11. Wi-Fi settings over Bluetooth are missing (Medium)

**Repo evidence.**
- `docs/team/integration-30-12-2026/TESTING_PLAN_30-12-2026.md` line 67: "Write Wi-Fi to Receiver over Bluetooth (0x11)".
- `APP_PENDING_30-12-2026.md` item 2: blocked by FIRMWARE-3, the `0x11` frame spec not received.
- Gateway phone status: `APP_FIXES` note says the Wi-Fi screen needs the Gateway's UID status.

**Example.** A technician needs to put a Receiver on the customer's Wi-Fi. The app has no screen for it, so the Receiver stays offline.

| Option                                                                  | Pros                     | Cons                                                |
| ----------------------------------------------------------------------- | ------------------------ | --------------------------------------------------- |
| Build the Wi-Fi screen after the `0x11` frame spec arrives (FIRMWARE-3) | Matches firmware exactly | Blocked until firmware sends the spec               |
| Build it now on the frame layout of `0x10` and test with a bench unit   | Early progress           | Risk of a wrong frame; not allowed without the spec |

**Check.** Bench write of `0x11`, then read back the network status.

---

## A-7. 503 `pump_control_disabled` and `ble_signing_disabled` are retried (Low)

**Repo evidence.** `lib/core/api_error.dart` and `lib/data/pump_controller.dart` handle `pump_control_disabled`. `docs/API.md` and `COMMAND_MATRIX.md` document `ble_signing_disabled`. The retry path for 503 is in the HTTP retry layer (`RetryInterceptor`, weak-signal rules in CLAUDE.md): 503 is retried, which is wrong for these two codes.

**Example.** The server has pump control switched off (`pump_control_disabled`, 503). The HTTP retry layer retries a 503 on a pump command (1 s, then 3 s, Idempotency-Key request). The user waits about 4 s, then sees the error. The wait gives nothing.

| Option                                              | Pros              | Cons                     |
| --------------------------------------------------- | ----------------- | ------------------------ |
| Do not retry these two codes; show the text at once | Immediate message | Must match codes exactly |
| Keep retrying                                       | No change         | Waits without a result   |

**Check.** Unit test: a 503 with `pump_control_disabled` is not retried.

---

## A-8. Old text about family email and one-step transfer (Low)

**Repo evidence.** `CLAUDE.md` (Permissions): parent_user transfers ownership with a request and a confirmation step (`transfer-ownership/request`, `/confirm`). `docs/API.md` lists the older one-step routes. The exact old text is in the app, not in these docs.

**Example.** Not in repo in full. Expected: a family-member screen tells the user the email sends a password, and the transfer dialog describes a single step.

| Option                                       | Pros                  | Cons                                        |
| -------------------------------------------- | --------------------- | ------------------------------------------- |
| Update the text to the OTP and two-step flow | Matches the live flow | Needs the exact strings from the 31-12 file |

**Check.** Grep the app for the old wording; no match after the change.

---

## A-10. "Receiver state" shows the tank level state (Low)

**Repo evidence.** `lib/features/tank/tank_detail_screen.dart` uses the label "Receiver state". `docs/team/integration-30-12-2026/COMMAND_MATRIX.md` lists a Receiver state reply (`C-4` and related rows). Check the field name against it before changing the label.

**Example.** The Receiver is online and the pump is stopped. The "Receiver state" line shows "Tank low", which is the tank level, not the Receiver's state.

| Option                                                              | Pros                      | Cons                                           |
| ------------------------------------------------------------------- | ------------------------- | ---------------------------------------------- |
| Show the Receiver's own state (online, pump state) under that label | Label matches the content | Needs the Receiver state field from the server |
| Rename the label to "Tank state"                                    | No data change            | Label change in the wireframes                 |

**Check.** Widget test: the label content matches the field name.

---

## A-13. Unknown warnings are shown (Low): no change

**Repo evidence.** `lib/data/models.dart` (`warningText`) and `lib/features/tank/tank_detail_screen.dart` (line 351): any `warningText` from the server is shown. No fixed list. `API.md` line 373 shows a `warningText` example (`CLOCK_NOT_SYNCED`).

**Decision.** No change needed.

---

## Open decisions to record

Updated 31-12-2026.

| #    | Decision           | Options                                   | Status                                                    |
| ---- | ------------------ | ----------------------------------------- | --------------------------------------------------------- |
| A-2  | Dead or lost reset | A, B (recommended), C                     | Done: option B is live on the server; app in PR #230      |
| A-1  | Live device link   | Connect now, or after CD7                 | Done: connected now (PR #230)                             |
| A-6  | `fullFlow` source  | Firmware flow reading, or existing code 2 | Done: `GET /sites/<id>/level` (server answer, PR #230)    |
| A-11 | Wi-Fi screen       | Wait for FIRMWARE-3, or build on `0x10`   | Done: Receiver screen built on `ble-wifi` (PR #232); Gateway open |
