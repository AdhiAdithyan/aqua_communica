# Firmware developers: mismatches, issues and tasks (30-12-2026)

Source: `Firmware codes.zip` (29-12-2026): `RECEIVER`, `TX`, `GATEWAY ESP32`, `GATEWAY FR`, `REPEATER FR1`, `REPEATER FR2`.
Each item: what is wrong, where, an example, options with pros and cons, the recommendation, what is needed, and when it is done.
Command-level evidence is in `COMMAND_MATRIX.md`.

## Confirmed matching (no action)

- Receiver: status, command, result and profile characteristics (843c0001 to 843c0004); frame sizes AQRS 32, AQRC 32, AQRA 12, AQRP 64; command codes 0x01, 0x02, 0x03, 0x10, 0x30; result codes 0 to 8; nine states. The app matches all of them.
- Configuration service 843c5052 (843c3001 write, 843c3002 reply): present on Receiver, TX, Gateway and FR2. The app matches the frame set.

---

## FIRMWARE-1. Factory record: check, set and clear disagree (critical, needed for APP-2)

**What.** A Receiver with an old factory record (`factory_present`) gets three different answers for the same state.

**Where.** `RECEIVER/components/aqua_config/src/aqua_config.c`:
- line 310, check: `$0,not_configured#` when `!rec->configured`.
- line 348, set: `$1,already_configured#` when `rec->configured || factory_present`.
- line 429, clear: `$2,not_configured#` when `!rec->configured`.

**Example.** A device with a factory record. The phone runs the check: `not_configured`. The phone sends the set: `already_configured`. The phone sends the clear: `not_configured`, which is refused. Nothing can change the record. The production technician cannot give the device a number.

**Options.**
- A. Check reports `already_configured` when `factory_present` is set, so all three agree. Pros: fixes the cause; the app needs no logic change. Cons: firmware release; field devices need the update.
- B. Clear (`$2`) also removes a factory record. Pros: the technician can recover on the spot. Cons: a clear of a record the check calls blank can remove the wrong data.

**Recommendation.** A. B only with a written decision and a bench test.

**Needed.** Written answer: what the factory record is, and whether clearing it is safe.

**Done when.** On a bench Receiver with a factory record, check, set and clear give one consistent answer, and the app shows the right text (APP-2).

---

## FIRMWARE-2. Gateway reply length (needed for APP-3, A8)

**What.** The app reads configuration replies with a 162-byte buffer (`configReplyMtu`). The Receiver reply is 159 bytes. The Gateway reply length has not been measured.

**Example.** A Gateway reply of 170 bytes would be cut by the app, and the set would fail at its last step with no clear error.

**Options.** Measure and record the length. Pros: quick. Cons: none. Or reduce the reply. Pros: smaller. Cons: firmware change and retest.

**Needed.** Measurement on the bench with a Gateway.

**Done when.** The measured Gateway reply length is written in the close document, and is 162 bytes or less. If not, the app buffer is raised (APP-3).

---

## FIRMWARE-3. Interface versions and out-of-scope commands

**What.** The Receiver headers cite interface v0.9 and firmware 1.2.1 in different places. Two commands are in the firmware but not in the app or server: Wi-Fi write `0x11` (characteristic 843c0007, 64-byte frame) and OTA enter `0x20` (843c0005 write, 843c0006 status). The server never signs `0x20` by design.

**Example.** A reader sees `0x11` in `aqua_mgmt.h`, assumes the app supports it, and builds a test that fails.

**Options.**
- A. Mark `0x11` and `0x20` as firmware-only in the interface document. Pros: no code change. Cons: the app team must still decide (APP-4).
- B. Remove the commands from firmware. Pros: smaller firmware. Cons: a firmware change and a new release.

**Recommendation.** A.

**Needed.** Which version ships. Scope decision from the product owner (APP-4).

**Done when.** The interface document names one version and marks `0x11` and `0x20` as in or out of scope.

---

## FIRMWARE-4. Repeater FR1 phone Bluetooth

**What.** No `843c` service or characteristic was found in the FR1 tree. The FR1 may have no phone service, or it may use a different base.

**Example.** The app is asked to configure FR1 from the phone. Nothing in the firmware answers.

**Options.** Confirm no phone service (no work). Pros: clear. Cons: none. Or add a service (large work).

**Needed.** Confirmation from the FR1 owner.

**Done when.** The team states in writing that FR1 has no phone service, or sends its UUIDs and frame list.

---

## FIRMWARE-5. TX advertisement company ID (not verified)

**What.** The app's transmitter scanner reads company ID `0x2ED0` and an Origin24 frame from the advertisement. `0x2ED0` was not found in `TX/hal/hal_ble_adv.c` during the integration check.

**Example.** If the TX advertises under another company ID, the app's scanner ignores it and the transmitter never appears in Nearby.

**Options.** Name the file that sets `0x2ED0` and confirm the Origin24 layout. Pros: verifies the app. Cons: needs a firmware reader.

**Done when.** The team names the file and confirms the layout, with a bench scan that the app shows the transmitter.

---

## FIRMWARE-6. Phone services for TX, FR2 and Gateway (follows APP-5)

**What.** The headers define phone services the app does not use:
- TX and FR2: 843c504d, with status (843c2001, AQXS 32), command (843c2002, AQXC 32 / AQXP 72 / AQXL 106), result (843c2003, AQXA 12), config (843c2004, AQPT 36 plus AQGA 96).
- Gateway: 843c1001 (AQGS 32), 843c1007 (AQGW 178 write, AQGI 64 read), 843c1009 (AQGL 106 write, AQGA 96 read).

**Example.** Gateway settings are a 178-byte write on 843c1007. The app has no code to build or sign it.

**Options.** Keep these as firmware-only until APP-5 is decided. Pros: no change. Cons: none for now.

**Needed.** Confirm the frame lists in the headers are final.

**Done when.** The team confirms the lists, so APP-5 can start if the product owner asks for it.

---

## FIRMWARE-7. Receiver key provisioning (follows SERVER-5)

**What.** The Receiver holds a 32-byte app key. The server holds the same key as `BLE_APP_KEY_HEX`. No doc says how the key is loaded or how a replacement is rolled out.

**Example.** A Receiver is replaced in the field with one loaded with a different key. Every signed command from the server fails with `BAD_AUTH` (result 4).

**Options.** Write the provisioning and rollout procedure. Pros: repeatable. Cons: work for the firmware team.

**Warning.** Do not write the key value in any doc.

**Done when.** The procedure is in the firmware docs, with the key referred to by name only.

---

## FIRMWARE-8. Firmware review document wording (S9, document fix)

**What.** The firmware interface document wording was reported as unclear in the configuration close. The close document lists it as S9 and it is still open.

**Example.** A reader cannot tell whether `$0,mismatch#` is sent by TX or only by Gateway and FR2.

**Done when.** The wording names each device for each reply, as in COMMAND_MATRIX C-4.
