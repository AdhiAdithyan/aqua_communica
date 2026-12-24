# Open items report: firmware, server and app

A detailed report on every open item between the app, the firmware and the server. For each item: what happens now, an example, the options, and the pros and cons of each option. The short lists are in [OPEN_ISSUES.md](OPEN_ISSUES.md), [FIRMWARE_SERVER_REQUESTS.md](FIRMWARE_SERVER_REQUESTS.md) and [APP_FIXES.md](APP_FIXES.md).

Basis: app `main` at `fe04099`. Firmware and server sources are not in this repo. Claims marked **not verified** come from another team's document and could not be checked here.

## How to read this report

- **Now:** the behaviour in the current code or firmware.
- **Example:** a concrete case with real values.
- **Options:** the choices open to the team that owns the item.
- **Pros / cons:** the trade-offs of each option.
- **Recommendation:** where a team has given one, and whose it is.
- **App meanwhile:** what the app does until the item is fixed.

---

## 1. Summary

| ID  | Owner                  | Item                                                             | Blocks                                     | Decision    |
| --- | ---------------------- | ---------------------------------------------------------------- | ------------------------------------------ | ----------- |
| F-1 | Gateway                | Clear a Gateway whose two copies hold different identities       | Reset of such a Gateway                    | D-5         |
| F-2 | Repeater               | FR#2 advertises the blank name after its own copy is erased      | Reset of a repeater after a mismatch clear | none        |
| F-3 | Receiver               | Profile read returns the stored profile, not the active settings | Correct settings on open and save (A-2)    | none        |
| F-4 | TX, repeater, Receiver | Test vectors                                                     | App tests (A-5)                            | none        |
| F-4 | Gateway                | Test vector given                                                | App tests (A-7)                            | D-6         |
| F-5 | Receiver               | True tank level in a status frame during a pump pattern          | Level display (A-4)                        | D-3         |
| F-6 | Receiver               | Confirm code 3 on a settings write                               | none                                       | none        |
| F-7 | Receiver               | Confirm the Receiver never sends `mismatch`                      | none                                       | none        |
| F-8 | Gateway FR             | Factory record: refuse or accept a set                           | Set-up of such units                       | D-7 and D-1 |
| S-1 | Server                 | `recreate-device/` accepts a serial-only `previous`              | Re-issue (A-1)                             | none        |
| S-2 | Server                 | Confirm refusal fields                                           | Texts only                                 | none        |
| S-3 | Server                 | Shared Gateway between tanks                                     | Sharing rule                               | D-8 and D-2 |

---

## 2. Gateway

### F-1. Gateway with two different identities

**Now.** The Gateway has two chips: the ESP32 (NVS copy) and the Gateway FR. Each holds an identity. If they differ, the Gateway is in mismatch.

**Example.**
- ESP32 holds serial `202611GW00000007`.
- FR holds serial `202611GW00000009`.
- User presses Reset with `202611GW00000007`. The app sends `$2,config_clear` with that UID and serial. The ESP32 asks the FR to clear; the FR refuses. Answer: `wrong_device`. Nothing is erased.
- User presses Reset with `202611GW00000009`. The ESP32 refuses at once: `wrong_device`. Nothing is erased.
- The app now shows "The device holds inconsistent data. Do not switch it off and on: that does not help. Tell the support team."

**Options.**

| Option                                                                             | How it works                                                                                                                                                                                   | Pros                                                            | Cons                                                                                                                                                  |
| ---------------------------------------------------------------------------------- | ---------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- | --------------------------------------------------------------- | ----------------------------------------------------------------------------------------------------------------------------------------------------- |
| A. Keep as is                                                                      | Support team handles each unit                                                                                                                                                                 | No firmware change. No risk to data                             | Every swapped unit needs a visit. Support load                                                                                                        |
| B. ESP32 erases its own copy on a matching clear (recommended by the Gateway team) | If the clear names the ESP32's serial, the ESP32 erases its copy and reports `cleared`, even if the FR holds another serial. Two Resets (first serial, then the other) leave the Gateway blank | No new frame. No app change. Works with the existing clear path | Changes the order "FR clears first" in the mismatch case only. Needs a decision (D-5). The FR's leftover identity must be cleared by the second Reset |
| C. New clear frame that wipes both chips                                           | One command clears both copies whatever they hold                                                                                                                                              | One step for the user. Cleanest result                          | New frame in the firmware and the app. Needs a new protocol version. Longer change and test                                                           |

**Recommendation.** Option B (Gateway team). Decision D-5 is needed from the project and firmware team.

