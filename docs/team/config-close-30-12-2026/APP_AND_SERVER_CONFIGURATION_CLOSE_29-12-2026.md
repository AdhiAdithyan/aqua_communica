# App and server: configuration close, 29-12-2026

For: the app team and the server team.
Scope: the configuration part only (setting, checking, clearing, resetting, replacing and releasing a device identity). Settings (pump, levels, status, commands, sharing, tank setup) are not in this document.

The firmware for the transmitter, repeater FR#1, repeater FR#2, Gateway and Receiver is already changed (source, host-tested where stated). This document lists every app and server change still needed, with a real example for each, and the decisions needed from you. The configuration part closes when the items below are fixed and the decisions are given.

Nothing in this document is for settings. No other mismatches will be added.

Status updated 30-12-2026 against app `main` 98da793 (PR #216 merged; PRs #184 to #216 merged since the 29-12-2026 close). Current status: `docs/team/integration-30-12-2026/`. Sections 3a and 3b hold the firmware and BLE checks. Server items are not verified here: the server copy available to the app team is older than the line numbers below.

---

## 1. What the firmware now answers

Use these replies in the app. The word on the left is what the device sends.

| Device reply                                  | Meaning                                                                                                                                     | What the app should do                                                                                    |
| --------------------------------------------- | ------------------------------------------------------------------------------------------------------------------------------------------- | --------------------------------------------------------------------------------------------------------- |
| $1,format_error# or $2,format_error#          | The frame or the value is not allowed (for example an all-zero secret, a UID below the repeater range, a wrong enc_uid, a reversed licence) | Stop. Show the correct text. Do not send again with the same data.                                        |
| $0,busy# or $1,busy# or $2,busy#              | The device is busy or cannot confirm its state                                                                                              | Wait about one second and try once more, then show "The device is busy. Try again."                       |
| $1,store_failed# or $2,store_failed#          | The device could not store or clear                                                                                                         | Tell the user it could not be stored or cleared and to try again.                                         |
| $0,store_failed# (Receiver unreadable record) | The device's stored record cannot be read                                                                                                   | Stop. Do not configure it. Say the record cannot be read and to contact support. Do not say "send again". |
| $0,not_configured#                            | The device is blank                                                                                                                         | Only treat it as blank after a real check reply.                                                          |

---

## 2. App fixes

### A1. Accept an all-zero or all-FF secret (must fix)

Status: done (PR #187). Where: config_link.dart:525-526 (refused before anything is sent).

Real example: A technician enters 64 zeros as the secret for a new transmitter. The app sends it. Every device now refuses it with $1,format_error#, so the technician sees a confusing "device did not accept the details" message after a wait. The server also refuses that secret, so the unit could never be registered.

Why the fix is needed: the secret is the key for the unit's check. A zero or all-F key is guessable, so the app must refuse it before anything is sent.

Fix: in the secret check, refuse a secret whose 64 digits are all 0 or all F, with the message "The secret is not valid. Generate a new one." Nothing is sent.

### A2. Unreadable Receiver record says "send again" (must fix)

Status: done (PR #187). Check path: config_link.dart:136-139. Set path: config_link.dart:218-233 (a check runs first; a matching record counts as saved).

Real example: A Receiver's stored record is damaged. The app asks it to check and gets $0,store_failed#. The app shows "The device could not store the details. Send again." The technician sends again and again, and the record never becomes readable.

Fix: for a Receiver that answers $0,store_failed# on a check, show "The record of this device cannot be read. Stop here and contact support. Do not configure it." Do not offer "send again" for this case.

### A3. "Holds two different numbers / Reset again" shown wrongly (must fix)

Status: done (in main). Where: device_mapping.dart:51; give_life_screen.dart:159.

Real example: A repeater's FR#1 holds number 20000003, and its FR#2 is blank. The app says "The device holds two different numbers. Reset clears one of them... Reset again." There are not two numbers, so the technician resets twice for nothing.

Why the fix is needed: the text is only right when both copies are really held and differ.

Fix: show the "two numbers" text only when the device reports two different numbers. When only one copy is held, say "The device holds a number that is not yet cleared. Clear it, then configure."

### A4. Dead-end text on a repeated set (must fix)

Status: done (PR #187). Where: config_link.dart, already_configured branch. The text no longer offers Reset Device, because its clear is gated on the same check.

Real example: A repeater's record is stored but cannot be read back for the check. The app says "The device holds a record the app cannot read or clear. Stop here... do not send it again." But a Clear would work here, and the technician is stopped without a way forward.

Fix: when a clear would work, offer the clear step. Keep "do not send it again" only for a record that cannot be cleared at all (and tell the support team).

### A5. A reply other than "configured" is treated as blank (must fix)

Status: done (cfeec5e, merged in PR #184). Where: config_link.dart:446-455 (`_held`: only not_configured means blank).

Real example: The check gets $0,busy# during a set. The read-back treats it as blank, so the app sends the set again without knowing whether the device already stored it. The device then answers already_configured, and the app shows a confusing message.

Fix: only treat $0,not_configured# as blank. For busy, store_failed or format_error, show that status and do not send the set again without a new check.

### A6. "Reset again" text after decision 6 (must fix)

Status: done (PR #187). Where: device_service_screen.dart:493-503. "Reset again" shows only when the re-check still finds a number held.

Real example: A Gateway holds two numbers, one in its ESP32 and one in its chip. The technician presses Reset once. Both copies are now cleared (decision 6). The app still says "The device still holds a serial number. Reset again to clear it." The technician presses Reset again for nothing.

Fix: after a Gateway Reset, check both copies. If both are clear, show "Cleared." Only say "Reset again" if a copy is still held after the check.

### A7. Replace path: proof must come from the server's details (confirm)

Status: to confirm. Where: device_service_screen.dart, around line 587; device_activation.dart, lines 72-73.

Real example: A technician replaces a Receiver. The replace answer from the server has no proof. If the app builds the set without a proof, the firmware refuses it with format_error, so the replace fails.

Fix: confirm that the replace path takes the proof, the enc_uid and the licence seconds from the server's details (the create, recreate or details answer), and never from the replace answer. Show the result to the team.

### A8. Reply size assumed as 159 bytes (confirm)

Status: partly done. `configReplyMtu = 162` (config_link.dart:14), i.e. 159 bytes of payload. The Receiver reply is 159 bytes by firmware format. The Gateway reply is about 160 bytes by count, not yet measured on the bench.

Real example: a Gateway sends a 160-byte configured reply. If the app's read buffer is sized for 159 bytes, the last character is cut and the checksum fails, so the app shows "The answer of the device is damaged. Send again."

Fix: measure the real reply length on the bench (after the firmware build) and set the app's buffer to at least that length, with margin.

### A9. Release before reset of a customer unit (must confirm and fix)

Status: done (PR #192). Release is sent after the clear reply; dead or lost units send `old_unit: "released"` (server answer 3). Where: auth_repository.dart:503, device_service_screen.dart:467. Server-side check still to confirm on the live server.

Server team answers of 30-12-2026: `SERVER_TEAM_ANSWERS_30-12-2026.md`. "No data" now follows the server state (PR #193, server answer 4).

Real example: a customer's Gateway is reset. The server refuses reset because the unit is still assigned (409 device_assigned). The app must call release first. If the app skips the release step, the technician sees "cannot be reset" with no next step.

Fix: the app calls release-device first when the server says the unit is assigned, then reset. Show the next step to the technician.

### A10. Mismatch branches that cannot happen (cleanup, same release)

Status: done (comment only, PR #187). Where: config_link.dart:260. The branch stays: the Gateway and FR#2 send `$0,mismatch#`. The transmitter never does.

Real example: the transmitter never answers $0,mismatch#, so the branch is never used. It is harmless, but it makes the code look as if a mismatch can happen on a transmitter.

Fix: remove the branch for devices that never send it, or leave it with a comment.

### A11. Receiver UID read from the status frame when blank (confirm)

Status: done (cfeec5e, merged in PR #184). Where: rx_frames.dart:149 (`00000000` = not configured).

Real example: a blank Receiver sends UID 0 in its status frame. The app shows "Receiver 0" or treats 0 as a real number, and a Receiver settings screen may send a command for UID 0.

Fix: treat UID 0 as "not configured" in the app, and do not use it for any signed command. (The settings screens themselves are not part of this close; this item is only about the identity value.)

### A12. Checksum and field names must match the server (confirm)

Status: CRC and enc_uid checked against firmware (`aqua_config.c` `checksum_ok`, `cfg_decrypt_uid`): match. JSON key names in the details and create responses still to confirm with the server team. Where: config_frames.dart.

Real example: the app builds the set frame with a CRC over the wrong range (one field too many). Every device replies checksum_error, and the technician sees a generic failure.

Fix: confirm the CRC covers the text up to and including the last comma, and that the JSON key names (enc_uid, proof, lic_start, lic_end, set time) match what the server sends.

---

## 3. Server fixes

### S1. Replace does not check registration or the cleared old unit (must fix)

Status: open. Where: production/device.py, lines 674-704.

Real example: A technician replaces device 20000003 with a new unit. The old unit is still registered and was never cleared. The server accepts the replace and gives the new unit's address to the same number. The old unit still holds the number and advertises it, so two units now answer for one number.

Fix: refuse a replace when the old unit is registered and not cleared. Return a clear error code (for example "old_unit_not_cleared") so the app can say "Clear the old unit first."

Decision needed: see D3.

### S2. Release trusts the app's cleared flag (decision needed, then fix)

Status: open. Where: production/device.py, lines 754-772.

Real example: The app sends "cleared: true" for a unit that did not actually clear, because the clear reply was lost. The server marks the unit as cleared and gives the number back to stock. The unit still holds the old number, so a second unit can later be given the same number.

Decision needed: see D1.

### S3. Reset allowed on a never-cleared unit (decision needed, then fix)

Status: open. Where: production/device.py, lines 613-657.

Real example: A unit was never cleared, and still advertises SILRX0004. The technician calls Reset. The server marks number 0004 as dead, while the unit still advertises it. The number can never be used again, and the unit keeps advertising a dead number.

Decision needed: see D2.

### S4. Unreadable secret raises an error with no store-failed answer (must fix)

Status: open. Where: core/models/encrypted_fields.py, line 39 (ValueError).

Real example: The stored secret for a device cannot be decrypted (the key changed). The details call fails with an unhandled error, and the app shows a generic "server error". The technician cannot tell the record is unreadable.

Fix: return a clear error code (for example "secret_unreadable", status 409) so the app can show "The record of this device cannot be read. Contact support."

Decision needed: see D4.

### S5. Wrong enc_uid answer (confirm)

Status: to confirm. The Receiver now refuses a wrong enc_uid with $1,format_error#.

Real example: The server creates the details for a unit with a wrong enc_uid (for example after a key change). The app sends it, and the Receiver refuses it with format_error. The technician sees "the device did not accept the details" with no reason.

Fix: confirm that the server's answer for such a unit is correct, and that the app stops on format_error (A-items above) rather than retrying.

Decision needed: see D6.

### S6. Bluetooth name reuse after 9999 (confirm)

Status: to confirm. Where: the name rule in the Receiver and transmitter names (SILTX/SILRX plus four digits).

Real example: The 9999th device is set up. The next device would take SILRX0000 again, and the app finds the old unit's name in the scan, so it reads the wrong unit.

Decision needed: see D5.

### S7. Server secret in responses (confirm, no change expected)

Check that no server endpoint returns the secret except the details the app already needs. The device check reply returns the secret to the phone by design (decision 13).

### S8. Release-device path and cleared flag from the app (confirm with S2)

Status: to confirm. Where: production/device.py, release-device (lines 705-776) and the app's releaseDevice call (auth_repository.dart).

Real example: a customer's Gateway is released with cleared true, but the app never called release-device after a clear. The server has no record of the clear, and the number stays assigned.

Fix: confirm the app calls release-device after the unit's clear reply, and the server accepts cleared only together with that call (see D1).

### S9. Server reply wording out of date (document fix)

Status: open. Where: REPLY_TO_FIRMWARE_DEVELOPERS_29-12-2026.md, lines 58-59.

Real example: the document says proof is optional and reversed licence dates are stored. Both are now refused, so a firmware developer may build for the wrong rule.

Fix: update those two lines to say proof is required and a reversed licence is refused.

### S10. Registration, recreate and replace flow not fully reviewed (confirm)

Status: to confirm. Where: production/device.py, registration (lines 203-327), recreate (508-606) and replace (662-704).

Real example: a unit is recreated after a failed registration. The review of this flow was not finished, so a mismatch may still exist there.

Fix: the server team confirms this flow against the firmware's already-configured and busy replies and reports any mismatch.

### S11. Server-only rules and the Bluetooth name migration (confirm)

Status: to confirm. Where: the server rules I13, I14 and I19 (the server-only identity rules), and migration 0050 (Bluetooth name uniqueness).

Real example: the migration does not enforce a unique Bluetooth name, so two units can carry SILRX0004 and the app finds the wrong one in the scan.

Fix: confirm the three server-only rules, and confirm migration 0050 makes the Bluetooth name unique. Report any gap.

---

## 3a. Firmware and server checks, 30-12-2026

Checked against app `main` 98da793 and the firmware in `Firmware codes.zip` (30-12-2026). Current status: `docs/team/integration-30-12-2026/`. Full notes: `Firmware and server open items check 30-12-2026.md`.

- **A4 full fix (clear on blank check).** Confirmed: Receiver (`aqua_config.c:429`) and transmitter (`tx_config_cmd.c:176`) answer `$2,not_configured#`. Gateway answers `not_configured` only when neither copy holds a number (`gw_prodcfg.c:231`). Repeater FR#2 allows the clear when FR#1 holds the record (`fr2_prodcfg.c:384`). Decision needed: firmware change, or app stays as is.
- **A6 (Gateway two-copy reset).** Code confirms both copies are cleared before `$2,cleared#` (`gw_prodcfg.c:240-241`). Hardware test still needed.
- **A8 (Gateway reply length).** Not measured. Saved and cleared replies use a 160-byte buffer (`gw_prodcfg.c:94`). Configured reply length not computed. Bench measurement needed.
- **Decision 13 (Receiver check returns the secret).** Confirmed: `aqua_config.c:318`, no condition on the check.
- **Scope (repeater FR#1 and Gateway FR).** Confirmed: neither tree has a configuration protocol.
- **A7 (replace proof), app side.** Confirmed: `deviceReplaced` sends no proof. Server answer content still to confirm.
- **S9 (`REPLY_TO_FIRMWARE_DEVELOPERS`).** Not in the firmware zip or repo. Not checked.
- **A12, D1–D6, S1–S3, S8–S11.** Need the current server tree. Not checked.

## 3b. Firmware and app BLE protocol check, 30-12-2026

Checked against app `main` eaf91b2 and the firmware in `Firmware codes.zip` (TX, Receiver, Repeater FR#1, Repeater FR#2, Gateway ESP32, Gateway FR).

Matches (no action):
- Config service `843c5052`, write `843c3001`, reply `843c3002`: TX, Receiver, FR#2 and Gateway all match `config_frames.dart`.
- Receiver service `843c86a9`, status `0001` (AQRS, 32 bytes), command `0002`, result `0003` (AQRA, 12 bytes), profile `0004` (64 bytes): match `rx_link.dart`.
- AQRS byte layout and flag bits: match `rx_frames.dart`.
- Command codes `0x01`, `0x02`, `0x03`, `0x10`, `0x30`: match `rx_config.dart`, `rx_profile.dart`, `rx_frames.dart`.
- Profile CRC is zlib CRC-32: matches `rx_profile.dart`.
- Transmitter company ID `0x2ED0` and Origin24 (24 bytes): match `tx_scanner.dart` and `aqua_kit`.

Scope gaps (firmware has it, app does not use). Owner to confirm whether in scope:
- TX phone service `843c504d` (signed, TX v8) and FR#2 `843c504d`: no direct TX or FR#2 control in the app.
- Receiver Wi-Fi write (AQRC `0x11`, char `843c0007`) and OTA (AQRC `0x20`): not in the app.
- Gateway BLE status `843c1001` (AQGS) and senders `843c1009` (AQGL write, AQGA read): no screen in the app. Needed only if the app should configure Gateway FR senders.
- Rule: `rx_link` must not connect to a Gateway. The Gateway's BLE status is not AQRS. Current code does not do this.

Firmware open (from section 3a): Gateway reply length (A8) on bench; Gateway two-copy reset (A6) on hardware; clear on blank check (A4 full fix).

## 4. Decisions needed from you

Each decision has a real example and recommended answer. Give one letter for each.

**D1. Release: does the server trust the app's cleared flag? (S2)**
- Example: the clear reply was lost, and the app still sends cleared true.
- A. Keep trusting the app's flag. Risk: a number can be freed while the unit still holds it.
- B. The app sends release only after it has the unit's $2,cleared reply, and the server stores that result. (recommended)
- C. The server refuses release unless the device record says it was cleared earlier. Needs a new field.
- Recommended: B.

**D2. Reset on a never-cleared unit (S3)**
- Example: the unit was never cleared and still advertises SILRX0004. Reset makes number 0004 dead.
- A. Allow reset of any unit (as now). Risk: a dead number is still advertised.
- B. Refuse reset unless the unit was cleared, or unless the technician confirms the unit is dead and gone. (recommended)
- C. Allow reset, but show a warning that the unit still advertises the number.
- Recommended: B.

**D3. Replace of an old unit that is registered and not cleared (S1)**
- Example: the old unit is still registered and holds its number.
- A. Refuse the replace until the old unit is cleared. (recommended)
- B. Allow the replace and clear the old record on the server (risk: the old unit still advertises the number).
- Recommended: A.

**D4. Unreadable secret answer (S4)**
- Example: the key changed, so the secret cannot be decrypted.
- A. Return an error code secret_unreadable (409) and show "contact support". (recommended)
- B. Keep the generic server error.
- Recommended: A.

**D5. Bluetooth name reuse after 9999 (S6)**
- Example: the 9999th device is set up, and the next one would reuse the name.
- A. Never reuse a name; stop at 9999 and open a new series. (recommended)
- B. Reuse names after 9999 and check the scan for an existing name first.
- Recommended: A.

**D6. Wrong enc_uid answer (S5)**
- Example: the Receiver refuses a wrong enc_uid with format_error.
- A. The app stops and tells the support team; the server reissues the details. (recommended)
- B. The app retries the set once with the same details.
- Recommended: A.

**D7. Site device link in the real build (APP-D1)**
- Example: Assign or Replace of a Receiver at a customer site cannot confirm, because the device link is a stub in the live build (providers.dart 80-84).
- A. Connect the real device link in the live build. (recommended)
- B. Keep the stub and do the site step by hand.
- Recommended: A.

**D8. Secret kept on the phone (A-item, secure storage)**
- Example: the secret is kept in secure storage on the phone after a set.
- A. Do not keep the secret after the set is confirmed. (recommended)
- B. Keep it in secure storage.
- Recommended: A.

---

## 5. What is NOT an issue (closed, no change needed)

- Set time: the app sets it from the phone clock for a new set-up (`_setFrame` call in `writeIdentity`, `config_link.dart`). A retry of the same set-up reuses the first try's set time for that serial (PR #227, A-12). The server does not need to send it. An earlier note asking the server to send set time was wrong and is withdrawn.
- Busy and format_error handling in the app (config_link.dart 203, 277, 369-372, 403-409): already in place.

---

## 6. What we need back

Please reply with:
1. Your decision letter for D1 to D8.
2. Confirmation that items A1 to A7 and S1 to S5 are fixed, with the file and line changed, and the test result.
3. Confirmation of S6 and S7.

When the decisions are given and the fixes are in, the configuration part closes. No other configuration mismatches will be added.
