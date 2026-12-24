# Open issues: firmware, server and app

What is still open between the app, the firmware and the server, what each side must do, and what the app team can still fix on its own. Source status is against `main` at `c7ac29e` (app code changed by PR #99 since `fe04099`) (PRs #84, #85, #88 and #93 merged; PR #86 added the mismatch reports under `docs/mismatch-reports/`; PR #87 added this document). Firmware and server sources are not in this repo, so their claims are marked **not verified** where they could not be checked here.

## 1. Summary

| ID       | Item                                                                                      | Owner                                                    | App status                                                                                 |
| -------- | ----------------------------------------------------------------------------------------- | -------------------------------------------------------- | ------------------------------------------------------------------------------------------ |
| F-1      | Gateway and FR clear when the two copies hold different identities                        | Firmware                                                 | Open. Gateway answer: recommendation, decision D-5                                         |
| F-2      | FR#2 keeps its numbered name after its own copy is erased                                 | Firmware                                                 | Open. App lists the blank name, so Reset works after a restart                             |
| F-3      | Receiver profile read returns the stored site profile, not the active pump mode and pulse | Firmware                                                 | Open. App warns on save                                                                    |
| F-4      | Input text for the TX, repeater, Gateway and Receiver proofs and checksums                | Firmware                                                 | Answered (firmware answers, part 4). Gateway vector (D-6) and app tests in PR #112         |
| F-5      | Status frame with the true tank level during a pump pattern (optional)                    | Firmware                                                 | Open. App hides the level during a run                                                     |
| F-6      | Confirm code 3 on a settings write means pump running or stop hold                        | Firmware                                                 | Confirm only. App text already says this                                                   |
| F-7      | Confirm the Receiver never sends `mismatch`                                               | Firmware                                                 | Confirm only                                                                               |
| F-8      | Factory record on a Receiver or Gateway FR: set it, or service step                       | Firmware and project                                     | Open. Gateway answer: recommendation, decision D-7                                         |
| F-9      | Send `status` with `src` `none` so the server raises the Gateway clock warning            | Gateway                                                  | Open (firmware), decision D-9                                                              |
| F-10     | Receiver uplink to the server: pump phase, time left, online state                        | Receiver                                                 | Server done, waiting for firmware                                                          |
| G-3      | Gateway command cache keeps ids, not answers: a repeat is ignored                         | Firmware                                                 | Open. App shows "expired" after 60 s                                                       |
| G-7      | Gateway confirms `ADD_SOURCE` and `REMOVE_SOURCE` answers                                 | Firmware                                                 | Confirm. Server uses them in place of `SET_SOURCE`                                         |
| G-8      | Gateway sends `rcv` `null` while its clock is not set                                     | Firmware                                                 | Open. No level to Receivers (F-10); while `rcv` is null, last reading time is arrival time |
| Q-1      | Transmitter session wraps 7 to 0: record identity and reading order                       | Transmitter                                              | Open. Server cannot order readings across a wrap                                           |
| Q-2      | Gateway publishes its UID in upper case on topics                                         | Firmware                                                 | Confirm. Lower case would miss commands                                                    |
| Q-3      | Gateway does not publish `status` retained                                                | Firmware                                                 | Confirm. Stale status can look current                                                     |
| Q-4      | Gateway `FW_UPDATE` checks: signature or URL prefix list                                  | Firmware and project                                     | Open. Server cannot prove the sender                                                       |
| Q-5      | Receiver `status` carries a counter that only rises                                       | Receiver                                                 | Open. Old status can look live after an outage                                             |
| Q-6      | Receiver refuses every profile body it cannot use                                         | Receiver                                                 | Confirm. Server rewrites only the run limit                                                |
| Q-7      | Gateway journal number `j` on a resend                                                    | Firmware                                                 | Low priority. Needed for tests only                                                        |
| R-1, R-2 | Receiver commands over the internet (`cmd`, reply on `cmd/res`)                           | Receiver and server                                      | Open. `PUMP_COMMANDS_ENABLED` stays off                                                    |
| R-7      | Restart (command 48) accepted in the stop hold?                                           | Receiver and project                                     | Decision. App shows "busy, try later"                                                      |
| S-6      | `check-device-serial` roles for staff (audit says allowed)                                | Server                                                   | Live check pending. Staff app calls it                                                     |
| S-7      | Sign-in codes and new-user passwords not arriving by email                                | Mail domain owner                                        | Open, outside app. Customers cannot sign in                                                |
| A-12     | Child user can reach the Ack button (no role check in code)                               | App                                                      | Done (D-11 = no; `alerts_screen.dart` canAck)                                              |
| A-13     | Password change at first sign-in not built                                                | App                                                      | Open. Not needed for customer sign-in (PR #109). D-12 decides the emailed password         |
| A-14     | Unsent success report lost on leave                                                       | App                                                      | Done (PR #112): kept on the phone, resent on next Give Life open                           |
| A-15     | Gateway result code 2 shows "Tank is full"                                                | App                                                      | Done (PR #116): `gatewayResultText`                                                        |
| S-1      | `recreate-device/` accepts a serial-only `previous` for a device that is not configurable | Server                                                   | Done in `Backend.zip`: `PreviousDeviceSerializer` takes `sl_no` only (see section 6)       |
| S-2      | Confirm `can_reset`, `can_recreate` and `recreate_problem` meanings                       | Server                                                   | Confirmed in `Backend.zip`: names and values match the app texts (see section 6)           |
| S-3      | Refuse `share-device` for a Gateway already used by another tank                          | Server and project                                       | Open. Gateway answer: keep sharing with app note, decision D-8                             |
| S-4      | M-07: `apk/create-child-user/`                                                            | Server                                                   | Closed: route removed from `Backend.zip`                                                   |
| S-5      | Replace of a Receiver while its pump runs: 409 `pump_running`                             | Server                                                   | Done on server; app message to check on bench (A-11)                                       |
| PRD-1    | Run limit range in the spec (F-SITE-5)                                                    | Product owner                                            | Open: spec says 5–120 min; in use 5–60                                                     |
| A-1      | Re-issue passes the old serial                                                            | App                                                      | Done: serial sent as `previous` (`{sl_no}`)                                                |
| A-10     | Gateway clock warning: keep the device-row warning, close APP-2                           | App                                                      | Decision                                                                                   |
| A-11     | Check replace shows the server 409 `pump_running` message                                 | App, bench                                               | Open                                                                                       |
| A-2      | Settings save sends profile-read values                                                   | Run limit fixed (PR #112, checksum PR #115), root in F-3 | Warning only                                                                               |
| A-3      | Mismatch text for callers other than Give Life                                            | App                                                      | Done                                                                                       |
| A-4      | Level hidden during any pump run                                                          | App decision, real fix in F-5                            | Open                                                                                       |
| A-5      | Vector tests for the proofs and checksums                                                 | Done (PR #112)                                           | Done                                                                                       |
| A-6      | Manual device checks for PRs #84 and #85                                                  | App team                                                 | Not run                                                                                    |

## 2. Firmware needs

**F-1. Gateway and FR clear, two different identities** (Gateway G-1, case 3)
- Now: the Gateway ESP32 copy holds identity A and the FR copy holds B. A `$2` clear for either number returns `wrong_device`. The app shows "The device holds inconsistent data ... tell the support team" (`lib/ble/config_link.dart`, `clearIdentity`).
- Needed: a clear that works whatever the two chips hold, or a defined way to pick which copy to keep.
- Files: `gw_prodcfg.c` (clear path, about lines 184-205).

**F-2. FR#2 name after its own copy is erased** (repeater C-8)
- Now: after a mismatch clear, FR#2 is blank but still advertises `SILRP0001` until it restarts. Its back chip still holds the identity.
- Needed: restart FR#2 when it erases its own copy, or advertise the blank name `SILRP` straight away.
- Files: `fr2_prodcfg.c` (`clear_after_query`, and the `not_configured` answer that no longer restarts since 22-12), `fr2_app.c` (name set only at start-up).

**F-3. Receiver profile read returns the stored profile** (APK C-5, APP N2 area)
- Now: a settings write is stored apart from the site profile. The profile read (characteristic 0004) still returns the old mode and pulse. The app then shows old values, and a later save can switch an option back off.
- Needed: the profile read returns the active pump mode (start-hold, stop-until-start) and the pulse.
- Files: `app_main.c` (`pumpcfg`, profile read), `aqua_mgmt.h` profile layout (version 1).

**F-4. Input text for the proofs and checksums** (APK C-6, APP P5)
- Now: `test/` has no firmware vector. The app tests have only the standard CRC32C check value (`E3069283`).
- Needed: for each device, the input text that produces the proof and the 12-field checksum: TX `AEAF391818994B95904F1FC4` / `F45C8050`, repeater `F72AF80DB33F0C86C0C81C7C` / `625193D9`, Gateway `568CAFD07809C956123029A0` / `39B1D7C1`, Receiver `1A1D325720EA6ABFBF42DE65` / `8733E157`.
- Without the input text, the app cannot assert these in tests.

**F-5. Level during a pump pattern** (APP N4, optional)
- Now: the status frame gives the relay outputs after the pump pattern is applied (`app_main.c`, `publish_status`). The app derives the level from relays (`lib/ble/rx_frames.dart`, `RxStatus.level`), so it is wrong during a pattern.
- Needed (optional): a new status frame version with the true tank level. Then the app can show the level during a run.

**F-6. Code 3 on a settings write** (APP N2)
- Confirm: BUSY on a settings write means the pump is not idle, including stop hold. App text: "The Receiver is busy: the pump is running or in stop hold. Try again shortly." (`lib/core/result_texts.dart`).

**F-7. `mismatch` from the Receiver** (APP section 2)
- Confirm: the Receiver never sends `mismatch`. The app handles every Receiver reply listed in the report.

**F-8. Factory record** (APP RX-27, Gateway P-1)
- Now: a Receiver whose `$0` is not configured and `$1` is already_configured, even after a clear, cannot take a new identity. A Gateway FR with a factory record can never be set. The app stops with "tell the support team" (`lib/ble/config_link.dart`, `already_configured` branch).
- Needed: a decision on whether the record can be cleared, plus a service step for units already in the field. This is also the project decision on the Gateway FR store.

## 3. Server needs

**S-1. Re-issue with a serial-only `previous`** (APK C-2)
- Now: `recreate-device/` takes `previous` with `sl_no` only (`apps/apk/views/apk/production/device.py`, line 440). A device that is not configurable needs no secret, enc_uid or proof.
- Done on the server: serial-only `previous` is accepted, a replaced device is refused, and a repeated call is safe. App change still needed: send `previous: {sl_no}` (A-1).

**S-2. Refusal fields** (APK C-1)
- Now: the app says a device on a customer or dealer cannot be reset or get a new number, and a device on a tank must be removed from it first (`lib/ble/device_activation.dart` 190-192, `lib/features/devices/device_service_screen.dart` 156-159). The server source (`Backend12.zip`) was not checked here.
- Done: confirmed in `Backend.zip`. `device-details/` returns `can_reset`, `can_recreate` and `recreate_problem` (`device_assigned`, `device_on_tank`). The app texts match.

**S-3. Shared Gateway** (Gateway P-3)
- Now: `share-device` (`docs/API.md` line 551) allows a Gateway to be used by a second tank. The app offers it (`lib/data/customers.dart` 204-218). The Gateway's local link goes to one Receiver, so the second tank may not work.
- Needed: a decision. Either the server refuses a Gateway already used by another tank, or the firmware supports sharing.

## 4. App work

**Done (merged)**
- START not disabled for stop hold or a full tank (PR #84).
- Level hidden while the pump is switched (PR #84).
- Restart busy text covers stop hold; settings busy text says pump running or stop hold (PRs #84, #85).
- Mismatched device cleared with the server identity on Reset (PR #84). `wrong_device` after a mismatch raises the mismatch error (PR #85).
- Reset lists the blank name of the type; such a unit is cleared only when it reports a mismatch (PR #85).
- Give Life stays on screen while the success report is pending (PR #85).
- Give Life: a mismatch says "Use Reset Device with the serial number on the label" (PR #85).
- Refusal texts say "belongs to a customer or dealer" and "remove it from the tank first" (PR #85).
- A 404 with code `device_reset` stops the change (PR #84).
- History keeps one point per time (PR #84).
- The mismatch text for other callers no longer says the device cannot be cleared (PR #88).
- Gateway checksum tests, and the shared-Gateway note on the site screen (PR #93).
- Receiver settings show a note when the values come from the stored profile, and the send dialog says so (PRs #84, #85).

**Done, or blocked by the server**
- **A-3.** Done (PR #88): the `DeviceMismatch` text no longer says the device cannot be cleared.
- **A-1, done.** Re-issue passes the old serial as `previous: {sl_no}` (`lib/features/devices/device_service_screen.dart`, `give_life_screen.dart`, `lib/data/auth_repository.dart`).

**Open, decision needed in the app**
- **A-4.** Level hidden during any run (`lib/features/ble/rx_control_screen.dart` about line 167). Options: keep it hidden (safe), or show it when not stopping and wait for F-5.
- **A-2.** Settings save sends profile-read values (`lib/features/customers/receiver_config_screen.dart`). The send dialog warns. A full fix needs F-3. Decide whether the dialog is enough until then.

**Blocked**
- **A-5.** Done (PR #112): checksums for TX, repeater and Receiver.

**Not run**
- **A-6.** Manual checks listed in PRs #84 and #85: Receiver START during stop hold, restart busy text, Reset with a mismatched repeater, Give Life report pending. Run on a Receiver and a production phone.

## 5. Decisions needed

| #    | Decision                                                                                    | Who                    |
| ---- | ------------------------------------------------------------------------------------------- | ---------------------- |
| D-1  | Factory record: can a Receiver or Gateway FR be set, and is a service step acceptable (F-8) | Project, firmware team |
| D-2  | Shared Gateway: server refuses, or firmware supports it (S-3)                               | Project, server team   |
| D-3  | Is the level hidden during a run acceptable until F-5 (A-4)                                 | Project, app team      |
| D-4  | Is the send dialog enough until F-3 (A-2)                                                   | Project, app team      |
| D-11 | Family member acknowledges alerts (A-12)                                                    | Project, product owner |
| D-12 | New owner or family member changes the emailed password at first sign-in (A-13)             | Project, product owner |

## 6. Gateway answers (24-12-2026)
Source: `GATEWAY ANSWERS TO OPEN_ISSUES 24-12-2026.md` (Desktop), from the Gateway source of 22-12-2026 and the Backend12 source. Nothing run on a board.

- **F-1 (Gateway, two identities).** Now: ESP32 holds A, FR holds B. Clear for A returns `wrong_device`; clear for B is refused at once. Recommendation: on a matching clear the ESP32 erases its own copy and reports `cleared`. Two Resets (A, then B) return the Gateway to blank. No new frame, no app change. Needs decision D-5.
- **F-4 (Gateway vector).** Test vector in the Gateway firmware test `gw_test_idcfg.c`, section 8. The secret is made up (bytes `01` to `20`). Proof input `40000001,202611GW00000001,SILGW0001,1794421800,1952274599,1` gives proof `568CAFD07809C956123029A0`. Checksums: 12-field `39B1D7C1` (180 characters), 11-field `03247B67` (155 characters). The app can use these in tests (A-5), but the proof is computed by the server, so the test covers the checksum only. TX, repeater and Receiver vectors still come from their teams.
- **F-8 (Gateway FR factory record).** Gateway FR store is older than FR#1 of 22-12 and refuses a set when a factory record (AFID) exists and no configuration record exists (`fr1_config_store.c`, `test_afid_refuses_set`). Whether production chips carry a record: not known; FR team and production must answer. Recommendation: bring the store in line with FR#1 of 22-12. Needs decision D-7.
- **S-3 (shared Gateway).** The Gateway's local Wi-Fi link goes to one Receiver; the internet path serves all tanks. Recommendation: keep sharing allowed, and a second tank gets no readings from the Gateway yet (F-10). Its note in the app is stale. App work once decided (D-8).
- **S-1, S-2.** Checked in `Backend.zip` (24-12-2026, source only): the serial-only `previous` is accepted, and the refusal fields match the app texts. The Gateway server document cited is not in the repo.
- **Not Gateway:** F-2 (repeater team); F-3, F-5, F-6, F-7 (Receiver team).

New decisions:

| #   | Decision                                                                         | Who                    |
| --- | -------------------------------------------------------------------------------- | ---------------------- |
| D-5 | F-1: allow ESP32 to erase its own copy on a matching clear (two Resets to blank) | Project, firmware team |
| D-6 | F-4: use the Gateway test vector in app tests (checksum only)                    | App team               |
| D-7 | F-8: bring the Gateway FR store in line with FR#1 of 22-12                       | Project, firmware team |
| D-8 | S-3: keep sharing, app note for the second tank                                  | Project, app team      |

## 7. Not verified

- Firmware sources are not in this repo. `Backend.zip` (24-12-2026) was read from a scratch copy and is not kept here. Firmware and server claims come from the reports in `docs/mismatch-reports/` and from `Backend.zip`.
- No device tests were run.
- Source line numbers are against `c7ac29e`. Re-check them after the next change.

Related: `docs/mismatch-reports/` (the three reports this document comes from), `docs/BACKEND_MISMATCHES.md`, `docs/API.md`.