**App meanwhile.** Shows the mismatch text and tells the user to contact support.

---

### F-4. Gateway test vector (given)

**Now.** The app has no vector test for the Gateway `$1,config` frame. It has only the standard CRC32C check value (`E3069283`).

**Example.** Given in the Gateway firmware test `gateway_server_fw/test/host/gw_test_idcfg.c`, section 8:
- Inputs: UID `40000001`, serial `202611GW00000001`, name `SILGW0001`, enc_uid `1B9E97AF`, lic_start `1794421800`, lic_end `1952274599`, flag `1`, set_time `1794458765`.
- Secret: bytes `01` to `20` (made up, not a device secret).
- Proof input: `40000001,202611GW00000001,SILGW0001,1794421800,1952274599,1`. Proof `568CAFD07809C956123029A0`.
- Checksum, 12-field frame: `39B1D7C1` (frame 180 characters).
- Checksum, 11-field frame: `03247B67` (frame 155 characters).

**Options.**

| Option                                                                                     | Pros                                                           | Cons                                                                                             |
| ------------------------------------------------------------------------------------------ | -------------------------------------------------------------- | ------------------------------------------------------------------------------------------------ |
| A. Use the checksum in app tests (D-6)                                                     | Real check on the frame builder. Uses data that already exists | Covers the checksum only. The proof is server-computed, so the test does not cover it            |
| B. Use the checksum and the proof, computing the proof in the test with the made-up secret | Covers more of the frame                                       | The test would reproduce a server algorithm in the app code. Risk of two copies that drift apart |
| C. Wait for real device vectors                                                            | Tests use the real data                                        | Delay. Nothing is tested meanwhile                                                               |

**Recommendation.** Option A now; option C for the TX, repeater and Receiver vectors.

**App meanwhile.** No vector test for any device.

---

### F-8. Gateway FR factory record

**Now.** The Gateway FR configuration store is older than FR#1 of 22-12. It refuses a set when a factory record (AFID) exists and no configuration record exists (`fr1_config_store.c`, test `test_afid_refuses_set`). FR#1 of 22-12 no longer refuses.

**Example.**
- A Gateway FR chip has a factory record from production.
- The app sends the set. The FR refuses. The app shows "The device holds a record the app cannot read or clear. Stop here and tell the support team; do not send it again."
- No app action can fix this unit.

**Not known.** Whether production chips carry a factory record. The FR team and production must answer.

**Options.**

| Option                                                                                  | Pros                                                                               | Cons                                                                             |
| --------------------------------------------------------------------------------------- | ---------------------------------------------------------------------------------- | -------------------------------------------------------------------------------- |
| A. Bring the Gateway store in line with FR#1 of 22-12 (recommended by the Gateway team) | Units with a factory record can be set from the app. No service step. Matches FR#1 | Firmware change. Needs a test. Needs a decision on what the factory record means |
| B. Keep the refusal; service step per unit                                              | No firmware change. Factory record stays protected                                 | Every such unit needs a visit. Support load                                      |
| C. Mixed: accept only when the record is known to be a test record                      | Keeps protection for real factory records                                          | Needs a way to tell the records apart. More code                                 |

**Recommendation.** Option A (Gateway team). Decision D-7, and D-1 for the policy.

**App meanwhile.** Shows the support message.

---

### S-3. Shared Gateway (Gateway side)

**Now.** The Gateway's local Wi-Fi link goes to one Receiver. The internet path serves all tanks.

**Example.** Tank A and tank B share Gateway G. Tank A's Receiver gets local readings through G. Tank B's Receiver gets nothing through G locally; tank B gets readings through the server only.

**Options.** See S-3 (server) in section 4.

---

## 3. Repeater (FR#2)

### F-2. FR#2 keeps its numbered name after its own copy is erased

**Now.** After a mismatch clear, FR#2 has no copy of its own but still advertises `SILRP0001` until it restarts. Its back chip still holds the identity.

**Example.**
- Repeater with the back chip holding `202611RP00000004`.
- User runs Reset with the serial `202611RP00000004`. The app clears the mismatch. The repeater is now blank but still advertises `SILRP0001`.
- Reset scan looks for the blank name `SILRP`. The repeater is not found until it is switched off and on.

**Options.**

