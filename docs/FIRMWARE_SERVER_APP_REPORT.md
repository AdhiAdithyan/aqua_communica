# Firmware, server and app report

This report says what the firmware teams (Gateway, repeater FR#2, Receiver, TX) and the server team must provide, and what the app team fixes, once each of those is in place. Each item gives what the app sees now, a worked example, the options with pros and cons, the recommendation, and what the app does in the meantime.

Companion documents:

- [FIRMWARE_SERVER_REQUESTS.md](FIRMWARE_SERVER_REQUESTS.md): the short request per team, for sending.
- [APP_FIXES.md](APP_FIXES.md): the app tracker (done, open, blocked).
- [OPEN_ITEMS_REPORT.md](OPEN_ITEMS_REPORT.md): the full record with evidence and dates.

Basis: app code at `c7ac29e` (unchanged on `main` at `de55015`). Server: `Backend.zip` of 24-12-2026, read from source, not run. Firmware: the teams' own documents; the firmware sources are not in this repository. Where a claim rests on a team's document, the item says so.

## 1. Summary

### 1.1 Requests and status

| ID    | Owner                  | What is needed                                                     | App item it unblocks                 | Status                             |
| ----- | ---------------------- | ------------------------------------------------------------------ | ------------------------------------ | ---------------------------------- |
| F-1   | Gateway                | Clear a Gateway whose two chips hold different identities          | None (shows mismatch text now)       | Open. Decision D-5                 |
| F-2   | Repeater (FR#2)        | Advertise the blank name after its own copy is erased              | Reset relist (works after a restart) | Open                               |
| F-3   | Receiver               | Profile read returns the active pump mode and pulse                | A-2                                  | Open                               |
| F-4   | TX, repeater, Receiver | Input text that produces the test vectors                          | A-5                                  | Open. Gateway vector done (PR #93) |
| F-5   | Receiver               | Optional: true tank level in a status frame during a pump pattern  | A-4                                  | Open                               |
| F-6   | Receiver               | Confirm code 3 on a settings write means busy, including stop hold | None (text done, PR #85)             | Confirm only                       |
| F-7   | Receiver               | Confirm the Receiver never sends `mismatch`                        | None                                 | Confirm only                       |
| F-8   | Gateway FR             | Accept a set when a factory record exists, as FR#1 of 22-12 does   | None (app says tell support)         | Open. Decision D-7                 |
| F-9   | Gateway                | Send `status` with `src` `none` when the Gateway clock is wrong    | A-10 (warning on device row)         | Open. Decision D-9                 |
| F-10  | Receiver               | Uplink to the server: pump phase, time left, online state          | Tank screen shows "Not reported"     | Server done. Firmware open         |
| S-1   | Server                 | `recreate-device/` takes a serial-only `previous`                  | A-1                                  | Done on server. App done (PR #99)  |
| S-2   | Server                 | Confirm `can_reset`, `can_recreate`, `recreate_problem` texts      | Refusal texts                        | Confirmed in `Backend.zip`         |
| S-3   | Server                 | `share-device` for a Gateway already used by another tank          | A-8 (note)                           | Open. Decision D-8                 |
| S-5   | Server                 | Replace of a Receiver while its pump runs: 409 `pump_running`      | A-11                                 | Done on server. Bench check open   |
| PRD-1 | Product owner          | Run limit range in the spec (F-SITE-5)                             | None (code uses 5–60)                | Open. Decision D-10                |

### 1.2 App items and what they wait for

| ID    | App item                                    | Waits for                       | Status                         |
| ----- | ------------------------------------------- | ------------------------------- | ------------------------------ |
| A-1   | Re-issue sends the old serial as `previous` | S-1                             | Done (PR #99)                  |
| A-2   | Settings save sends only changed fields     | F-3, decision D-4               | Open, blocked                  |
| A-4   | Level shown during a run                    | F-5 or decision D-3             | Open, blocked (hidden for now) |
| A-5   | Vector tests for TX, repeater, Receiver     | F-4 input text                  | Open, blocked                  |
| A-7   | Gateway checksum tests                      | None                            | Done (PR #93)                  |
| A-8   | Shared Gateway note                         | None                            | Done (PR #93)                  |
| A-9   | Bench checks for PRs #84 and #85            | A bench Receiver and phone      | Open                           |
| A-10  | Gateway clock warning; close handoff APP-2  | Decision D-9                    | Decision open                  |
| A-11  | Replace shows the server's 409 message      | A bench check                   | Open (source check done)       |
| APP-1 | Bench test: run limit, restart, reconnect   | A bench Receiver                | Open                           |
| APP-3 | Bench test: Give Life refusal paths         | A bench device with server data | Open                           |

## 2. How to read the options

Each item lists options in a table. "Pros" and "Cons" are for the project as a whole, not only for one team. The recommendation is the owning team's where the item says so; otherwise it is this report's. A decision number (D-n) is in [section 6](#6-decisions).

## 3. Firmware requests

### 3.1 Gateway team

#### F-1. Gateway whose two chips hold different identities

**Now.** A Gateway has two chips: the ESP32 (its NVS copy) and the Gateway FR. Each holds an identity. When they differ, the Gateway is in mismatch and cannot be cleared from the app.

**Example.** The ESP32 holds serial `202611GW00000007`. The FR holds `202611GW00000009`.

- Reset with `202611GW00000007`: the app sends `$2,config_clear` with that UID and serial. The ESP32 asks the FR to clear, the FR refuses, and the answer is `wrong_device`. Nothing is erased.
- Reset with `202611GW00000009`: the ESP32 refuses at once with `wrong_device`. Nothing is erased.
- The app shows: "The device holds inconsistent data. Do not switch it off and on: that does not help. Tell the support team."

**Needed.** A clear that works whatever the two chips hold.

| Option                                                                   | How it works                                                                                                     | Pros                                                      | Cons                                                                |
| ------------------------------------------------------------------------ | ---------------------------------------------------------------------------------------------------------------- | --------------------------------------------------------- | ------------------------------------------------------------------- |
| A. Keep as is                                                            | Support handles each unit                                                                                        | No firmware change. No risk to data                       | Each swapped unit needs a visit. Support load                       |
| B. ESP32 erases its own copy on a matching clear (Gateway team's option) | A clear that names the ESP32's serial erases its copy and reports `cleared`, even if the FR holds another serial | No new frame. No app change. Uses the existing clear path | Changes the FR-first order for this mismatch case only. Needs D-5   |
| C. New clear frame that wipes both chips                                 | One command clears both copies, whatever they hold                                                               | One step for the user. Cleanest result                    | New frame in firmware and app. Protocol version change. Longer test |

**Recommendation.** Option B (Gateway team). Two Resets, first serial then the other, return the Gateway to blank.

**App meanwhile.** Shows the mismatch text and tells the user to contact support.

**Where.** `gw_prodcfg.c` lines 184–205 and 294–295 (current clear); 184–192 and 218–237 (query path).

#### F-4 (Gateway). Test vector: given

**Now.** The Gateway vector is in the app tests (`test/ble_config_test.dart`, PR #93). The 12-field checksum `39B1D7C1` and the 11-field checksum `03247B67` are asserted.

**Example.** The 12-field frame is 180 characters and ends `1794458765,568CAFD07809C956123029A0,39B1D7C1#`. The 11-field frame is 155 characters and ends `1794458765,03247B67#`. The vector values are UID `40000001`, serial `202611GW00000001`, name `SILGW0001`, enc_uid `1B9E97AF`. The secret is made up (bytes `01` to `20`), not a device secret.

| Option                                                   | Pros                            | Cons                                                             |
| -------------------------------------------------------- | ------------------------------- | ---------------------------------------------------------------- |
| A. Checksums only (current, decision D-6)                | Real check of the frame builder | The proof is not computed in the app, so a wrong proof is missed |
| B. Compute the proof in the test with the made-up secret | Covers more of the frame        | The test copies a server algorithm. Two copies can drift apart   |

**Recommendation.** Option A. It is in place.

#### F-8. Gateway FR factory record

**Now.** The Gateway FR configuration store is older than FR#1 of 22-12. It refuses a set when a factory record (AFID) exists and no configuration record exists (`fr1_config_store.c`, test `test_afid_refuses_set`). FR#1 of 22-12 does not refuse.

**Example.** A Gateway FR chip carries a factory record from production. The app sends the set. The FR refuses. The app shows: "The device holds a record the app cannot read or clear. Stop here and tell the support team; do not send it again." No app action fixes this unit.

**Not known.** Whether production chips carry a factory record. The FR team and production must answer.

| Option                                                                        | Pros                                                | Cons                                                                |
| ----------------------------------------------------------------------------- | --------------------------------------------------- | ------------------------------------------------------------------- |
| A. Align the Gateway store with FR#1 of 22-12 (Gateway team's recommendation) | Units with a factory record can be set from the app | Firmware change and test. Needs a decision on what the record means |
| B. Keep the refusal; service step per unit                                    | No firmware change. Factory record stays protected  | Each such unit needs a visit                                        |
| C. Accept only a known test record                                            | Keeps protection for real factory records           | Needs a way to tell the records apart. More code                    |

**Recommendation.** Option A. Decisions D-7 and D-1.

#### F-9. Gateway status for the clock warning

**Now.** The server raises the Gateway clock warning only when the Gateway sends `status` with `src` `none`. The Gateway firmware does not send it yet (server team's `MOBILE_APP_FIX_LIST.md`, item APP-5). The app reads `warningText` from `GET /devices/<uid>` and shows it on the tank screen device row, so no warning appears.

**Example.** A Gateway's clock is three hours behind. The server gets no `status` with `src` `none`, so the tank screen shows no warning.

| Option                                                              | Pros                             | Cons                                     |
| ------------------------------------------------------------------- | -------------------------------- | ---------------------------------------- |
| A. Gateway sends `status` with `src` `none` when its clock is wrong | The warning works for real units | Firmware change and test                 |
| B. Server team publishes a test `status` on the broker              | Lets the app be checked now      | Test only. Real units still show nothing |
| C. Drop the clock warning                                           | No firmware change               | The user is not told about a wrong clock |

**Recommendation.** Option A, with B for a first check. Decision D-9.

**App meanwhile.** No change (A-10). The device row shows the warning once the server sends it.

#### S-3 (Gateway side). Shared Gateway facts

**Now.** The Gateway's local Wi-Fi link goes to one Receiver. Tanks that share a Gateway reach the server through the internet path only.

**Example.** Tank A and tank B share Gateway G. Tank A's Receiver gets local readings through G. Tank B's Receiver gets its readings through the server only.

**Options:** see S-3 in [section 4.1](#41-s-3-shared-gateway).

### 3.2 Repeater team (FR#2)

#### F-2. Name after its own copy is erased

**Now.** After a mismatch clear, FR#2 has no copy of its own but still advertises `SILRP0001` until it restarts. Its back chip still holds the identity.

**Example.** Reset clears FR#2's own copy. The phone scans and still sees `SILRP0001`. Reset lists it by the blank name `SILRP` only after a restart.

**Needed.** Restart FR#2 when it erases its own copy, or advertise the blank name `SILRP` straight away.

| Option                                       | Pros                                 | Cons                                         |
| -------------------------------------------- | ------------------------------------ | -------------------------------------------- |
| A. Restart FR#2 after its own copy is erased | Small change. Name follows the start | A short outage of the repeater               |
| B. Advertise the blank name at once          | No restart. Name correct at once     | Name logic changes in `fr2_app.c`. More test |

**Recommendation.** Option A for a first fix; option B later.

**Where.** `fr2_prodcfg.c` (`clear_after_query`; the `not_configured` answer, which no longer restarts since 22-12); `fr2_app.c` (name set only at start-up).

**App meanwhile.** Reset lists the blank name too (PR #85), but only after a restart.

### 3.3 Receiver team

#### F-3. Profile read returns the stored profile

**Now.** A settings write is stored apart from the site profile. The profile read (characteristic 0004) still returns the old pump mode and pulse.

**Example.** The site profile has start-hold on and pulse 5. The user writes pulse 8 with start-hold off. The profile read still returns start-hold on and pulse 5. The app shows the old values. A later save with only a pulse change switches start-hold back on.

**Needed.** The profile read returns the active pump mode (start-hold, stop-until-start) and the pulse.

| Option                                              | Pros                                | Cons                                                  |
| --------------------------------------------------- | ----------------------------------- | ----------------------------------------------------- |
| A. Profile read returns the active values           | The app shows and saves true values | Firmware change in `app_main.c` and profile version 1 |
| B. Keep the stored profile; the app warns (current) | No firmware change                  | The user can save old values; warning only            |

**Recommendation.** Option A. App meanwhile: the settings screen notes the values can be old, and the send dialog says so (PRs #84, #85).

**Where.** `app_main.c` (`pumpcfg`, profile read); `aqua_mgmt.h` (profile version 1 layout).

#### F-4 (Receiver). Test vector

**Needed.** The input text that produces the Receiver proof `1A1D325720EA6ABFBF42DE65` and the 12-field checksum `8733E157`.

| Option                                              | Pros                                            | Cons                                                     |
| --------------------------------------------------- | ----------------------------------------------- | -------------------------------------------------------- |
| A. Team gives the input text                        | Real vector test. Catches drift app to firmware | The team must produce the text                           |
| B. App team rebuilds the input text from the format | No team work                                    | Guesses can be wrong. A passing test would prove nothing |

**Recommendation.** Option A.

#### F-5. True level during a pump pattern (optional)

**Now.** The status frame carries relay outputs after the pump pattern is applied (`app_main.c`, `publish_status`). The app derives the level from them (`lib/ble/rx_frames.dart`), so the level is wrong during a pattern.

**Example.** The tank is at 50 %. The user presses STOP. The Receiver starts the stop hold and forces all four level relays on. The app derives 100 % for the whole hold.

| Option                                          | How it works                                     | Pros                      | Cons                                            |
| ----------------------------------------------- | ------------------------------------------------ | ------------------------- | ----------------------------------------------- |
| A. New status frame version with the true level | Firmware adds a level field                      | Correct level always      | Firmware and app change. Frame version handling |
| B. Hide the level during a run (current, D-3)   | App hides the level while the pump runs or stops | Never shows a wrong value | No level during a run                           |
| C. Estimate from history                        | Uses the last reading before the pump started    | No firmware change        | Estimate can be wrong. Misleading               |

**Recommendation.** Option A for the real fix; option B until then.

#### F-6. Code 3 on a settings write (confirm)

**Confirm.** BUSY on a settings write means the pump is not idle, including stop hold. App text: "The Receiver is busy: the pump is running or in stop hold. Try again shortly." (PR #85).

**Pros of confirming:** the app text is correct. **Cons:** none.

#### F-7. `mismatch` from the Receiver (confirm)

**Confirm.** The Receiver never sends `mismatch`. The app's Receiver handling is then simpler. **Cons:** none. The app handles every Receiver reply listed in `docs/mismatch-reports/`.

#### F-10. Receiver uplink to the server

**Now.** The server reports the Receiver's pump phase and online state only after the Receiver's own status reaches it (`docs/MISMATCH_REPORT.md`, S-3 and S-4, from `Backend.zip` of 23-12). Until then the server returns `online` `false`, `lastSeen` `null` and phase `UNKNOWN`. The server side is done.

**Example.** A Receiver's pump runs. The tank screen shows "Not reported" for the pump phase and "unknown" for online, although the pump runs.

| Option                                                           | Pros                                 | Cons                               |
| ---------------------------------------------------------------- | ------------------------------------ | ---------------------------------- |
| A. Receiver firmware connects and sends its status to the server | The tank screen shows the real state | Firmware change in the uplink path |
| B. Keep "Not reported" until then (current)                      | No change                            | The user sees no state             |

**Recommendation.** Option A. The server is ready.

### 3.4 TX team

#### F-4 (TX). Test vector

**Needed.** The input text that produces the TX proof `AEAF391818994B95904F1FC4` and the 12-field checksum `F45C8050`.

**Pros of the team giving the text:** real vector test, catches drift. **Cons:** the team must produce it. The alternative (rebuilding the text in the app) can give a passing test that proves nothing.

### 3.5 Repeater vector

#### F-4 (repeater). Test vector

**Needed.** The input text that produces the repeater proof `F72AF80DB33F0C86C0C81C7C` and the 12-field checksum `625193D9`. Same options and recommendation as the TX vector (section 3.4).

## 4. Server requests

### 4.1 S-3. Shared Gateway

**Now.** `share-device` (`docs/API.md`, line 551) allows a Gateway to be used by a second tank. The app offers it (`lib/data/customers.dart`, `shareableFor`, about line 208).

**Example.** Tank A already uses Gateway G. A second user shares G to tank B. Both tanks are now on one Gateway; tank B reads through the server only.

| Option                                           | Pros                                      | Cons                                                    |
| ------------------------------------------------ | ----------------------------------------- | ------------------------------------------------------- |
| A. Keep sharing, app shows a note (recommended)  | Users can share. Matches the Gateway team | Tank B has no local link; the user must understand that |
| B. Refuse a Gateway already used by another tank | Simple rule. No second tank on one device | Blocks a valid setup. Support load                      |
| C. Firmware supports sharing properly            | Both tanks get local readings             | Firmware change. Not planned                            |

**Recommendation.** Option A. Decisions D-2 (server) and D-8 (app).

**Server change.** None for option A. For option B: a refusal in the share route and a new message.

### 4.2 S-1. Re-issue with a serial-only `previous`

**Now.** Done. `recreate-device/` takes `previous` with `sl_no` only (`apps/apk/views/apk/production/device.py`, line 440). A replaced device is refused. A repeated call is safe, because `previous` may already be gone.

**Example.** Production taps Re-issue on a Gateway with old serial `OLD2`. The app sends `previous: {"sl_no": "OLD2"}` and the server returns the new device.

**Checked:** source only, in `Backend.zip` of 24-12-2026. Not run against a live server.

**App:** done (PR #99).

### 4.3 S-2. Refusal fields

**Now.** Confirmed. The app's texts for a device on a customer or dealer, and for a device on a tank, match the server's fields (`can_reset`, `can_recreate`, `recreate_problem`). No server change.

**Example.** A device assigned to a site: the app shows that it cannot be reset or given a new number from the app, and that it must be removed from the tank first (`lib/ble/device_activation.dart` 190–192; `lib/features/devices/device_service_screen.dart` 158–159).

### 4.4 S-5. Replace of a Receiver while its pump runs

**Now.** Done on the server. The route refuses with 409 `pump_running` (`apps/data_api/customers.py`, line 308). The app passes the server's message on.

**Example.** The pump runs. The user taps Replace. The server answers 409 `pump_running`. The message text is the server's; the app shows it unchanged.

**Needed:** nothing on the server. A bench check that the message shows (A-11).

### 4.5 PRD-1. Run limit range (product owner)

**Now.** `docs/SRS.md` F-SITE-5 says 5–120 min. The server, the Receiver and the app use 5–60 min. The server's `SettingsInput` accepts `pumpMaxRunMin` 5–60, and the Receiver holds at most 60.

**Example.** The user enters 90 min. The server refuses it, and the app shows the refusal.

| Option                                       | Pros                       | Cons                                                   |
| -------------------------------------------- | -------------------------- | ------------------------------------------------------ |
| A. Keep 5–60; correct the spec (recommended) | No code or firmware change | Spec and product need to agree                         |
| B. Raise the Receiver limit to 120           | Matches the spec           | Firmware, server and app change. Needs a Receiver test |

**Recommendation.** Option A. Decision D-10.

### 4.6 S-4. M-07 closed

**Now.** `apk/create-child-user/` is removed from `Backend.zip` (no references). The data API `add_family` path is the one in use. No action.

## 5. App fixes

### 5.1 Done (merged)

| PR  | Fix                                                                            | Where                                                                                           |
| --- | ------------------------------------------------------------------------------ | ----------------------------------------------------------------------------------------------- |
| #84 | START not disabled for stop hold or a full tank                                | `lib/features/ble/rx_control_screen.dart`                                                       |
| #84 | Level hidden while the pump is switched                                        | `rx_control_screen.dart` (about line 167)                                                       |
| #84 | Mismatched device cleared with the server identity on Reset                    | `lib/ble/config_link.dart` (`clearIdentity`), `lib/features/devices/device_service_screen.dart` |
| #84 | A 404 with code `device_reset` stops the change                                | `lib/features/devices/give_life_screen.dart` (`_heldState`)                                     |
| #84 | History keeps one point per time                                               | `lib/data/providers.dart` (`historyProvider`)                                                   |
| #84 | Receiver settings note when values come from the stored profile                | `lib/features/customers/receiver_config_screen.dart`                                            |
| #85 | `wrong_device` after a mismatch raises the mismatch error                      | `lib/ble/config_link.dart`                                                                      |
| #85 | Reset lists the blank name; cleared only when it reports a mismatch            | `device_service_screen.dart` (`_blankName`)                                                     |
| #85 | Give Life stays on screen while the success report is pending                  | `lib/features/devices/give_life_screen.dart` (`canPop`)                                         |
| #85 | Give Life mismatch says "Use Reset Device with the serial number on the label" | `give_life_screen.dart` (`_readOrMismatch`)                                                     |
| #85 | Refusal texts for a device on a customer or dealer, or on a tank               | `lib/ble/device_activation.dart`, `device_service_screen.dart`                                  |
| #85 | Settings busy text: pump running or stop hold                                  | `lib/core/result_texts.dart`                                                                    |
| #85 | Send dialog says profile values can be older than the last save                | `receiver_config_screen.dart`                                                                   |
| #88 | `DeviceMismatch` text no longer says the device cannot be cleared              | `lib/ble/device_mapping.dart`                                                                   |
| #93 | Gateway checksum tests; shared-Gateway note on the site screen                 | `test/ble_config_test.dart`, `lib/features/customers/site_config_screen.dart`                   |
| #99 | Re-issue sends the old serial as `previous` (`{sl_no}`)                        | `lib/features/devices/device_service_screen.dart`, `lib/data/auth_repository.dart`              |

### 5.2 Open: the app can fix now, or after a bench check

#### A-9. Bench checks for PRs #84 and #85

**Do.** Run on a Receiver and a production phone:

- START during stop hold and at a full tank: the Receiver's answer is shown, not a disabled button.
- Restart during a pump run: "The Receiver is busy: the pump is running or in stop hold. Restart when it is idle."
- Settings write during stop hold: "The Receiver is busy: the pump is running or in stop hold. Try again shortly."
- Reset with a repeater that lost its own copy: it is listed by its blank name and cleared only after its mismatch.
- Give Life with a pending report: Back is blocked until the report is sent.

**Pros:** the only proof for these texts. **Cons:** needs the bench Receiver and time on a production phone.

#### APP-1. Bench test: run limit, restart and reconnect

**Now.** Not run on hardware. The steps come from the server team's `MOBILE_APP_FIX_LIST.md`.

**Example (the steps).**

1. Set the site limit to 30 min and write it. Expect "Stored on the receiver", command `0x10`, result 0.
2. Read the profile again. Expect the old value and byte [1] = 1 (restart needed).
3. Tap "Restart receiver now". Expect result OK, then the link drops, then a reconnect.
4. After the reconnect, read the profile. Expect the new limit 30 and byte [1] = 0.
5. Start a run, then tap restart. Expect the busy text and result 3; no restart.
6. Stop the pump and tap restart at once (stop hold). Expect the busy text and result 3.
7. Write the same limit as the active one. Expect a stored result; byte [1] = 1 (the server raises the generation on every write).
8. Write with the Receiver far away. Expect "No answer ... may have been saved: read the receiver again".

| Option                    | Pros                                  | Cons                  |
| ------------------------- | ------------------------------------- | --------------------- |
| A. Run all eight steps    | Full proof before release             | Takes a bench session |
| B. Run steps 1 to 5 first | Covers restart and busy rules quickly | Steps 6 to 8 untested |

**Recommendation.** Run all eight before release. Report any difference from "Expect" to the server team with the screen text and the `AQRA` result bytes.

#### APP-3. Bench test: Give Life refusal paths

**Example.**

- A device assigned to a site shows the refusal and is not cleared.
- A device linked to a tank shows its refusal.
- A free device is cleared and re-issued normally.

| Option                                    | Pros                      | Cons                                          |
| ----------------------------------------- | ------------------------- | --------------------------------------------- |
| A. Run on a bench device with server data | Real refusals, real texts | Needs test devices on the server              |
| B. Model tests only (current)             | Fast, no hardware         | Not enough: the texts are not seen on a phone |

**Recommendation.** Option A.

#### A-11. Replace shows the server's pump message

**Now.** The server answers 409 `pump_running` on a Receiver replace (S-5). A source check (24-12-2026) shows `ApiError` keeps the server's message for display, so no code change is needed. The path has not been checked on the bench.

**Example.** The pump runs. The user taps Replace. The screen should show the server's message. The message in this example is illustrative, not the server's exact text.

| Option                                                          | Pros                  | Cons                   |
| --------------------------------------------------------------- | --------------------- | ---------------------- |
| A. Check on the bench (recommended)                             | Proof, no code        | Needs a bench session  |
| B. If the message is not shown, add a line that shows `message` | Sure to show the text | Only needed if A fails |

**Recommendation.** Check first (in the A-9 bench session).

### 5.3 Open: blocked by another team

#### A-2. Settings save sends profile-read values

**Blocked by:** F-3.

**Example.** See F-3. A save with an unrelated pulse change switches start-hold off, because the profile read returned the old value.

| Option                                           | Pros                                                    | Cons                                                                 |
| ------------------------------------------------ | ------------------------------------------------------- | -------------------------------------------------------------------- |
| A. Keep the send dialog (D-4, current)           | No change. The user sees the values                     | The user may not notice the old values                               |
| B. Send only the fields the user changed         | Untouched fields are not written, so they cannot revert | The app must track changes per field. The write format must allow it |
| C. Block save until the user confirms each value | Forces attention                                        | Slower. Annoying for trained users                                   |

**Recommendation.** Option B if the write format allows it; check the write code first. Option A is the current state.

#### A-4. Level hidden during a run

**Blocked by:** F-5, or decision D-3.

| Option                        | Pros                      | Cons                                                       |
| ----------------------------- | ------------------------- | ---------------------------------------------------------- |
| A. Keep hidden (D-3, current) | Never shows a wrong value | No level during a run                                      |
| B. Show it when not stopping  | Level shown more often    | Wrong during a pattern, the case the hide protects against |

**Recommendation.** Option A until F-5.

#### A-5. Vector tests for TX, repeater and Receiver

**Blocked by:** F-4 (input text).

**Example.** Once the Receiver text is given, `test/ble_config_test.dart` asserts the 12-field checksum `8733E157` for the Receiver frame built from it.

**Options.** Wait for F-4, option A. No other option gives a real test.

#### A-10. Gateway clock warning (decision, handoff APP-2)

**Now.** The app reads `warningText` and shows it on the tank screen device row. The server team recommends not adding a `gateway-command` screen, and says handoff item APP-2 can be closed.

| Option                                                              | Pros                           | Cons                                    |
| ------------------------------------------------------------------- | ------------------------------ | --------------------------------------- |
| A. Close APP-2; keep the device-row warning (server recommendation) | No new screen                  | The warning shows only once F-9 is done |
| B. Add a gateway-command screen                                     | Warning shown in another place | Server says it is not needed. More code |

**Recommendation.** Option A. Decision D-9 covers F-9.

## 6. Decisions

| #    | Decision                                   | Options                                  | Recommendation                                  | Who                    |
| ---- | ------------------------------------------ | ---------------------------------------- | ----------------------------------------------- | ---------------------- |
| D-1  | Factory record policy (F-8)                | Set it / service step / mixed            | Set it (Gateway team)                           | Project, firmware team |
| D-2  | Shared Gateway, server (S-3)               | Refuse / firmware supports it            | Keep sharing with a note                        | Project, server team   |
| D-3  | Level during a run (A-4, F-5)              | Hide / show when not stopping            | Hide until F-5                                  | Project, app team      |
| D-4  | Settings send (A-2)                        | Send dialog only / per-field send        | Per-field send, after checking the write format | Project, app team      |
| D-5  | Gateway matching clear (F-1)               | Erase own copy / new frame / keep        | Erase own copy (Gateway team)                   | Project, firmware team |
| D-6  | Gateway checksum in tests (A-7)            | Checksums only / compute proof           | Checksums only (done)                           | App team               |
| D-7  | Gateway FR store (F-8)                     | Align with FR#1 / keep refusal           | Align (Gateway team)                            | Project, firmware team |
| D-8  | Shared Gateway, app note (A-8)             | Keep sharing with note / refuse          | Keep with note                                  | Project, app team      |
| D-9  | Gateway status for the clock warning (F-9) | Firmware sends status / test only / drop | Firmware sends status                           | Project, firmware team |
| D-10 | Run limit range in the spec (PRD-1)        | 5–60 / raise the Receiver limit          | 5–60; correct the spec                          | Product owner          |

## 7. Order of work

1. Bench session: APP-1, APP-3, A-9 and A-11 on one Receiver and one production phone. Report any difference to the server team.
2. Decide D-5, D-7 and D-9 with the Gateway and firmware teams.
3. Firmware: F-1 (per D-5), F-2, F-3, F-5, F-8 (per D-7), F-9, F-10.
4. Send the TX, repeater and Receiver input texts (F-4); then the app writes A-5.
5. Product owner: PRD-1 (D-10).
6. App, once F-3 lands: A-2 (per D-4).
7. Close APP-2 in the handoff (A-10).

## 8. Not verified

- Firmware and server sources are not in this repository. Every firmware statement is the team's own document.
- `GATEWAY CHECK - SERVER SIDE 24-12-2026 (2).md` is not in the Desktop folder. The server claims were checked only in `Backend.zip`.
- The server's `previous` handling (S-1) was read in source; it was not run against a live server.
- The app's use of the 409 `pump_running` message (A-11) was not checked on the bench.
- The examples in this report (serials, times, texts) are illustrative unless a line says it is the source text.
- No device tests were run for this report.
