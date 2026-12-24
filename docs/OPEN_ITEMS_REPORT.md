# Open items report: firmware, server and app

A detailed report on every open item between the app, the firmware and the server. For each item it gives: what happens now, a concrete example, the options, the pros and cons of each option, a recommendation, and what the app does meanwhile. The short lists are in [OPEN_ISSUES.md](OPEN_ISSUES.md), [FIRMWARE_SERVER_REQUESTS.md](FIRMWARE_SERVER_REQUESTS.md) and [APP_FIXES.md](APP_FIXES.md).

**Basis.** App `main` at `c7ac29e` (PR #99 merged; app code changed since `fe04099` by PR #99 only). Server: `Backend.zip` (24-12-2026), read from source. Gateway: the Gateway team's answers of 24-12-2026. Firmware sources are not in this repo. Where a claim comes from another team's document, or was not checked in source, the report says so in [section 9](#9-not-verified).

## How to read this report

- **Now:** the behaviour in the current app, server or firmware code.
- **Example:** a concrete case with real-looking values.
- **Options:** the choices open to the owning team.
- **Pros and cons:** the trade-offs of each option.
- **Recommendation:** where a team gave one, and whose it is.
- **App meanwhile:** what the app does until the item is fixed.

## 1. Summary

### 1.1 Status by item

| ID       | Owner                  | Item                                                                                             | Status on `main` 1ad4b07                                                   | Blocks                                           | Decision |
| -------- | ---------------------- | ------------------------------------------------------------------------------------------------ | -------------------------------------------------------------------------- | ------------------------------------------------ | -------- |
| F-1      | Gateway                | Clear a Gateway whose two chips hold different identities                                        | Open (firmware)                                                            | Reset of such a Gateway                          | D-5      |
| F-2      | Repeater               | FR#2 keeps advertising its numbered name after its own copy is erased                            | Open (firmware)                                                            | Reset of a repeater after a mismatch clear       | none     |
| F-3      | Receiver               | Profile read returns the stored profile, not the active settings                                 | Open (firmware)                                                            | Correct settings on open and save (A-2)          | D-4      |
| F-4      | TX, repeater, Receiver | Answered: TX, repeater and Receiver inputs in the firmware answers, part 4. App tests in PR #112 | Open                                                                       | App vector tests (A-5)                           | none     |
| F-4      | Gateway                | Test vector                                                                                      | Done in app tests (PR #93)                                                 | none                                             | D-6      |
| F-5      | Receiver               | True tank level in a status frame during a pump pattern                                          | Open, optional                                                             | Level display (A-4)                              | D-3      |
| F-6      | Receiver               | Confirm code 3 on a settings write means pump running or stop hold                               | Confirm only                                                               | none                                             | none     |
| F-7      | Receiver               | Confirm the Receiver never sends `mismatch`                                                      | Confirm only                                                               | none                                             | none     |
| F-8      | Gateway FR             | Factory record: refuse or accept a set                                                           | Open (firmware)                                                            | Set-up of such units                             | D-7, D-1 |
| F-9      | Gateway                | Send `status` with `src` `none` so the server can raise the clock warning                        | Open (firmware)                                                            | Clock warning on the tank screen (A-10)          | D-9      |
| F-10     | Receiver               | Uplink to the server: pump phase, time left, online state                                        | Server done, waiting for firmware                                          | "Not reported" and "unknown" on the tank screen  | none     |
| S-1      | Server                 | `recreate-device/` accepts a serial-only `previous`                                              | Done in `Backend.zip`: `PreviousDeviceSerializer` takes `sl_no` only       | Re-issue (A-1): done, PR #99                     | none     |
| S-2      | Server                 | Refusal fields `can_recreate` and `recreate_problem`                                             | Names and values confirmed in `Backend.zip`                                | Texts only                                       | none     |
| S-3      | Server                 | Sharing a Gateway or repeater between tanks                                                      | Server allows it inside one customer                                       | Sharing note (A-8, done)                         | D-8      |
| S-4      | Server                 | M-07: `apk/create-child-user/`                                                                   | Closed: route removed from `Backend.zip`                                   | none                                             | none     |
| S-5      | Server                 | Replace of a Receiver while its pump runs: 409 `pump_running`                                    | Done on server; app shows the server message, not yet checked on the bench | Replace flow (A-11)                              | none     |
| PRD-1    | Product owner          | Run limit range in the spec (F-SITE-5)                                                           | Open: spec still says 5–120 min; in use 5–60                               | Spec only                                        | D-10     |
| APP-1    | App, bench             | Run limit, restart and reconnect on a real Receiver                                              | Open: not run on hardware                                                  | Release of the Receiver settings                 | none     |
| APP-3    | App, bench             | Give Life refusal paths on a real device                                                         | Open: not run on hardware                                                  | Release of Give Life                             | none     |
| A-1      | App                    | Re-issue sends the old serial as `previous`                                                      | Done: PR #99 (`previous: {sl_no}`)                                         | none                                             |          |
| G-3      | Gateway                | Command cache keeps ids, not answers                                                             | Open (firmware)                                                            | Lost replies end as "expired"                    | none     |
| G-7      | Gateway                | `ADD_SOURCE` and `REMOVE_SOURCE` answers                                                         | Confirm only                                                               | Source commands                                  | none     |
| G-8      | Gateway                | `rcv` is `null` while the Gateway clock is not set                                               | Open (firmware)                                                            | Level to Receivers; last reading time            | none     |
| Q-1      | Transmitter            | Session wraps 7 to 0                                                                             | Open (firmware)                                                            | Reading order across a wrap                      | none     |
| Q-2      | Gateway                | UID in upper case on topics                                                                      | Confirm only                                                               | Commands reach the Gateway                       | none     |
| Q-3      | Gateway                | `status` not published retained                                                                  | Confirm only                                                               | Clock warning age                                | none     |
| Q-4      | Gateway                | `FW_UPDATE` checks                                                                               | Open (firmware)                                                            | Update authenticity                              | none     |
| Q-5      | Receiver               | Rising counter in `status`                                                                       | Open (firmware)                                                            | Old status can look live                         | none     |
| Q-6      | Receiver               | Receiver refuses unusable profile bodies                                                         | Confirm only                                                               | Profile writes                                   | none     |
| Q-7      | Gateway                | Journal number on a resend                                                                       | Low priority                                                               | Tests only                                       | none     |
| R-1, R-2 | Receiver               | Commands over the internet                                                                       | Open (firmware)                                                            | `PUMP_COMMANDS_ENABLED` off                      | none     |
| R-7      | Receiver               | Restart in the stop hold                                                                         | Decision                                                                   | Restart text                                     | none     |
| P-1      | Gateway, project       | Records can be forged                                                                            | Decision                                                                   | Record trust                                     | none     |
| P-2      | Firmware, app, project | Proof of possession                                                                              | Decision                                                                   | Device claim by serial                           | none     |
| S-6      | Server                 | `check-device-serial` roles for staff                                                            | Live check pending                                                         | Staff device assign                              | none     |
| S-7      | Mail domain owner      | Sign-in codes and passwords not arriving                                                         | Open, outside app                                                          | Customer sign-in                                 | none     |
| A-12     | App                    | Child user can reach the Ack button                                                              | Done (D-11 = no; `alerts_screen.dart` canAck)                              | Ack for family members                           | D-11     |
| A-13     | App                    | Password change at first sign-in                                                                 | Open (not needed for customer sign-in, PR #109)                            | First sign-in                                    | D-12     |
| A-14     | App                    | Unsent success report lost on leave                                                              | Done (PR #112)                                                             | Kept on the phone, resent on next Give Life open | none     |
| A-15     | App                    | Gateway result code 2 shows "Tank is full"                                                       | Done (PR #116)                                                             | Gateway meaning via gatewayResultText            | none     |

### 1.2 Counts

- Firmware: 8 open items (F-1, F-2, F-3, F-5, F-8, F-9, F-10, and the TX, repeater and Receiver vectors in F-4). 2 confirmations (F-6, F-7).
- 24-12 audit items added to 1.1: G-3, G-7, G-8, Q-1 to Q-7, R-1, R-2, R-7, P-1, P-2, S-6, S-7, A-12, A-13. Details and options: `FIRMWARE_SERVER_APP_REPORT.md`.
- Server: no open code items. S-1, S-2 and S-4 are done or confirmed. S-3 and S-5 need a decision or a bench check.
- App: open code items A-4 (decision D-3) and A-2 (firmware F-3; the run limit part is fixed, PR #112). A-1, A-5, A-7, A-8 and A-14 are done. Bench or decision items: A-9, A-11, APP-1, APP-3, A-10.

## 2. Gateway

### F-1. Gateway with two different identities

**Now.** The Gateway has two chips: the ESP32 (NVS copy) and the Gateway FR. Each holds an identity. If they differ, the Gateway is in mismatch.

**Example.**

- ESP32 holds serial `202611GW00000007`.
- FR holds serial `202611GW00000009`.
- Reset with `202611GW00000007`: the app sends `$2,config_clear` with that UID and serial. The ESP32 asks the FR to clear; the FR refuses. Answer: `wrong_device`. Nothing is erased.
- Reset with `202611GW00000009`: the ESP32 refuses at once with `wrong_device`. Nothing is erased.
- The app shows the mismatch text: "The device holds inconsistent data. Do not switch it off and on: that does not help. Tell the support team."

**Options.**

| Option                                                                           | How it works                                                                                                                                                                                   | Pros                                                      | Cons                                                                                                                                 |
| -------------------------------------------------------------------------------- | ---------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- | --------------------------------------------------------- | ------------------------------------------------------------------------------------------------------------------------------------ |
| A. Keep as is                                                                    | Support team handles each unit                                                                                                                                                                 | No firmware change. No risk to data                       | Each swapped unit needs a visit. Support load                                                                                        |
| B. ESP32 erases its own copy on a matching clear (Gateway team's recommendation) | If the clear names the ESP32's serial, the ESP32 erases its copy and reports `cleared`, even if the FR holds another serial. Two Resets (first serial, then the other) leave the Gateway blank | No new frame. No app change. Uses the existing clear path | Changes the order "FR clears first" for the mismatch case only. Needs decision D-5. The FR's identity is cleared by the second Reset |
| C. New clear frame that wipes both chips                                         | One command clears both copies whatever they hold                                                                                                                                              | One step for the user. Cleanest result                    | New frame in firmware and app. New protocol version. Longer change and test                                                          |

**Recommendation.** Option B (Gateway team). Decision D-5 from the project and firmware team.

**App meanwhile.** Shows the mismatch text and says to contact support.

### F-4. Gateway test vector (done in the app)

**Now.** The Gateway vector is in the app's tests (`test/ble_config_test.dart`, PR #93). The 12-field checksum `39B1D7C1` and the 11-field checksum `03247B67` are asserted. The proof `568CAFD07809C956123029A0` is passed in, because the server computes it.

**Example.** The 12-field frame is 180 characters and ends `1794458765,568CAFD07809C956123029A0,39B1D7C1#`. The 11-field frame is 155 characters and ends `1794458765,03247B67#`.

**Options.**

| Option                                                   | Pros                            | Cons                                                                 |
| -------------------------------------------------------- | ------------------------------- | -------------------------------------------------------------------- |
| A. Checksums only (current)                              | Real check on the frame builder | The proof is not computed in the app, so a wrong proof is not caught |
| B. Compute the proof in the test with the made-up secret | Covers more of the frame        | The test would copy a server algorithm. Two copies can drift apart   |

**Recommendation.** Option A. It is in place.

### F-8. Gateway FR factory record

**Now.** The Gateway FR configuration store is older than FR#1 of 22-12. It refuses a set when a factory record (AFID) exists and no configuration record exists (`fr1_config_store.c`, test `test_afid_refuses_set`). FR#1 of 22-12 no longer refuses.

**Example.**

- A Gateway FR chip carries a factory record from production.
- The app sends the set. The FR refuses. The app shows: "The device holds a record the app cannot read or clear. Stop here and tell the support team; do not send it again."
- No app action fixes this unit.

**Not known.** Whether production chips carry a factory record. The FR team and production must answer.

**Options.**

| Option                                                                        | Pros                                                                 | Cons                                                                             |
| ----------------------------------------------------------------------------- | -------------------------------------------------------------------- | -------------------------------------------------------------------------------- |
| A. Align the Gateway store with FR#1 of 22-12 (Gateway team's recommendation) | Units with a factory record can be set from the app. No service step | Firmware change. Needs a test. Needs a decision on what the factory record means |
| B. Keep the refusal; service step per unit                                    | No firmware change. Factory record stays protected                   | Each such unit needs a visit                                                     |
| C. Accept only a known test record                                            | Keeps protection for real factory records                            | Needs a way to tell the records apart. More code                                 |

**Recommendation.** Option A. Decisions D-7 and D-1.

### F-9. Gateway status for the clock warning (new)

**Now.** The server raises the Gateway clock warning only when the Gateway sends `status` with `src` `none`. The Gateway firmware does not send `status` yet (server team's `MOBILE_APP_FIX_LIST.md`, APP-5). The app reads `warningText` from `GET /devices/<uid>` and shows it on the tank screen device row, so the warning cannot appear.

**Example.** A Gateway's clock is 3 hours behind. The server receives no `status` with `src` `none`, so the tank screen shows no warning.

**Options.**

| Option                                                              | Pros                             | Cons                                     |
| ------------------------------------------------------------------- | -------------------------------- | ---------------------------------------- |
| A. Gateway sends `status` with `src` `none` when its clock is wrong | The warning works for real units | Firmware change and test                 |
| B. Server team publishes a test `status` on the broker              | Lets the app be checked now      | Test only. Real units still show nothing |
| C. Drop the clock warning                                           | No firmware change               | The user is not told about a wrong clock |

**Recommendation.** Option A, with B for a first check. Decision D-9.

### S-3. Shared Gateway (Gateway side)

**Now.** The Gateway's local Wi-Fi link goes to one Receiver. Tanks that share a Gateway reach the server through the internet path only.

**Example.** Tank A and tank B share Gateway G. Tank A's Receiver gets local readings through G. Tank B's Receiver gets no readings from G today: its build has no server CA (F-10).

**Options.** See S-3 (server) in [section 5](#s-3-shared-gateway-server-side).

## 3. Repeater (FR#2)

### F-2. FR#2 keeps its numbered name after its own copy is erased

**Now.** After a mismatch clear, FR#2 has no copy of its own but still advertises `SILRP0001` until it restarts. Its back chip still holds the identity.

**Example.**

- Repeater back chip holds `202611RP00000004`.
- Reset with serial `202611RP00000004`. The app clears the mismatch. The repeater is blank but advertises `SILRP0001`.
- The Reset scan looks for the blank name `SILRP`, so the repeater is not found until it is switched off and on.

**Options.**

| Option                                               | How it works                           | Pros                                 | Cons                                                           |
| ---------------------------------------------------- | -------------------------------------- | ------------------------------------ | -------------------------------------------------------------- |
| A. Restart FR#2 when it erases its own copy          | Device restarts and advertises `SILRP` | Simple. Matches what the app expects | Restart takes time. The link drops                             |
| B. Advertise `SILRP` straight after erasing          | No restart needed                      | Immediate. No user action            | Needs a name change in `fr2_app.c`, not only in the clear path |
| C. Keep as is; user switches the repeater off and on | No firmware change                     | None                                 | Poor user experience. Support load                             |

**Recommendation.** Option B or A (repeater team to choose).

**App meanwhile.** Reset lists the blank name too (PR #85). The unit is found only after a restart.

## 4. Receiver

### F-3. Profile read returns the stored profile

**Now.** A settings write is stored apart from the site profile (`pumpcfg`). The profile read (characteristic 0004) still returns the old pump mode and pulse.

**Example.**

- Start-hold is off, pulse 2 s. The user turns start-hold on and saves. The Receiver stores start-hold on.
- The user reopens the screen. The profile read still shows start-hold off.
- The user changes only the pulse to 5 s and saves. The save writes start-hold off (the shown value) and pulse 5 s. Start-hold is silently switched off.

**Options.**

| Option                                            | How it works                                       | Pros                                                      | Cons                                                  |
| ------------------------------------------------- | -------------------------------------------------- | --------------------------------------------------------- | ----------------------------------------------------- |
| A. Profile read returns the active mode and pulse | Firmware reports the active settings               | Fixes the cause. The app can show and save correct values | Firmware change. Profile layout or read logic changes |
| B. App remembers what it saved                    | App keeps the last saved values per Receiver       | No firmware change                                        | Wrong after another phone changes the settings        |
| C. Separate read for the active settings          | A new read command                                 | Clean. No profile change                                  | New command in firmware and app                       |
| D. Keep the warning only (current)                | Dialog says values can be older than the last save | No change                                                 | The user must notice the warning                      |

**Recommendation.** Option A (firmware). Until then, option D in the app, or A-2 option B.

**App meanwhile.** The settings screen notes that values come from the stored profile; the send dialog says so.

### F-5. True tank level during a pump pattern (optional)

**Now.** The status frame gives relay outputs after the pump pattern is applied (`publish_status`). The app derives the level from them (`lib/ble/rx_frames.dart`, `RxStatus.level`), so the value is wrong during a pattern.

**Example.** Tank at 50 %. The user presses STOP. The Receiver starts the stop hold and forces all four level relays on. The app derives 100 % for the whole hold.

**Options.**

| Option                                          | How it works                                     | Pros                      | Cons                                            |
| ----------------------------------------------- | ------------------------------------------------ | ------------------------- | ----------------------------------------------- |
| A. New status frame version with the true level | Firmware adds a level field                      | Correct level always      | Firmware and app change. Frame version handling |
| B. Hide the level during a run (current, D-3)   | App hides the level while the pump runs or stops | Never shows a wrong value | No level during a run                           |
| C. Estimate from history                        | Uses the last reading before the pump started    | No firmware change        | Estimate can be wrong. Misleading               |

**Recommendation.** Option A for the real fix; option B until then.

### F-6, F-7. Confirmations

- **F-6, code 3 on a settings write.** Confirm that BUSY means the pump is not idle, including stop hold. Pros: the app text is correct. Cons: none. App text: "The Receiver is busy: the pump is running or in stop hold. Try again shortly." (done, PR #85).
- **F-7, `mismatch` from the Receiver.** Confirm that the Receiver never sends `mismatch`. Pros: the app's Receiver handling is simpler. Cons: none.

### F-10. Receiver uplink to the server (firmware)

**Blocked.** The Receiver build has no server CA, so it cannot connect (`srv_link.c:217`; `bench_srv_ca.h` is bench only). The site CA comes from IT.

**Now.** The server sets `reporting` to `true`, and reports the pump phase, only after the Receiver's own status reaches it. Until then the server returns `online` `false`, `lastSeen` `null` and phase `UNKNOWN` (`docs/MISMATCH_REPORT.md`, S-3 and S-4, from `Backend.zip` of 23-12). The server side is done.

**Example.** A Receiver with a running pump. The tank screen shows "Not reported" for the pump phase and "unknown" for online, although the pump runs.

**Options.**

| Option                                                           | Pros                                 | Cons                               |
| ---------------------------------------------------------------- | ------------------------------------ | ---------------------------------- |
| A. Receiver firmware connects and sends its status to the server | The tank screen shows the real state | Firmware change in the uplink path |
| B. Keep "Not reported" until then (current)                      | No change                            | The user sees no state             |

**Recommendation.** Option A. The server is ready.

### F-4. Receiver and TX, repeater test vectors

**Needed.** Input text that produces these values:

- Receiver proof `1A1D325720EA6ABFBF42DE65`, 12-field checksum `8733E157`.
- TX proof `AEAF391818994B95904F1FC4`, 12-field checksum `F45C8050`.
- Repeater proof `F72AF80DB33F0C86C0C81C7C`, 12-field checksum `625193D9`.

**Options.**

| Option                                              | Pros                                                      | Cons                                                     |
| --------------------------------------------------- | --------------------------------------------------------- | -------------------------------------------------------- |
| A. Teams give the input text                        | Real vector tests. Catches drift between app and firmware | Teams must produce the text                              |
| B. App team rebuilds the input text from the format | No team work                                              | Guesses can be wrong. A passing test would prove nothing |

**Recommendation.** Option A.

## 5. Server

### S-1. Re-issue with a serial-only `previous` (done on the server)

**Now.** `Backend.zip` accepts `previous` with `sl_no` only. `PreviousDeviceSerializer` (`apps/apk/views/apk/production/device.py`, line 440) takes only the serial number. `previous` is a required field of `RecreateDeviceSerializer`, so the app must send it.

**Example.**

- A Gateway with serial `202611GW00000003` is not configurable (no secret, enc_uid or proof).
- Production taps "Re-issue" in Give Life. The app opened Give Life with no old serial and sent no `previous` (fixed in PR #99).
- Once the app sends `"previous": {"sl_no": "202611GW00000003"}`, the server recreates the number for that device. Without it, the server answers 400.

**Options.**

| Option                                                                             | How it works                           | Pros                                                              | Cons                             |
| ---------------------------------------------------------------------------------- | -------------------------------------- | ----------------------------------------------------------------- | -------------------------------- |
| A. App sends `previous` with `sl_no` (current server)                              | App passes the old serial to Give Life | Fixes the bug with no server change                               | App change (A-1)                 |
| B. Server returns the full device from `device-details/` and the app sends it back | Matches the old contract               | Secrets would reach the app for a device that is not configurable | Security risk. Not advised       |
| C. Hide re-issue in the app; use Reset then Give Life                              | No server or app change for this path  | Two steps for production                                          | Does not match the re-issue flow |

**Recommendation.** Option A. Option B is not advised.

**App meanwhile.** Done: A-1 (PR #99). Option C is no longer needed.

### S-2. Refusal fields (confirmed)

**Now.** `Backend.zip` returns `can_recreate` and `recreate_problem` (`device_assigned`, `device_on_tank`) on `device-details/`. The app's texts say a device on a customer or dealer cannot be reset or get a new number from the app, and a device on a tank must be removed from it first.

**Example.** Production taps Reset on a transmitter that belongs to a customer. The server refuses with `device_assigned`. The app shows "This device belongs to a customer or dealer and cannot be reset from the app."

**Options.** Keep the texts (done). Change them only if the rule changes.

**Recommendation.** Keep. No action.

### S-3. Shared Gateway (server side)

**Now.** `share-device` (`POST sites/{id}/devices` with `uid`) allows a Gateway or repeater to be used by a second tank. The server text says "Gateways and repeaters can still be shared between sites of one customer." The app offers it (`lib/data/customers.dart`, `shareableFor`, about line 208).

**Example.** Tank A uses Gateway G. The customer adds tank B and shares G. Tank B's Receiver gets no readings from G today: its build has no server CA (F-10).

**Options.**

| Option                                                                            | How it works                          | Pros                                        | Cons                                                                        |
| --------------------------------------------------------------------------------- | ------------------------------------- | ------------------------------------------- | --------------------------------------------------------------------------- |
| A. Keep sharing; app note tells the user (current; Gateway team's recommendation) | Note on the site screen (done, A-8)   | Customers keep the option. No server change | The customer must read the note. Readings for tank B depend on the internet |
| B. Refuse a Gateway already used by another tank                                  | `share-device` returns 409            | Clear rule                                  | Customers cannot share. Some installations need it                          |
| C. Firmware supports sharing over the local link                                  | Gateway serves more than one Receiver | Best result for the customer                | Large firmware change. Not planned                                          |

**Recommendation.** Option A. Decision D-8 (project).

### S-4. M-07 closed

**Now.** `apk/create-child-user/` is gone from `Backend.zip`. The app never called it. The app adds family members with `POST customers/{id}/users`, which enforces the slot count.

**Action.** None on the server or in the app. Recorded in `DEVELOPER_HANDOFF.md` (closed).

### S-5. Replace of a Receiver while its pump runs

**Now.** The server refuses a replace of a Receiver whose pump is running with 409 `pump_running` (`apps/data_api/customers.py`, line 308). The app passes the server's message on.

**Example.** The pump is running. The user taps "Replace" on the Receiver. The server returns 409 `pump_running`. The message the user should see: "Stop the pump first."

**Options.**

| Option                                                    | Pros                               | Cons                                                        |
| --------------------------------------------------------- | ---------------------------------- | ----------------------------------------------------------- |
| A. Show the server's message (current)                    | No duplicate text                  | The app must show the message. Not yet checked on the bench |
| B. App checks the pump state first and shows its own text | The user is warned before the call | A second source of truth. Can lag behind the server         |

**Recommendation.** Option A. Check on the bench (A-11).

### PRD-1. Run limit range in the spec

**Now.** `docs/SRS.md` F-SITE-5 still says 5–120 min; the change is pending the product owner. The Receiver holds at most 60 min; the server and the app use 5–60.

**Example.** A user types 90 min. The app refuses ("Pump run limit must be 5–60 minutes."). The spec says 120 is allowed.

**Options.**

| Option                                                 | Pros                    | Cons                                             |
| ------------------------------------------------------ | ----------------------- | ------------------------------------------------ |
| A. Product owner sets 5–60 in the spec                 | Spec matches the device | The product owner must decide                    |
| B. Keep 5–120 in the spec and raise the Receiver limit | Spec unchanged          | Firmware change. Receiver holds at most 60 today |

**Recommendation.** Option A. The app developer should not edit the spec (server team's note).

## 6. App

### A-1. Re-issue sends no old serial (done)

**Status 2026-12-24:** done, merged in PR #99: the serial goes to Give Life and is sent as `previous: {sl_no}`.

**Before PR #99.** Re-issue opened Give Life with no serial, so no `previous` was sent. The server (S-1) accepts `previous` with `sl_no` only.

**Example.** After the fix, a Gateway that is not configurable is re-issued under a new number with its owner and tank places kept. Without the fix, the blank unit gets an unrelated new number and the customer stays on the old one.

**Options.**

| Option                                                       | Pros                                    | Cons                                                                   |
| ------------------------------------------------------------ | --------------------------------------- | ---------------------------------------------------------------------- |
| A. Pass the serial to Give Life and send `previous: {sl_no}` | Fixes the bug. Uses the server as it is | App change in `device_service_screen.dart` and `give_life_screen.dart` |
| B. Hide re-issue until A is done                             | No wrong number is made                 | Feature missing for production                                         |

**Recommendation.** Option A now. Option B only if A cannot be released in time.

### A-2. Settings save sends profile-read values

**Blocked by:** F-3 (firmware). The run limit write now sends the pump mode and starter pulse shown on the Receiver screen (PR #112); the settings save is unchanged.

**Example.** See F-3. A save with an unrelated pulse change switches start-hold off.

**Options.**

| Option                                           | Pros                                                    | Cons                                                                 |
| ------------------------------------------------ | ------------------------------------------------------- | -------------------------------------------------------------------- |
| A. Keep the send dialog (D-4)                    | No change. The user sees the values                     | The user may not notice the old values                               |
| B. Send only the fields the user changed         | Untouched fields are not written, so they cannot revert | The app must track changes per field. The write format must allow it |
| C. Block save until the user confirms each value | Forces attention                                        | Slower. Annoying for trained users                                   |

**Recommendation.** Option B if the write format allows it; check against the write code first. Option A is the current state.

### A-4. Level hidden during a run

**Blocked by:** F-5 or D-3.

**Options.**

| Option                        | Pros                      | Cons                                                       |
| ----------------------------- | ------------------------- | ---------------------------------------------------------- |
| A. Keep hidden (D-3, current) | Never shows a wrong value | No level during a run                                      |
| B. Show it when not stopping  | Level shown more often    | Wrong during a pattern, the case the hide protects against |

**Recommendation.** Option A until F-5.

### A-5. Vector tests for TX, repeater and Receiver

**Done (PR #112).** Checksums for TX, repeater and Receiver from the firmware answers (part 4), in `test/receiver_vectors_test.dart`.



### A-7. Gateway checksum tests (done, PR #93)

Done. See F-4 (Gateway).

### A-8. Shared Gateway note (done, PR #93)

Done (PR #93). Text fixed in PR #112: the note says a Gateway sends readings to one Receiver only, and a second tank gets none yet.

### A-9. Bench checks for PRs #84 and #85

**Example.**

- START during stop hold and at a full tank: the Receiver's answer is shown, not a disabled button.
- Restart during a pump run: "The Receiver is busy: the pump is running or in stop hold. Restart when it is idle."
- Settings write during stop hold: "The Receiver is busy: the pump is running or in stop hold. Try again shortly."
- Reset a repeater that lost its own copy: it is listed by its blank name and cleared only after its mismatch.
- Give Life with a pending report: Back is blocked until the report is sent.

**Options.** Run on a bench Receiver and a production phone. A bench run is the only proof for these texts.

### APP-1. Bench test: run limit, restart and reconnect (server team's list)

**Now.** Not run on hardware. The steps are in the server team's `MOBILE_APP_FIX_LIST.md`.

**Example (steps from that list).**

1. Set the site limit to 30 min and write it. Expect "Stored on the receiver", command `0x10`, result 0.
2. Read the profile again. Expect the old value and byte [1] = 1 (restart needed).
3. Tap "Restart receiver now". Expect result OK, then the link drops, then a reconnect.
4. After the reconnect, read the profile. Expect the new limit 30 and byte [1] = 0.
5. Start a run, then tap restart. Expect the busy text and result 3; no restart.
6. Stop the pump and tap restart at once (stop hold). Expect the busy text and result 3.
7. Write the same limit as the active one. Expect a stored result; byte [1] = 1 (the server raises the generation on every write).
8. Write with the Receiver far away. Expect "No answer ... may have been saved: read the receiver again".

**Options.** Run all eight steps, or steps 1 to 5 for a first pass.

**Recommendation.** Run all eight before release. Report any difference from "Expect" to the server team with the screen text and the `AQRA` result bytes.

### APP-3. Bench test: Give Life refusal paths

**Example.**

- A device assigned to a site shows the refusal and is not cleared.
- A device linked to a tank shows its refusal.
- A free device is cleared and re-issued normally.

**Options.** Run on a bench device with real server data. Model tests exist; they are not enough.

### A-10. Gateway clock warning (decision, APP-5)

**Now.** The app reads `warningText` and shows it on the tank screen device row. The server team recommends not adding a `gateway-command` screen, and says the handoff item APP-2 can be closed.

**Options.**

| Option                                                              | Pros                           | Cons                                    |
| ------------------------------------------------------------------- | ------------------------------ | --------------------------------------- |
| A. Close APP-2; keep the device-row warning (server recommendation) | No new screen                  | The warning shows only once F-9 is done |
| B. Add a gateway-command screen                                     | Warning shown in another place | Server says it is not needed. More code |

**Recommendation.** Option A. Decision D-9 covers F-9.

### A-11. Replace shows the server's pump message (new)

**Now.** The server answers 409 `pump_running` on a Receiver replace (S-5). Source check (2026-12-24): `ApiError` keeps the server's message for display, so no code change is needed. The path has not been checked on the bench.

**Example.** The pump is running. The user taps Replace. Expected message: "Stop the pump first."

**Options.** Check on the bench. If the message is not shown, add a line in the replace path that shows the server's `message` field.

**Recommendation.** Check first (A-9 bench session).

## 7. Decisions

| #    | Decision                                 | Options                                  | Recommendation                                                 | Who                    |
| ---- | ---------------------------------------- | ---------------------------------------- | -------------------------------------------------------------- | ---------------------- |
| D-1  | Factory record policy                    | Set it / service step / mixed            | Set it (Gateway team)                                          | Project, firmware team |
| D-2  | Shared Gateway                           | Refuse / firmware supports it            | Keep sharing with a note (current server allows it)            | Project, server team   |
| D-3  | Level during a run                       | Hide / show when not stopping            | Hide until F-5                                                 | Project, app team      |
| D-4  | Settings send                            | Send dialog only / per-field send        | Per-field send (A-2 option B), after checking the write format | Project, app team      |
| D-5  | Gateway matching clear                   | Erase own copy / new frame / keep        | Erase own copy (Gateway team)                                  | Project, firmware team |
| D-6  | Gateway checksum in tests                | Checksums only / compute proof           | Checksums only (done)                                          | App team               |
| D-7  | Gateway FR store                         | Align with FR#1 / keep refusal           | Align (Gateway team)                                           | Project, firmware team |
| D-8  | Shared Gateway                           | Keep sharing with note / refuse          | Keep with note                                                 | Project, app team      |
| D-9  | Gateway status for the clock warning     | Firmware sends status / test only / drop | Firmware sends status (F-9)                                    | Project, firmware team |
| D-10 | Run limit range in the spec              | 5–60 / raise the Receiver limit          | 5–60 (PRD-1)                                                   | Product owner          |
| D-11 | Family member acknowledges alerts (A-12) | No                                       | No: family views only                                          | Project, product owner |
| D-12 | Password change at first sign-in (A-13)  | Change / keep emailed password           | Change at first sign-in                                        | Project, product owner |

## 8. Next steps (order of work)

1. APP-1 and APP-3 bench session, with A-9 and A-11 on the same bench.
2. A-1: done (PR #99).
3. A-10: close the handoff APP-2 item; keep the device-row warning.
4. A-5 done (PR #112). F-4 input text is in the firmware answers, part 4.
5. Firmware decisions D-5, D-7 and D-9; firmware work F-1, F-2, F-3, F-5, F-8, F-9, F-10.
6. PRD-1 to the product owner (D-10).

## 9. Not verified

- Firmware sources are not in this repo. All firmware statements are the teams' own documents.
- `GATEWAY CHECK - SERVER SIDE 24-12-2026 (2).md` is not in the Desktop folder. Server claims in the Gateway answers were checked only against `Backend.zip`.
- The server's `previous` handling was read in source; it was not run against a live server.
- The app's use of the 409 `pump_running` message (A-11) was not checked on the bench.
- No device tests were run for this report.