| Option                                                             | How it works                        | Pros                                 | Cons                                                                  |
| ------------------------------------------------------------------ | ----------------------------------- | ------------------------------------ | --------------------------------------------------------------------- |
| A. Restart FR#2 when it erases its own copy                        | Device restarts; advertises `SILRP` | Simple. Matches what the app expects | Restart takes time. Link drops during the restart                     |
| B. Advertise `SILRP` straight away after erasing                   | No restart needed                   | Immediate. No user action            | Name change needs a code path in `fr2_app.c`, not only the clear path |
| C. Keep as is; app asks the user to switch the repeater off and on | No firmware change                  | None                                 | Poor user experience. Support load                                    |

**Recommendation.** Option B or A (repeater team to choose).

**App meanwhile.** Reset lists the blank name too (PR #85). The unit is found only after a restart.

---

## 4. Receiver

### F-3. Profile read returns the stored profile

**Now.** A settings write is stored apart from the site profile (`pumpcfg`). The profile read (characteristic 0004) still returns the old pump mode and pulse.

**Example.**
- Start-hold is off, pulse 2 s. User turns start-hold on, saves. The Receiver stores start-hold on and pulse 2 s.
- User reopens the screen. The profile read still shows start-hold off.
- User changes only the pulse to 5 s and saves. The save writes start-hold off (the shown value) and pulse 5 s. Start-hold is silently switched off.

**Options.**

| Option                                                                              | How it works                                                 | Pros                                                  | Cons                                                                                 |
| ----------------------------------------------------------------------------------- | ------------------------------------------------------------ | ----------------------------------------------------- | ------------------------------------------------------------------------------------ |
| A. Profile read returns the active mode and pulse (recommended by the app analysis) | The firmware reports the active settings in the profile read | Fixes the cause. App can show and save correct values | Firmware change. Profile layout or read logic changes                                |
| B. App remembers what it saved                                                      | App keeps the last saved values per Receiver                 | No firmware change                                    | Wrong after another app or another phone changes the settings. Local state can drift |
| C. App asks the Receiver for the settings with a separate read                      | A new read command for the active settings                   | Clean. No profile change                              | New command in firmware and app. Protocol change                                     |
| D. Keep the warning only (current)                                                  | Dialog: "values can be older than the last save"             | No change                                             | The user must notice the warning. Easy to miss                                       |

**Recommendation.** Option A. Until then the app uses option D.

**App meanwhile.** The settings screen notes the values come from the stored profile, and the send dialog says so.

---

### F-5. True tank level during a pump pattern

**Now.** The status frame gives relay outputs after the pump pattern is applied (`app_main.c`, `publish_status`). The app derives the level from those relays (`lib/ble/rx_frames.dart`, `RxStatus.level`), so the value is wrong during a pattern.

**Example.**
- Tank at 50 %. User presses STOP. The Receiver starts the stop hold and forces all four level relays on.
- The app derives 100 % from the relays. The screen would show 100 % for the whole hold.

**Options.**

| Option                                               | How it works                                             | Pros                                     | Cons                                            |
| ---------------------------------------------------- | -------------------------------------------------------- | ---------------------------------------- | ----------------------------------------------- |
| A. New status frame version with the true level      | Firmware adds a level field                              | Correct level always. Simple for the app | Firmware and app change. Frame version handling |
| B. Keep the level hidden during a run (current, D-3) | App hides the level when the pump is running or stopping | No change. Never shows a wrong value     | No level during a run; user cannot see the tank |
| C. App estimates the level from history              | Uses the last reading before the pump started            | No firmware change                       | Estimate can be wrong. Misleading               |

**Recommendation.** Option A for the real fix. Option B until then (D-3).

**App meanwhile.** Option B.

---

### F-6, F-7. Confirmations

- **F-6, code 3 on a settings write.** Confirm: BUSY means the pump is not idle, including stop hold. Pros of confirming: the app text is then right. Cons: none. App text: "The Receiver is busy: the pump is running or in stop hold. Try again shortly."
- **F-7, `mismatch` from the Receiver.** Confirm: the Receiver never sends `mismatch`. Pros: the app's Receiver mismatch handling is not needed for the Receiver. Cons: none.

---

### F-4. Receiver and TX, repeater test vectors

**Needed.** The input text for these values:
- Receiver proof `1A1D325720EA6ABFBF42DE65`, 12-field checksum `8733E157`.
- TX proof `AEAF391818994B95904F1FC4`, 12-field checksum `F45C8050`.
- Repeater proof `F72AF80DB33F0C86C0C81C7C`, 12-field checksum `625193D9`.

**Options.**

| Option                                                        | Pros                                                      | Cons                                                     |
| ------------------------------------------------------------- | --------------------------------------------------------- | -------------------------------------------------------- |
| A. Teams give the input text                                  | Real vector tests. Catches drift between app and firmware | Teams must produce the text                              |
| B. App team reconstructs the input text from the frame format | No team work                                              | Guesses can be wrong. A passing test would prove nothing |

**Recommendation.** Option A.

---

## 5. Server

### S-1. Re-issue with a serial-only `previous`

**Now.** `recreate-device/` takes `previous` as the full device as read over Bluetooth (`docs/API.md`, line 223). A device that is not configurable has no secret, enc_uid or proof, so the app cannot build that object. The app sends no `previous` on re-issue.

**Example.**
- A Gateway is not configurable (its record must be re-issued). Its serial is `202611GW00000003`.
- Production taps "Re-issue in Give Life". The app opens Give Life with no serial. A blank unit gets an unrelated new number. The customer stays on the old device.

**Options.**

| Option                                                                                                                  | How it works                               | Pros                         | Cons                                                                      |
| ----------------------------------------------------------------------------------------------------------------------- | ------------------------------------------ | ---------------------------- | ------------------------------------------------------------------------- |
| A. Accept `previous` with the serial only, for a non-configurable device (Gateway team: already accepted; not verified) | App sends `{"sl_no": "202611GW00000003"}`  | Small change. Fixes the bug  | Server must keep the refusal for a replaced device                        |
| B. Server returns the previous device fields from `device-details/`                                                     | App fetches the full object, then sends it | Matches the current contract | Server must return secrets for a non-configurable device: a security risk |
| C. Re-issue refused in the app; production uses Reset then Give Life                                                    | App shows "Reset first, then Give Life"    | No server change             | Two steps for production. Does not match the re-issue flow                |

**Recommendation.** Option A. Option B is not advised: it sends secrets to the app for a device that is not configurable.

**App meanwhile.** Re-issue opens Give Life with no serial (`device_service_screen.dart`, about line 602). Option C is possible in the app now.

---

### S-2. Refusal fields

**Now.** The app says a device on a customer or dealer cannot be reset or get a new number from the app, and a device on a tank must be removed from it first.

**Example.**
- Production taps Reset on a transmitter that belongs to a customer. The app shows "This device belongs to a customer or dealer and cannot be reset from the app." The server refuses with `recreate_problem` `device_assigned`.

**Options.**

| Option                                                                      | Pros                      | Cons                                              |
| --------------------------------------------------------------------------- | ------------------------- | ------------------------------------------------- |
| A. Confirm the server meanings (Gateway team says they match; not verified) | No change                 | None                                              |
| B. Change the texts if the server rule differs                              | Texts match the real rule | Texts must be updated again if the server changes |

**Recommendation.** Option A once the server team confirms. Server document is not in the repo.

---

### S-3. Shared Gateway (server side)

**Now.** `share-device` (`docs/API.md`, line 551) allows a Gateway to be used by a second tank. The app offers it (`lib/data/customers.dart`, about line 208).

**Example.** Tank A uses Gateway G. Customer taps "Add tank" and shares G with tank B. Tank B's Receiver then depends on the server for readings, not on the local link.

**Options.**

| Option                                                                                   | How it works                          | Pros                                        | Cons                                                                                         |
| ---------------------------------------------------------------------------------------- | ------------------------------------- | ------------------------------------------- | -------------------------------------------------------------------------------------------- |
| A. Keep sharing; app note tells the user (Gateway team recommendation; D-8)              | Note on the site screen               | Customers keep the option. No server change | Customer must understand the note. Readings for tank B are slower and depend on the internet |
| B. Server refuses a Gateway already used by another tank (S-3 in the server team's view) | `share-device` returns 409            | Clear rule. No surprise for the customer    | Customers cannot share a Gateway. Some installations need it                                 |
| C. Firmware supports sharing over the local link                                         | Gateway serves more than one Receiver | Best result for the customer                | Large firmware change. Not planned                                                           |

**Recommendation.** Option A (Gateway team). Decision D-8 and D-2.

---

## 6. App

### A-1. Re-issue passes no old serial

**Blocked by:** S-1.

**Example.** After S-1 is live, re-issue passes the serial to Give Life. Give Life sends `previous` with the serial. The server recreates the number for the same device. The customer keeps the device.

**Options.**

| Option                                                   | Pros                    | Cons                           |
| -------------------------------------------------------- | ----------------------- | ------------------------------ |
| A. Pass the serial and send it as `previous` (after S-1) | Fixes the bug           | Depends on the server          |
| B. Hide the re-issue button until S-1                    | No wrong number is made | Feature missing for production |

**Recommendation.** Option B now; option A after S-1.

---

### A-2. Settings save sends profile-read values

**Blocked by:** F-3.

**Example.** See F-3. A save with an unrelated pulse change switches start-hold off.

**Options.**

| Option                                                         | Pros                                                  | Cons                                                                                   |
| -------------------------------------------------------------- | ----------------------------------------------------- | -------------------------------------------------------------------------------------- |
| A. Keep the send dialog (D-4)                                  | No change. The user can see the values before sending | The user may not notice the old values                                                 |
| B. Send only the fields the user changed                       | Unchanged fields are not written. Avoids the revert   | The app needs to track changes per field. Other fields may still be stale in the write |
| C. Block save until the user reads the values with a check box | Forces attention                                      | Slower. Annoying for trained users                                                     |

**Recommendation.** Option B, if the app team agrees and the send path can carry it. Not yet checked against the write code. Option A is the current state.

---

### A-4. Level hidden during a run

**Blocked by:** F-5 or D-3.

**Options.**

| Option                        | Pros                      | Cons                                                                         |
| ----------------------------- | ------------------------- | ---------------------------------------------------------------------------- |
| A. Keep hidden (D-3, current) | Never shows a wrong value | No level during a run                                                        |
| B. Show it when not stopping  | Level shown more often    | Level is wrong during a pattern, which is the case the hide protects against |

**Recommendation.** Option A until F-5.

---

### A-5. Vector tests for TX, repeater and Receiver

**Blocked by:** F-4.

**Example.** Once given, `test/ble_config_test.dart` asserts the 12-field checksum `8733E157` for a Receiver frame built from the given input.

**Options.** Wait for F-4 (A) or skip vectors (no option).

---

### A-7. Gateway checksum in app tests (done, PR #93)

**Needs:** D-6.

**Example.** Build the 11-field frame with `configSetFrame` (`lib/ble/config_frames.dart`) from the vector inputs; assert the checksum `03247B67`. Build the 12-field frame; assert `39B1D7C1`.

**Options.** See F-4 (Gateway).

---

### A-8. Shared Gateway note (done, PR #93)

**Needs:** D-8.

**Example.** On the site screen (`lib/features/customers/site_config_screen.dart`, about line 623), add: "The second tank gets its readings through the server only, not through the Gateway's local link."

**Options.**

| Option                           | Pros                 | Cons                                        |
| -------------------------------- | -------------------- | ------------------------------------------- |
| A. Add the note                  | Customer is informed | Text only                                   |
| B. Also block sharing in the app | Clear rule           | Overrides the Gateway team's recommendation |

**Recommendation.** Option A.

---

### A-9. Manual checks for PRs #84 and #85

**Example.** On a Receiver: START during stop hold. Expect the Receiver's answer, not a disabled button. On a production phone: Reset a repeater that lost its own copy. Expect it listed by the blank name, and cleared only after its mismatch.

**Options.** Run the checks on a bench device, or on a production phone with a real Receiver.

---

## 7. Decisions

| #   | Decision                  | Options                           | Recommendation                | Who                    |
| --- | ------------------------- | --------------------------------- | ----------------------------- | ---------------------- |
| D-1 | Factory record policy     | Set it / service step / mixed     | Set it (Gateway team)         | Project, firmware team |
| D-2 | Shared Gateway            | Refuse / firmware supports it     | Keep sharing with a note      | Project, server team   |
| D-3 | Level during a run        | Hide / show when not stopping     | Hide until F-5                | Project, app team      |
| D-4 | Send dialog               | Enough / add per-field send       | Per-field send (A-2 option B) | Project, app team      |
| D-5 | Gateway matching clear    | Erase own copy / new frame / keep | Erase own copy (Gateway team) | Project, firmware team |
| D-6 | Gateway checksum in tests | Use / wait                        | Use now                       | App team               |
| D-7 | Gateway FR store          | Align with FR#1 / keep refusal    | Align (Gateway team)          | Project, firmware team |
| D-8 | Shared Gateway note       | Keep sharing with note / refuse   | Keep with note (Gateway team) | Project, app team      |

---

## 8. Not verified

- Firmware and server sources are not in this repo.
- `GATEWAY CHECK - SERVER SIDE 24-12-2026 (2).md` is not in the Desktop folder. S-1 and S-2 are unverified.
- Gateway team's statements are their own; the app team has not tested them on a board.
- No device tests were run.
