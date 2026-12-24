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
| F-4   | TX, repeater, Receiver | Answered (part 4). App tests in PR #112                            | A-5                                  | Open. Gateway vector done (PR #93) |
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

| ID    | App item                                    | Waits for                       | Status                                        |
| ----- | ------------------------------------------- | ------------------------------- | --------------------------------------------- |
| A-1   | Re-issue sends the old serial as `previous` | S-1                             | Done (PR #99)                                 |
| A-2   | Settings save sends only changed fields     | F-3, decision D-4               | Open, blocked. Run limit part fixed (PR #112) |
| A-4   | Level shown during a run                    | F-5 or decision D-3             | Open, blocked (hidden for now)                |
| A-5   | Vector tests for TX, repeater, Receiver     | None (F-4 answered)             | Done (PR #112)                                |
| A-7   | Gateway checksum tests                      | None                            | Done (PR #93)                                 |
| A-8   | Shared Gateway note                         | None                            | Done (PR #93); text fixed (PR #112)           |
| A-9   | Bench checks for PRs #84 and #85            | A bench Receiver and phone      | Open                                          |
| A-10  | Gateway clock warning; close handoff APP-2  | Decision D-9                    | Decision open                                 |
| A-11  | Replace shows the server's 409 message      | A bench check                   | Open (source check done)                      |
| APP-1 | Bench test: run limit, restart, reconnect   | A bench Receiver                | Open                                          |
| APP-3 | Bench test: Give Life refusal paths         | A bench device with server data | Open                                          |

### 1.3 Items from the 24-12 firmware audit

The server team's firmware audit (`REPORT TO FIRMWARE DEVELOPER FULL AUDIT 24-12-2026`, `QUESTIONS FOR FIRMWARE DEVELOPERS 24-12-2026`) uses its own IDs. This table maps them to this report.

| Audit ID     | This report    | Team                   | Status       |
| ------------ | -------------- | ---------------------- | ------------ |
| G-1          | F-9            | Gateway                | Open         |
| G-3          | 3.1 (G-3)      | Gateway                | Open         |
| G-7          | 3.1 (G-7)      | Gateway                | Confirm      |
| G-8          | 3.1 (G-8)      | Gateway                | Open         |
| Q-1          | 3.4 (Q-1)      | Transmitter            | Open         |
| Q-2          | 3.1 (Q-2)      | Gateway                | Confirm      |
| Q-3          | 3.1 (Q-3)      | Gateway                | Confirm      |
| Q-4          | 3.1 (Q-4)      | Gateway                | Open         |
| Q-5          | 3.3 (Q-5)      | Receiver               | Open         |
| Q-6          | 3.3 (Q-6)      | Receiver               | Confirm      |
| Q-7          | 3.1 (Q-7)      | Gateway                | Low priority |
| R-1, R-2     | 3.3 (R-1, R-2) | Receiver               | Open         |
| R-7          | 3.3 (R-7)      | Receiver               | Decision     |
| P-1          | 3.6 (P-1)      | Project owner, Gateway | Decision     |
| P-2          | 3.6 (P-2)      | Project owner, app     | Decision     |
| Broker, host | 4.9            | Project owner          | Open         |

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

#### G-3. Command cache keeps ids, not answers

**Now.** `gw_cmdcache` keeps the last 32 command ids, not the answers. A repeated command is ignored, so a lost reply ends as "expired" after 60 s (`FIRMWARE_FIX_LIST.md`).

**Example.** The app sends a command. The Gateway runs it, but the reply is lost. The app resends the same id. The Gateway ignores it, and the app reports "expired" after 60 s, although the first command ran.

| Option                                        | Pros                                         | Cons                                            |
| --------------------------------------------- | -------------------------------------------- | ----------------------------------------------- |
| A. Keep the answer per id for the 60 s window | A repeat gets the same answer. No double run | Memory on the Gateway. Firmware change and test |
| B. Keep as is; the app shows "expired"        | No change                                    | The user cannot tell whether the command ran    |

**Recommendation.** Option A. Owner: Gateway team.

#### G-7. ADD_SOURCE and REMOVE_SOURCE answers

**Now.** The server uses `ADD_SOURCE` and `REMOVE_SOURCE` (`srcUid` 8 hex digits; `srcCls` 1 = transmitter, 3 = FR#2) in place of `SET_SOURCE`. The expected answers are 0 when already present or already gone, 2 when the list is full, 13 for an unsupported class, and 12 until built (`GATEWAY_TEAM_SERVER_ANSWERS.md` section 5.2).

**Example.** A transmitter is added to a Gateway that already holds it. The answer must be 0, not an error.

| Option                                           | Pros               | Cons                               |
| ------------------------------------------------ | ------------------ | ---------------------------------- |
| A. Gateway confirms the answers as listed        | Server unchanged   | Gateway must test each answer      |
| B. Server maps the Gateway's answers its own way | No firmware change | Two rule sets that can drift apart |

**Recommendation.** Option A. Owner: Gateway team.

#### G-8. `rcv` is null while the Gateway clock is not set

**Now.** The source sends `"rcv": null` only while the Gateway clock is not set (`gw_clock.h`, `gw_mqttmsg.c`). Whether a clocked unit sends `rcv` was not checked on a device. No level reaches a Receiver today anyway (F-10). While `rcv` is null, the tank's "last reading" time is the time the server received the record, not the time it was measured.

**Example.** A transmitter measures at 10:00. The record arrives at 10:20 through a backlog. The tank shows 10:20 as the last reading, and no level reaches the Receiver.

| Option                                               | Pros                                         | Cons                                      |
| ---------------------------------------------------- | -------------------------------------------- | ----------------------------------------- |
| A. Gateway fills `rcv` with its own time             | Level reaches the Receiver. True reading age | The Gateway clock must be right (see F-9) |
| B. Keep `null`; server stamps arrival time (current) | No change                                    | No level to Receivers. Wrong reading age  |

**Recommendation.** Option A. Owner: Gateway team.

#### Q-2. Upper-case UID in topic names

**Now.** The server publishes commands and levels on `aqua/v1/<UID>/...` with an upper-case UID. A Gateway that subscribes with a lower-case UID would not receive them (not tested).

| Option                               | Pros               | Cons                                   |
| ------------------------------------ | ------------------ | -------------------------------------- |
| A. Gateway uses upper case (confirm) | Matches the server | None                                   |
| B. Server publishes both cases       | Works with either  | Doubles traffic. Hides a real mismatch |

**Recommendation.** Option A. Owner: Gateway team.

#### Q-3. Retained `status`

**Now.** The server cannot tell how old a retained `status` is. It stamps it with the time it is received, so a stale "clock not set" or "src none" would look current. The Receiver's retained status is already ignored.

| Option                                    | Pros                       | Cons                                        |
| ----------------------------------------- | -------------------------- | ------------------------------------------- |
| A. Do not retain `status`                 | Old state cannot look live | None                                        |
| B. Keep retained; server ignores retained | No firmware change         | Loses a real current status after a restart |

**Recommendation.** Option A. Owner: Gateway team.

#### Q-4. Firmware update checks

**Now.** `FW_UPDATE` carries a URL and a SHA-256 chosen by the sender. The server cannot prove who made the hash. The Gateway checks only the hash today (unknown; the firmware team must confirm).

| Option                                     | Pros              | Cons                                |
| ------------------------------------------ | ----------------- | ----------------------------------- |
| A. Gateway verifies a signature            | Proves the author | Key management. Longer change       |
| B. Gateway allows only listed URL prefixes | Simple. No keys   | Prefix list must be kept up to date |
| C. Hash only (current)                     | No change         | No proof of who sent the update     |

**Recommendation.** Option B now, option A later. Owner: Gateway team and project owner.

#### Q-7. Journal number on a resend

**Now.** When a record is resent after a lost ack, the journal number `j` may be reused or new. The server de-duplicates by (transmitter, session, sequence), so both work. The answer is needed only to confirm the tests.

**Recommendation.** Confirm either way; low priority. Owner: Gateway team.

#### S-3 (Gateway side). Shared Gateway facts

**Now.** The Gateway's local Wi-Fi link goes to one Receiver. Tanks that share a Gateway reach the server through the internet path only.

**Example.** Tank A and tank B share Gateway G. Tank A's Receiver gets local readings through G. Tank B's Receiver gets no readings from G today: its build has no server CA (F-10).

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

#### Q-5. Rising counter in `status`

**Now.** The Receiver has no clock. When the server was down, the broker delivers queued status messages later, and the server stamps them with arrival time. An old "pump RUNNING" can then look live.

**Example.** The server is down for an hour. On recovery the broker delivers a "pump RUNNING" from before the outage. The server shows the pump as running.

| Option                                                        | Pros                             | Cons                                |
| ------------------------------------------------------------- | -------------------------------- | ----------------------------------- |
| A. Add uptime seconds or a sequence to `status` (recommended) | The server can drop old messages | Firmware change in the status frame |
| B. Keep arrival time only (current)                           | No change                        | Old status cannot be told from new  |

**Owner:** Receiver team.

#### Q-6. Profile body the Receiver must check

**Now.** The server signs the profile body the phone sends and rewrites only the run limit (5 to 60). The other bytes (communication loss time, stop hold, pulse, mode bits, source path) are not checked by the server.

| Option                                          | Pros                      | Cons                               |
| ----------------------------------------------- | ------------------------- | ---------------------------------- |
| A. Receiver refuses every unusable profile body | One place for the rules   | Firmware change and test           |
| B. Server checks each byte                      | Fails before the Receiver | Two rule sets that can drift apart |

**Recommendation.** Option A. Owner: Receiver team. Confirm (audit Q-6).

#### R-1, R-2. Receiver commands over the internet

**Now.** `PUMP_COMMANDS_ENABLED` is off on the server. The Receiver must accept commands on its own `cmd` topic and answer on `cmd/res`.

| Option                               | Pros                | Cons                |
| ------------------------------------ | ------------------- | ------------------- |
| A. Enable when the firmware is ready | Remote pump control | Firmware work first |
| B. Keep bench-only (current)         | No risk yet         | No remote control   |

**Owner:** Receiver team and server team.

#### R-7. Restart during the stop hold

**Now.** A restart (command 48) is refused with 3 `BUSY` in every non-idle pump phase. The app shows "busy, try later".

| Option                               | Pros                         | Cons                                           |
| ------------------------------------ | ---------------------------- | ---------------------------------------------- |
| A. Accept a restart in the stop hold | The user can restart at once | A restart during a stop hold needs a safe rule |
| B. Refuse until idle (current)       | Safe                         | The user waits                                 |

**Recommendation.** Either works; the server and app texts must match the decision. Owner: Receiver team and project owner.

#### F-10. Receiver uplink to the server

**Now.** The server reports the Receiver's pump phase and online state only after the Receiver's own status reaches it (`docs/MISMATCH_REPORT.md`, S-3 and S-4, from `Backend.zip` of 23-12). Until then the server returns `online` `false`, `lastSeen` `null` and phase `UNKNOWN`. The server side is done. The Receiver build cannot connect yet: it has no server CA (`srv_link.c:217`; `bench_srv_ca.h` is bench only).

**Example.** A Receiver's pump runs. The tank screen shows "Not reported" for the pump phase and "unknown" for online, although the pump runs.

| Option                                                           | Pros                                 | Cons                               |
| ---------------------------------------------------------------- | ------------------------------------ | ---------------------------------- |
| A. Receiver firmware connects and sends its status to the server | The tank screen shows the real state | Firmware change in the uplink path |
| B. Keep "Not reported" until then (current)                      | No change                            | The user sees no state             |

**Recommendation.** Option A. The server is ready.

### 3.4 TX team

#### Q-1. Session number wraps

**Now.** The session is 3 bits (0 to 7) in the record. The server keys a record by (transmitter, session, sequence) and orders readings only inside one session.

**Example.** The session wraps from 7 to 0. An old row with the same triple now makes a new record look like a duplicate or a conflict. A late backlog from an old session can overwrite a newer tank level (audit finding 1).

**Needed.** When the session increases, whether it wraps from 7 to 0, and whether the sequence restarts at 0 in a new session.

| Option                                                                | Pros                                   | Cons                                        |
| --------------------------------------------------------------------- | -------------------------------------- | ------------------------------------------- |
| A. Session increases on each boot; wrap and sequence reset documented | No frame change. Server adds the rules | Server rules must be written and tested     |
| B. Longer session field                                               | Wrap is far away                       | Frame size change. Firmware and server work |

**Recommendation.** Option A now. Owner: Transmitter team.

#### F-4 (TX). Test vector

**Needed.** The input text that produces the TX proof `AEAF391818994B95904F1FC4` and the 12-field checksum `F45C8050`.

**Pros of the team giving the text:** real vector test, catches drift. **Cons:** the team must produce it. The alternative (rebuilding the text in the app) can give a passing test that proves nothing.

### 3.5 Repeater vector

#### F-4 (repeater). Test vector

**Needed.** The input text that produces the repeater proof `F72AF80DB33F0C86C0C81C7C` and the 12-field checksum `625193D9`. Same options and recommendation as the TX vector (section 3.4).

### 3.6 Cross-team and project-owner items

#### P-1. Records can be forged

**Now.** The CRC is not a signature. Anyone who can publish on `aqua/v1/<UID>/rec` can send a record with a valid CRC.

| Option                                                     | Pros               | Cons                                 |
| ---------------------------------------------------------- | ------------------ | ------------------------------------ |
| A. MAC in the record                                       | Proves the sender  | Protocol change. Firmware and server |
| B. Broker rule: each Gateway publishes only on its own UID | No firmware change | Broker setup per Gateway login       |
| C. Both                                                    | Strongest          | Most work                            |

**Recommendation.** Option B now, option C later. Owner: project owner (broker) and Gateway team.

#### P-2. Proof of possession for a serial number

**Now.** A parent user who knows a stock serial number can claim that device. The server cannot see that the phone holds the device, so it trusts the serial number.

| Option                                              | Pros                              | Cons                                    |
| --------------------------------------------------- | --------------------------------- | --------------------------------------- |
| A. Leave as it is                                   | No change                         | Anyone with a serial can claim a device |
| B. Device answers a server challenge over Bluetooth | Proves the phone holds the device | Firmware and app change                 |

**Recommendation.** Option B. Interim: option A with a note in the app. Owner: firmware, app, project owner.

## 4. Server requests

### 4.1 S-3. Shared Gateway

**Now.** `share-device` (`docs/API.md`, line 551) allows a Gateway to be used by a second tank. The app offers it (`lib/data/customers.dart`, `shareableFor`, about line 208).

**Example.** Tank A already uses Gateway G. A second user shares G to tank B. Both tanks are now on one Gateway; tank B gets no readings today (F-10).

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

#### 4.7 Email delivery (outside the app and firmware)

**Now.** Sign-in codes (4 digits) and new-user passwords are sent by email. The mail server accepts every message, but nothing arrives in the mailbox (8 messages tested on 24-12). The fault is on the mail domain owner's side (`EMAIL_DELIVERY_ISSUE_FOR_IT.md`).

**Effect.** A customer cannot sign in, because the code never arrives.

**Needed.** The mail domain owner fixes delivery. Nothing in the app or firmware changes.

#### 4.8 check-device-serial roles

**Now.** The 24-12 server audit says `parent_user`, `dealer`, `executive` and `dealer_executive` may call `check-device-serial/`. `STAFF_CUSTOMERS_API.md` (section on device assign) said every role except `parent_user` gets 403. The staff app calls it (`lib/data/customers.dart`, `HttpStaffApi`, about line 433).

**Needed.** A live check with a dealer token. If the server still answers 403, the staff device assign fails. Then either the server allows staff, or the staff app uses another route.

| Option                               | Pros                     | Cons                                           |
| ------------------------------------ | ------------------------ | ---------------------------------------------- |
| A. Server allows staff roles (audit) | Staff can assign devices | Server change if the live check fails          |
| B. Staff app uses another route      | No server change         | Staff loses the check step; new route to build |

**Recommendation.** Option A after the live check.

#### 4.9 Host and broker (project owner)

- Broker password: change it. Give each Gateway its own login, with publish rights only on `aqua/v1/<its UID>/#` (P-1).
- Database port: published to the network on the server host. Restrict it.
- Retention: the record, level, rejected-message and command tables keep no history. Decide the retention policy.
- Web server: the development server, with no TLS in the repository. Put a TLS proxy in front.

These are in `PENDING_WORK.md` (audit section, 24-12).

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

**Now.** The server answers 409 `pump_running` on a Receiver replace and on remove (S-5; audit 24-12, remove added). A source check (24-12-2026) shows `ApiError` keeps the server's message for display, so no code change is needed. The path has not been checked on the bench.

**Example.** The pump runs. The user taps Replace. The screen should show the server's message. The message in this example is illustrative, not the server's exact text.

| Option                                                          | Pros                  | Cons                   |
| --------------------------------------------------------------- | --------------------- | ---------------------- |
| A. Check on the bench (recommended)                             | Proof, no code        | Needs a bench session  |
| B. If the message is not shown, add a line that shows `message` | Sure to show the text | Only needed if A fails |

**Recommendation.** Check first (in the A-9 bench session).

#### A-12. Child user can reach the ack button

**Now.** A child user sees the Home tab only: the app removes the Alerts tab for child users (`lib/features/home/home_shell.dart`, lines 96–98). The ack button in `lib/features/alerts/alerts_screen.dart` (about line 175) has no role check. If a child user reached Alerts (for example through a future link), the server answers 403.

**Done:** D-11 = no. Ack is hidden for `childUser` (`canAck` in `alerts_screen.dart`).

| Option                                                  | Pros                        | Cons                                              |
| ------------------------------------------------------- | --------------------------- | ------------------------------------------------- |
| A. If no (recommended): hide the button for child users | Matches the child user rule | A child user who needs to ack must ask a parent   |
| B. If yes: keep the button for child users              | Family can ack              | Tab stays hidden today; needs a change to show it |

#### A-13. Password change at first sign-in

**Now.** Not built. Customers sign in with email and OTP only (PR #109), so this applies only if D-12 keeps the emailed password. A new owner or family member gets an emailed password (audit 24-12). The audit suggests a server flag and an app step.

**Blocked by:** decision D-12.

| Option                                                            | Pros                         | Cons                          |
| ----------------------------------------------------------------- | ---------------------------- | ----------------------------- |
| A. Server flag and app "choose a new password" step (recommended) | Emailed password is replaced | Server flag and app work      |
| B. Keep the emailed password (current)                            | No change                    | Emailed password stays in use |

### 5.3 Open: blocked by another team

#### A-2. Settings save sends profile-read values

**Blocked by:** F-3 (firmware). The run limit write now sends the pump mode and starter pulse shown on the Receiver screen (PR #112); the settings save is unchanged.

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

**Done (PR #112).** Checksums for TX, repeater and Receiver from the firmware answers (part 4), in `test/receiver_vectors_test.dart`.



#### A-10. Gateway clock warning (decision, handoff APP-2)

**Now.** The app reads `warningText` and shows it on the tank screen device row. The server team recommends not adding a `gateway-command` screen, and says handoff item APP-2 can be closed.

| Option                                                              | Pros                           | Cons                                    |
| ------------------------------------------------------------------- | ------------------------------ | --------------------------------------- |
| A. Close APP-2; keep the device-row warning (server recommendation) | No new screen                  | The warning shows only once F-9 is done |
| B. Add a gateway-command screen                                     | Warning shown in another place | Server says it is not needed. More code |

**Recommendation.** Option A. Decision D-9 covers F-9.

## 6. Decisions

| #    | Decision                                                       | Options                                  | Recommendation                                  | Who                    |
| ---- | -------------------------------------------------------------- | ---------------------------------------- | ----------------------------------------------- | ---------------------- |
| D-1  | Factory record policy (F-8)                                    | Set it / service step / mixed            | Set it (Gateway team)                           | Project, firmware team |
| D-2  | Shared Gateway, server (S-3)                                   | Refuse / firmware supports it            | Keep sharing with a note                        | Project, server team   |
| D-3  | Level during a run (A-4, F-5)                                  | Hide / show when not stopping            | Hide until F-5                                  | Project, app team      |
| D-4  | Settings send (A-2)                                            | Send dialog only / per-field send        | Per-field send, after checking the write format | Project, app team      |
| D-5  | Gateway matching clear (F-1)                                   | Erase own copy / new frame / keep        | Erase own copy (Gateway team)                   | Project, firmware team |
| D-6  | Gateway checksum in tests (A-7)                                | Checksums only / compute proof           | Checksums only (done)                           | App team               |
| D-7  | Gateway FR store (F-8)                                         | Align with FR#1 / keep refusal           | Align (Gateway team)                            | Project, firmware team |
| D-8  | Shared Gateway, app note (A-8)                                 | Keep sharing with note / refuse          | Keep with note                                  | Project, app team      |
| D-9  | Gateway status for the clock warning (F-9)                     | Firmware sends status / test only / drop | Firmware sends status                           | Project, firmware team |
| D-10 | Run limit range in the spec (PRD-1)                            | 5–60 / raise the Receiver limit          | 5–60; correct the spec                          | Product owner          |
| D-11 | Family member acknowledges alerts (A-12)                       | No                                       | No: family views only (child_user rule)         | Project, product owner |
| D-12 | New owner or family member changes the emailed password (A-13) | Change at first sign-in / keep           | Change at first sign-in                         | Project, product owner |

## 7. Order of work

1. Bench session: APP-1, APP-3, A-9 and A-11 on one Receiver and one production phone. Report any difference to the server team.
2. Decide D-5, D-7 and D-9 with the Gateway and firmware teams.
3. Firmware: F-1 (per D-5), F-2, F-3, F-5, F-8 (per D-7), F-9, F-10.
4. F-4 answered (firmware answers, part 4). A-5 done (PR #112).
5. Product owner: PRD-1 (D-10).
6. App, once F-3 lands: A-2 (per D-4).
7. Close APP-2 in the handoff (A-10).
8. D-11 is done (no; A-12 done). Decide D-12, then A-13 in the app. Live check of check-device-serial roles (4.8).

## 8. Not verified

- Firmware and server sources are not in this repository. Every firmware statement is the team's own document.
- G-8, F-9, F-10 and the Receiver certificate were read in `ALL FIRMWARE SOURCE 24-12-2026.zip` (22-12 source), read only. Not run on a device.
- `GATEWAY CHECK - SERVER SIDE 24-12-2026 (2).md` is not in the Desktop folder. The server claims were checked only in `Backend.zip`.
- The server's `previous` handling (S-1) was read in source; it was not run against a live server.
- The app's use of the 409 `pump_running` message (A-11) was not checked on the bench.
- The examples in this report (serials, times, texts) are illustrative unless a line says it is the source text.
- No device tests were run for this report.
- `Backend.zip` is no longer on the Desktop. The audit claims for check-device-serial roles, remove `pump_running` and email delivery were not re-checked here.
