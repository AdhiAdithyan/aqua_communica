# Configuration mismatches: detailed comparison, 28-12-2026

Source list: `APP MISMATCHES - CONFIGURATION - COMPLETE 28-12-2026.md` (Desktop, items A-1 to A-31).
Compared with: app `main` at 886429c plus PR #126 (`fix/a16-previous-serial-only`), and `Backend.zip` (truncated archive; 455 files recovered; backend paths are relative to `apps/apk/views/apk/production/device.py` unless stated).

Line numbers are current as of this review. The source list's line numbers are out of date.

Each item gives: what the firmware or list says, the example, what the code does now (evidence), what the backend does, options with pros and cons, and a recommendation.

Status key: **OPEN** = not fixed. **DONE** = fixed in code. **PARTLY** = some of it fixed. **BOARD** = needs a test on a real device. **BLOCKED** = waits for a decision.

---

## Summary

| ID   | Pri    | Status             | One-line finding                                                                                |
| ---- | ------ | ------------------ | ----------------------------------------------------------------------------------------------- |
| A-1  | MUST   | OPEN               | "Next device" after a re-issue sends the old serial again; two units can get the same identity. |
| A-2  | MUST   | OPEN               | Reset refuses a unit that shows only the blank name, though the scan lists it.                  |
| A-3  | MUST   | BOARD              | Wait after save or clear is a guess (2 s); firmware restart not measured.                       |
| A-4  | MUST   | PARTLY             | Resent identical set now works; the mismatch wording differs from the fix text.                 |
| A-5  | MUST   | OPEN               | Replace reads back by name only; with two units of one name it can confirm the wrong one.       |
| A-6  | MUST   | OPEN               | Gateway with a second number: no second Reset offered.                                          |
| A-7  | MUST   | OPEN               | Two-number text only says "support team".                                                       |
| A-8  | MUST   | BLOCKED            | Factory-block unit: number is made, set fails, number is burned.                                |
| A-9  | MUST   | OPEN               | Change details on a factory-block unit clears first, with no warning.                           |
| A-10 | SHOULD | OPEN               | A success report answered 404 is resent on every open.                                          |
| A-11 | SHOULD | OPEN               | Interrupted Reset is lost when the screen closes.                                               |
| A-12 | SHOULD | OPEN               | Success report is saved on the phone only after it fails.                                       |
| A-13 | SHOULD | OPEN               | A created number is held only in screen memory; it is stranded if the screen closes.            |
| A-14 | SHOULD | PARTLY             | Reset number refused; message is not the wanted text; the flow stops with no next step.         |
| A-15 | SHOULD | OPEN               | Reset on a site or dealer device: no next step given.                                           |
| A-16 | MUST   | **DONE** (PR #126) | Re-issue sent the full old identity, including the secret. Now only `sl_no`.                    |
| A-17 | SHOULD | OPEN               | Serial format not checked before lookup.                                                        |
| A-18 | LATER  | OPEN               | Read-back drops the server's id, uuid and enc_uid.                                              |
| A-19 | SHOULD | OPEN               | Missing licence fields are filled in by the app.                                                |
| A-20 | SHOULD | OPEN               | Read-back compares dates, not seconds.                                                          |
| A-21 | SHOULD | OPEN               | Licence flag cast as number; a JSON boolean throws. Latent: backend sends int.                  |
| A-22 | LATER  | DONE in code       | Blank check no longer waits; verify on board.                                                   |
| A-23 | LATER  | PARTLY             | Retry reads first; a restart race is not handled.                                               |
| A-24 | LATER  | OPEN               | Messages do not list possible causes.                                                           |
| A-25 | LATER  | OPEN (iOS)         | Addresses differ per phone on iOS; replace detection breaks.                                    |
| A-26 | MUST   | OPEN               | Test still asserts an 11-field set works; API doc has no proof rule.                            |
| A-27 | LATER  | OPEN               | Demo serials and UIDs do not match the real formats.                                            |
| A-28 | LATER  | OPEN               | Demo reset frees the number; no refusal modelled.                                               |
| A-29 | LATER  | Pending            | Factory-record wording; after the board test.                                                   |
| A-30 | MUST   | BOARD              | Same as A-3.                                                                                    |
| A-31 | MUST   | Follows A-6        | Same as A-6.                                                                                    |

---

## Part 1: What the firmware replies

The app handles all six reply changes in the source list.

| Situation                         | Firmware reply     | App handling              | Where                                                                    |
| --------------------------------- | ------------------ | ------------------------- | ------------------------------------------------------------------------ |
| Check with extra fields           | `$0,format_error#` | Handled                   | `config_link.dart:132-135`                                               |
| Set with 2 to 11 fields, no proof | `$1,format_error#` | Handled                   | `config_link.dart:179-183`; proof is required before sending, `:458-460` |
| Same identity sent again          | `$1,saved#`        | Handled                   | `config_link.dart:151-159`                                               |
| Clear fails                       | `$2,store_failed#` | Handled                   | `config_link.dart:255-258`                                               |
| Check while FR silent             | `$0,busy#`         | Handled (wait, one retry) | `config_link.dart:375-384`                                               |
| Restart after save or clear       | About 1 s          | Settle wait of 2 s        | `config_link.dart:50`, `:193`, `:267`                                    |

**Pros of the current handling:** every reply the firmware now sends has a branch; no reply falls through silently.
**Cons:** the 2 s wait is a guess (see A-3).

---

## A-1. "Next device" sends the old serial again (MUST, OPEN)

**Source list says:** after a re-issue, pressing "Next device" for a second unit sends the old serial again. The server returns the same new number, so two units get the same UID and secret.

**Example:**
1. 10:00. Old gateway `...03` is re-issued. Unit A gets `...10`.
2. 10:10. "Next device" for unit B. The app still holds `...03` and sends it.
3. Server returns `...10` again. A and B now have the same identity.

**Code now:**
- `give_life_screen.dart:218-220`: `previousSerial: _previous == null ? widget.previousSerial : null`.
- `widget.previousSerial` is set by `device_service_screen.dart:607` (`GiveLifeScreen(previousSerial: _checkedSerial)`).
- "Next device" (`give_life_screen.dart:697-699`) calls `_scan`, which clears `_previous` (`:129`) but not `widget.previousSerial`.
- So the next create still sends `previous: {sl_no: ...03}`.

**Backend:** `device.py:482-488`. If the old serial already has `replaced_by`, the backend returns that same new device. The backend cannot tell "same unit repeating" from "another unit sending the old serial".

**Options:**

| Option                                                                                                                                | Pros                                      | Cons                                                                       |
| ------------------------------------------------------------------------------------------------------------------------------------- | ----------------------------------------- | -------------------------------------------------------------------------- |
| A. App: stop using `widget.previousSerial` after the first create (clear it in `_scan` or use a local copy only for the first create) | Small change. Fixes the example directly. | Does not stop another screen or phone sending the same old serial.         |
| B. App: also block a re-issue for a serial already re-issued in this session                                                          | Covers repeat taps.                       | Needs state kept across screens.                                           |
| C. Backend: refuse a re-issue of an old serial from a different production user or a different Bluetooth unit                         | Protects all clients.                     | Server change; must still allow the legitimate repeat after a lost answer. |

**Recommendation:** A now, plus C later. A is safe on its own because the screen is the only place that sends the old serial.

---

## A-2. Reset cannot find a unit that shows only the blank name (MUST, OPEN)

**Source list says:** after a clear, the unit advertises the blank type name (`SILRP`, `SILGW`, `SILRX`). The technician cannot reset it, because the scan looks only for the numbered name.

**Example:** repeater FR#1 still holds `...04`, FR#2 was erased. The unit now advertises `SILRP`. Reset for `...04` shows "No device named SILRP0004 found".

**Code now:**
- Scan includes the blank name for reset: `device_service_screen.dart:209-211`. The unit appears in the list.
- Then `_runReset` refuses it: `device_service_screen.dart:323-328` throws "This device has no number. Pick the device that holds serial number ...", unless the device reports a mismatch.
- So a blank unit is listed and then refused. The "skip clear, call reset-device" path does not exist.

**Backend:** `reset` (`device.py:549-591`) accepts any serial and is idempotent. An unknown or already-reset serial returns success. So the server side already supports the fix.

**Options:**

| Option                                                                                              | Pros                                     | Cons                                                                                     |
| --------------------------------------------------------------------------------------------------- | ---------------------------------------- | ---------------------------------------------------------------------------------------- |
| A. If the unit is blank and the server still lists the serial, call `reset-device` without clearing | Matches the backend; no BLE step needed. | The app cannot check the unit is the right one, so it relies on the technician's choice. |
| B. Keep the refusal, show a clear instruction                                                       | No risk of resetting the wrong unit.     | Technician is stuck; the source list's example stays a dead end.                         |

**Recommendation:** A, but only when the blank unit's address matches a unit the technician chose, and the screen shows the serial being reset.

---

## A-3. Restart timing after save or clear (MUST, BOARD)

**Source list says:** repeater FR#1, FR#2 and gateway FR restart about 1 s after a saved or cleared identity. The app waits 2 s. If a restart takes 3 s, the app reports an error although the unit is fine.

**Code now:** `config_link.dart:50` (`settle = 2 s`), used at `:193` (after save) and `:267` (after clear).

**Backend:** not involved.

**Options:**

| Option                                                           | Pros                        | Cons                                    |
| ---------------------------------------------------------------- | --------------------------- | --------------------------------------- |
| A. Measure on a board, set settle to measured time plus margin   | Based on facts.             | Needs hardware.                         |
| B. Raise to 5 s now                                              | Quick, safer than 2 s.      | Slower for every device; still a guess. |
| C. Poll for the device after the restart instead of a fixed wait | Adapts to any restart time. | More BLE scans; more code.              |

**Recommendation:** A. Interim: B.

---

## A-4. Half-finished set says "do not send it again" (MUST, PARTLY)

**Source list says:** the firmware now accepts a resent identical set as `saved`. The app should not say "do not send it again" when the device holds a different number.

**Code now:**
- Resent identical set: `config_link.dart:151-159` treats `saved` as success, and `:160-161` handles `already_configured` by reading back. The "saved" fix is in place.
- Mismatch text: `config_link.dart:171-173` says "This device already has details. Clear it or use Reset Device."
- "do not send it again" remains only at `:167` (factory-block case, which is correct there).

**Options:**

| Option                                                                                                               | Pros             | Cons                                        |
| -------------------------------------------------------------------------------------------------------------------- | ---------------- | ------------------------------------------- |
| A. Use the source list's text: "The device holds a different number. Use Reset Device, then give it the new number." | Clear next step. | Changes wording the team may have reviewed. |
| B. Keep current text                                                                                                 | No change.       | Minor: does not name the other number.      |

**Recommendation:** A. Small wording change, one line.

---

## A-5. Replace can check the wrong unit (MUST, OPEN)

**Source list says:** two receivers named `SILRX0001` are nearby. The app reads the old one (still on the tank) and reports the replacement as complete. The new unit is never checked.

**Code now:**
- `device_activation.dart:290-299` (`_afterRestart`): returns the first scan result whose name equals the expected name. No preference for the new address.
- Used by replace via `writeAndReadBack` (`device_activation.dart:262-287`) through `_writeReplacement` in `device_service_screen.dart:407-428`.

**Backend:** `replace-device` (`device.py:600-631`) stores the new unit's `bt_address` only after the app sends it. The backend cannot check which unit is physically new.

**Options:**

| Option                                                                                                   | Pros                                        | Cons                                                                                     |
| -------------------------------------------------------------------------------------------------------- | ------------------------------------------- | ---------------------------------------------------------------------------------------- |
| A. Read back at the address the write went to first; fall back to name scan only if that address is gone | Confirms the unit actually written.         | If the unit changes address after restart (common), the first read fails and falls back. |
| B. Ask the technician to switch the old unit off before read-back                                        | Removes ambiguity.                          | Relies on the technician; extra step.                                                    |
| C. Only accept a match whose address is not the replaced device's stored address                         | Prevents the old unit from being confirmed. | Needs the old address, which the app has from `currentAddress`.                          |

**Recommendation:** A combined with C. Both are small changes in `_afterRestart`.

---

## A-6. Second reset for the other number of the same Gateway (MUST, OPEN)

**Source list says:** a gateway holds two numbers. The ESP32 copy is cleared, the chip still holds the other number. The app stops with "tell support" and offers no second Reset.

**Code now:** `device_service_screen.dart:342` sets `_cleared`, `:356` sets `_resetDone`. There is no re-read after the reset, so the second number is never seen.

**Backend:** `reset` is idempotent (`device.py:549-591`), so a second reset for the other number succeeds.

**Options:**

| Option                                                                       | Pros                            | Cons                                             |
| ---------------------------------------------------------------------------- | ------------------------------- | ------------------------------------------------ |
| A. After clear, read the unit again; if a number remains, offer Reset for it | Matches the firmware behaviour. | Needs the BLE link again; a second Reset dialog. |
| B. Always tell the technician to Reset twice                                 | No code.                        | Easy to miss; the second Reset is not guided.    |

**Recommendation:** A.

---

## A-7. Two different numbers: the text is too early (MUST, OPEN)

**Source list says:** the app says "use Reset", the first reset clears one number, and the technician stops.

**Code now:** `device_mapping.dart:49-53` (`DeviceMismatch`): "The device holds inconsistent data. Do not switch it off and on: that does not help. Tell the support team." This is the only text. Nothing mentions a second Reset.

**Proposed text (from source list):** "The device holds two different numbers. Reset clears one of them. If the second remains, Reset again. Tell the support team if that does not help."

**Options:** use the proposed text (pros: gives a path; cons: must match A-6 behaviour, or it promises a second Reset that does not work).

**Recommendation:** Ship with A-6 together.

---

## A-8. Factory-block unit: a number is made and then burned (MUST, BLOCKED)

**Source list says:** a Receiver with a factory block answers `$1` with `already_configured` even after a clear. Give Life makes a number, the set fails, the number is marked as failed and burned.

**Example:** Give Life makes `0005`. Set answers `already_configured`. `0005` is reported as "fail" and burned. Next try makes `0006`. Same result.

**Code now:**
- `give_life_screen.dart:169-199`: the create happens after the read; a blank unit (`readIdentity` returns null) goes straight to create.
- `config_link.dart:164-169`: `already_configured` with blank read-back throws "holds a record the app cannot read or clear... do not send it again".
- `give_life_screen.dart:227-237` and `:411-432`: the failed write removes the number by reporting `fail`.
- Backend `device.py:296-299`: a `fail` report deletes the device row. The number is not reused.

**Why the app cannot detect it first:** a blank check (`$0`) returns `not_configured` on the factory-block unit too (per the source list). So there is no read that predicts the failure.

**Options:**

| Option                                                                                                                                 | Pros                                         | Cons                                                              |
| -------------------------------------------------------------------------------------------------------------------------------------- | -------------------------------------------- | ----------------------------------------------------------------- |
| A. Firmware fix F-1: the check reports the factory block                                                                               | App can stop before the create. Real fix.    | Firmware work; decision pending.                                  |
| B. App: after a failed set with `already_configured` and blank read-back, stop and tell the team, and do not send `fail` automatically | Stops the loop, keeps the number for review. | The number stays registered with no device. Needs server cleanup. |
| C. App: keep current behaviour                                                                                                         | No change.                                   | Numbers keep getting burned.                                      |

**Recommendation:** A (decision needed). Interim: B, which needs a decision on who cleans up stranded numbers.

---

## A-9. Change details on a factory-block unit (MUST, OPEN)

**Source list says:** Change details clears the unit first. The factory block is still there. The recreate deletes the old number and makes a new one. The set fails. The old number is lost.

**Code now:** `give_life_screen.dart:203-207`: clears the unit, then calls recreate (`:209-221`). No check for a factory block before the clear.

**Backend:** `recreate` (`device.py:464-541`) deletes the old number (`:523-529`) when it is not assigned, then makes a new one. It cannot know the unit's factory block.

**Options:**

| Option                                                                                                | Pros                    | Cons                        |
| ----------------------------------------------------------------------------------------------------- | ----------------------- | --------------------------- |
| A. Warn before the clear when the unit reports a factory block (needs A-8's detection)                | Prevents loss.          | Needs F-1 to detect.        |
| B. Warn before every Change details: "If this unit has a factory record, the old number will be lost" | No firmware dependency. | Scares users unnecessarily. |

**Recommendation:** B now; A after F-1.

---

## A-10. A success report answered 404 is kept forever (SHOULD, OPEN)

**Source list says:** the number was reset, so the server answers 404 to the report. The app keeps resending and says "The server did not get the report" every time the screen opens.

**Code now:**
- `give_life_screen.dart:328-350` (`_resendPending`): any error keeps the item (`catch (_) {}`).
- `give_life_screen.dart:396-406` (`_sendReport`): any error keeps it pending.

**Backend:** `device.py:218-224`: a success report for a void device returns 404 `device_reset`.

**Options:**

| Option                                                                        | Pros            | Cons                                                                                                        |
| ----------------------------------------------------------------------------- | --------------- | ----------------------------------------------------------------------------------------------------------- |
| A. On 404 with code `device_reset`, drop the pending report and tell the user | Stops the loop. | The user loses the report; the device is not registered on the server, which is the server's answer anyway. |
| B. Keep resending                                                             | Nothing lost.   | Never succeeds; the message repeats forever.                                                                |

**Recommendation:** A. Show the user the serial and that the server reset it.

---

## A-11. Interrupted Reset or Replace leaves a blank unit refused (SHOULD, OPEN)

**Source list says:** the unit is cleared, the server call fails, the technician leaves. Next time the unit is blank, so the app says "no number" and the server is never told.

**Code now:** `device_service_screen.dart:309-357`. `_cleared` is set in screen state (`:342`). It is lost if the screen closes. `resetDevice` runs once (`:346`).

**Backend:** `reset` is idempotent (`device.py:549-591`), so retrying is safe.

**Options:**

| Option                                                                                                           | Pros                      | Cons                                                                          |
| ---------------------------------------------------------------------------------------------------------------- | ------------------------- | ----------------------------------------------------------------------------- |
| A. Store the pending reset on the phone (like `pendingReportStore`) and resume it when the screen opens          | Works after a closed app. | Storage code; must handle the case where the unit is cleared by someone else. |
| B. Ask the technician to re-scan; if the unit is blank and the server lists the serial, call reset (ties to A-2) | No storage.               | Relies on the technician.                                                     |

**Recommendation:** B first (it depends on A-2), then A if needed.

---

## A-12. Success report saved only after it is sent (SHOULD, OPEN)

**Source list says:** the unit shows "On the device", the phone is closed before the server answers. The server never learns the number.

**Code now:**
- `give_life_screen.dart:279-287` saves the device to the local store before the report.
- The report itself is not saved first: `_keepPending` is called only in the failure branch (`:362` no email, `:397` failure).
- So a closed phone with an unanswered report leaves no pending record.

**Backend:** a number is only registered on a `success` report (`device.py:229-236`). Until then it stays STOCK.

**Options:**

| Option                                                          | Pros                   | Cons                                                    |
| --------------------------------------------------------------- | ---------------------- | ------------------------------------------------------- |
| A. Save the pending report before sending; remove it on success | Survives a closed app. | Storage write before every report.                      |
| B. Keep current                                                 | No change.             | Number stays unregistered until the technician notices. |

**Recommendation:** A. Small change.

---

## A-13. A number is stranded when Give Life is left (SHOULD, OPEN)

**Source list says:** the server creates `...12`; the technician leaves before the unit is written. `...12` stays registered to nobody.

**Code now:** `give_life_screen.dart:208-238`: the created number is kept in `_created` (state only). Leaving the screen loses it.

**Backend:** a created device stays in `devices` with STOCK until a `fail` report deletes it (`device.py:287-299`). Nothing expires it.

**Options:**

| Option                                                                          | Pros                  | Cons                                                            |
| ------------------------------------------------------------------------------- | --------------------- | --------------------------------------------------------------- |
| A. Store the created number on the phone until it is written or reported `fail` | Recoverable.          | Same storage work as A-12.                                      |
| B. Server: expire unregistered STOCK devices after N hours                      | Cleans up everything. | Server policy decision; risk of expiring a number still in use. |

**Recommendation:** A now; B needs a decision.

---

## A-14. Unit holding a reset number is stuck (SHOULD, PARTLY)

**Source list says:** the unit holds `...05`, which the server marked reset. The text says "give a new number", but Give Life stops at the same point.

**Code now:**
- `auth_repository.dart` `deviceDetails` (about `:416-433`): for `device_reset`, text is "This number was reset and is not valid any more. Check the serial number on the device label, or give the device a new number."
- `give_life_screen.dart:437-455` (`_heldState`): rethrows `device_reset`, so the create does not start. The flow ends there.

**Backend:** `device-details` returns 404 `device_reset` for a void device (`device.py:162-164`).

**Options:**

| Option                                                                                | Pros            | Cons                                                                                        |
| ------------------------------------------------------------------------------------- | --------------- | ------------------------------------------------------------------------------------------- |
| A. Use the source list text, and let Give Life clear the unit and create a new number | Real next step. | Creates a number for a unit the server says is reset; must check the unit is cleared first. |
| B. Text only                                                                          | Small.          | Still a dead end.                                                                           |

**Recommendation:** A, with the clear done only after the technician confirms.

---

## A-15. Reset on a unit that is still on a site (SHOULD, OPEN)

**Source list says:** Reset stops with "belongs to a customer or dealer" and no next step.

**Code now:** `device_service_screen.dart:159-164` gives the message with no next step.

**Backend:**
- Tank-linked: `device.py:574-578` says "Remove it from the tank first."
- Assigned to a user or dealer: `device.py:569-573` says "cannot be reset" with no step.

So for tank-linked devices the step exists on the server. For assigned devices no app step can free it.

**Options:**

| Option                                                                                                    | Pros                   | Cons                                            |
| --------------------------------------------------------------------------------------------------------- | ---------------------- | ----------------------------------------------- |
| A. Tank-linked: say "Remove it from the tank first." Assigned: say "Ask the server admin to unassign it." | Clear, matches server. | Assigned step is outside the app.               |
| B. Add an app action to unassign                                                                          | Self-service.          | New server endpoint; permission rule to define. |

**Recommendation:** A.

---

## A-16. Send only the serial number as "previous" (MUST, DONE in PR #126)

**Source list says:** the re-issue sends the whole old identity, including the secret. The server reads only the serial.

**Code before:** `auth_repository.dart` `createDevice` sent `previous.toJson()`. `CreatedDevice.toJson()` (`device_activation.dart:131-147`) includes `secret_code`, `uid`, `enc_uid`, `proof`.

**Backend:** `PreviousDeviceSerializer` reads only `sl_no` (`device.py:440-442`).

**Code now:** `auth_repository.dart` sends `{'sl_no': previous.serialNumber}`. `test/http_contract_test.dart` asserts the exact body.

**Options:** none needed. The alternative (keep sending the full identity) leaks the secret to the network for no benefit.

**Pros of the change:** the secret stops travelling on the re-issue call. **Cons:** none found; the server ignores the extra fields today.

---

## A-17. Serial format check for Reset and Replace (SHOULD, OPEN)

**Source list says:** `GW123` is typed; the server answers 404 only after the wait.

**Code now:** `device_service_screen.dart:140-149` checks only for an empty field, then calls the server. The regex for serials exists in `config_link.dart:409` but is not used here.

**Backend:** unknown serial gives 404 `device_not_found` (`device.py:157-161`).

**Options:**

| Option                                                                           | Pros                              | Cons                                                       |
| -------------------------------------------------------------------------------- | --------------------------------- | ---------------------------------------------------------- |
| A. Check format before the lookup, using the same rule as `config_link.dart:409` | Instant feedback; no wasted call. | Must keep the regex in sync with the server's serial rule. |

**Recommendation:** A.

---

## A-18. The read-back loses the server's details (LATER, OPEN)

**Source list says:** the label and export have no UUID after a read-back.

**Code now:**
- `config_link.dart:548-558` (`_identityOf`) builds the identity from the device's reply: `id: 0`, no `uuid`, no `enc_uid`.
- `writeAndReadBack` returns that value (`device_activation.dart:278`), and it is stored as the given device.

**Backend:** `device_data` (`device.py:31-52`) has no `uuid` key. The create answer has `id` and `enc_uid`; `uuid` is never sent.

**Options:**

| Option                                                                                     | Pros                       | Cons                           |
| ------------------------------------------------------------------------------------------ | -------------------------- | ------------------------------ |
| A. Keep the server's `id`, `uuid`, `enc_uid`; replace only the fields the device confirmed | Label and export complete. | Two sources of truth to merge. |
| B. Server adds `uuid` to `device_data`                                                     | Single source.             | Server change.                 |

**Recommendation:** A now. B when the server team wants a UUID on the label.

---

## A-19. Licence fields missing: the app invents its own (SHOULD, OPEN)

**Source list says:** the server sends a proof for flag 1 but omits the flag. The app assumes 0. The unit refuses the set after the number is used.

**Code now:**
- `device_activation.dart:110` (`licenceCheck: ... ?? 0`): a missing flag becomes 0.
- `config_link.dart:454-455` and `:484-497`: when `lic_start` or `lic_end` is missing, the app converts the dates itself (`indiaDateToUtcSeconds`).

**Backend:** always sends `licence_check_enable`, `lic_start` and `lic_end` when dates exist (`device.py:47-51`). The case in the example does not happen with this backend. It can happen if the dates are missing (then `lic_start` is null and the app fallback runs).

**Options:**

| Option                                                                    | Pros                                         | Cons                                                                  |
| ------------------------------------------------------------------------- | -------------------------------------------- | --------------------------------------------------------------------- |
| A. When a proof is present, require flag, start and end; refuse otherwise | Never sets a value the proof does not cover. | Refuses a device the server could have configured with its own dates. |
| B. Keep the fallback                                                      | Works with dates only.                       | Can produce a set the proof rejects.                                  |

**Recommendation:** A.

---

## A-20. Read-back compares dates, not seconds (SHOULD, OPEN)

**Source list says:** two units with the same date but different seconds pass the check. Or the server sends seconds but no date text and the app says "not verified" although the unit saved.

**Code now:** `device_activation.dart:122-129` (`matches`) compares `validFrom` and `validTo`, which are date strings built from the seconds (`config_link.dart:555-556`).

**Backend:** the proof is made from the seconds (`device.py:41-42`, `device_enc_uid` / `device_proof`).

**Options:**

| Option                                                            | Pros                         | Cons                                        |
| ----------------------------------------------------------------- | ---------------------------- | ------------------------------------------- |
| A. Compare `licStart` and `licEnd` in seconds when both are known | Matches what the proof uses. | Read-back must keep the seconds (see A-18). |

**Recommendation:** A, together with A-18.

---

## A-21. Licence flag as a JSON boolean (SHOULD, OPEN)

**Source list says:** the server sends `true`; the app throws a type error. Or the value is missing and 0 is used, so the proof fails.

**Code now:** `device_activation.dart:110`: `(j['licence_check_enable'] as num?)?.toInt() ?? 0`. A boolean throws a cast error.

**Backend:** sends an int (`device.py:47`). The bug is latent.

**Options:**

| Option                                                    | Pros                   | Cons                |
| --------------------------------------------------------- | ---------------------- | ------------------- |
| A. Accept `0`, `1`, `true`, `false`; refuse anything else | Robust to either form. | Slightly more code. |

**Recommendation:** A. Small change.

---

## A-22. Fixed 2-second wait after "not configured" (LATER, DONE in code)

**Source list says:** every blank check waits 2 s for nothing.

**Code now:** `readIdentity` does not wait (`config_link.dart:125-138`). `clearIdentity` returns `false` on `not_configured` with no wait (`:209-210`, `:267-268`).

**Options:** none. Verify on a board that the blank path is quick.

---

## A-23. A lost "saved" reply followed by a retry (LATER, PARTLY)

**Source list says:** the set is saved but the reply is lost. The retry starts after the restart and says "link failed", although the unit saved.

**Code now:** `give_life_screen.dart:170` reads the device before a create. So a retry does look at the unit first. But the read can fail while the unit is still restarting, and then the screen shows "link failed" (the restart race is not handled).

**Options:**

| Option                                                                                                   | Pros              | Cons                           |
| -------------------------------------------------------------------------------------------------------- | ----------------- | ------------------------------ |
| A. On a read failure right after a write, wait and read again once, then tell the user to check the unit | Handles the race. | Longer waits on real failures. |

**Recommendation:** A, using the A-3 measurement.

---

## A-24. Wrong or unclear messages (LATER, OPEN)

**Source list says:** "format does not match" is shown for a reversed licence range or a wrong proof. The text example is a TX serial.

**Code now:**
- `config_link.dart:132-134`: "The device rejected the check: the format does not match. Tell the server team."
- `config_link.dart:179-183`: "The device rejected the details: the format does not match. Check the server details; do not send them unchanged."
- Reversed range has its own message (`:498-502`), so that case is already separate.

**Options:** list the possible reasons in each text, and remove branches the Receiver never uses (source list says `mismatch` and `busy` are never used by the Receiver for set).

**Recommendation:** Do this with A-3 and A-7, since the texts change together.

---

## A-25. iPhone: the Bluetooth identifier changes per phone (LATER, OPEN, iOS only)

**Source list says:** on an iPhone every unit looks "replaced" once its address is stored. The app may treat a working unit as gone.

**Code now:** `device_activation.dart:203-205` (`isReplaced`) compares the stored address with the scanned address. On iOS, the scanned identifier is a per-phone UUID.

**Options:**

| Option                                     | Pros            | Cons                                                                   |
| ------------------------------------------ | --------------- | ---------------------------------------------------------------------- |
| A. On iOS, match by serial, not by address | Correct on iOS. | Serial may be shown only after a read; needs a connect for each check. |
| B. Store the address per phone             | Simple.         | Wrong on a second phone.                                               |

**Recommendation:** A, only if iOS is a supported platform for this flow. The `ios/` folder exists, so treat it as supported.

---

## A-26. Old bench tools and tests still accept 11-field sets (MUST, OPEN)

**Source list says:** the firmware now refuses a set without proof. A test or old bench tool that sends an 11-field set expects it to be saved; it now gets a format error.

**Code now:**
- `test/ble_config_test.dart:174-177` asserts an 11-field set frame (length 155, checksum). It builds the frame without a proof. The test checks only encoding, not the device, but its name and purpose suggest the frame is valid.
- `docs/API.md` has no mention of proof (searched for `proof`: no match).

**Options:**

| Option                                                                                                                                                                  | Pros                   | Cons                                               |
| ----------------------------------------------------------------------------------------------------------------------------------------------------------------------- | ---------------------- | -------------------------------------------------- |
| A. Rename the test to say "frame without proof is refused by firmware"; assert the app builder requires proof (already done in `_setFrame`, `config_link.dart:458-460`) | Test matches the rule. | Need to keep the frame builder for the other test. |
| B. Document the proof rule in `docs/API.md`                                                                                                                             | Team knows the rule.   | Doc only.                                          |

**Recommendation:** A and B.

---

## A-27. Demo data uses formats the real server never makes (LATER, OPEN)

**Source list says:** the demo shows a 15-character serial and UIDs such as `30000001`.

**Code now:** `auth_repository.dart` (demo `createDevice`, about lines 785-800): serial is `'$code${MMMddyyyy}$n'`, UID is `'1000$n'`. The real serial is 16 characters (`YYYYMM` + type + 8 digits, per `config_link.dart:409`).

**Options:** generate demo serials with the real format.

**Recommendation:** Fix when touching demo code. Low risk.

---

## A-28. Demo reset and registration do not model the refusals (LATER, OPEN)

**Source list says:** the demo allows a reset number to be used again.

**Code now:** demo `resetDevice` (`auth_repository.dart`, about 724-738) removes the device from the demo list. A reset number can be created again later.

**Backend:** a reset number is never free again (`device.py:580-590`).

**Options:** keep a set of reset serials in the demo and refuse them with `device_reset`.

**Recommendation:** Fix with A-27.

---

## A-29. Factory-record wording after gateway item 9 (LATER, Pending)

**Source list says:** after the board test, the "tell support" wording for factory records may be out of date.

**Code now:** `config_link.dart:160-168`.

**Recommendation:** Decide after the board test (A-3). No change now.

---

## A-30 and A-31

Same as A-3 (board timing) and A-6 (second Reset). See those sections.

---

## Backend notes

- `Backend.zip` is truncated (no end-of-central-directory). Recovered 455 files. `.env` is in the recovered copy; it was not read.
- Backend endpoints in the source list (`create-device`, `recreate-device`, `reset-device`, `replace-device`, `device-details`, `device-registration-status`) all exist in `device.py`.
- Two backend behaviours the source list did not mention:
  1. `recreate` returns the same new device for a repeated old serial (`device.py:482-488`), which lets A-1 duplicate an identity.
  2. Failed registration deletes the number (`device.py:296-299`), which is why A-8 burns numbers.

---

## Firmware check: `Firmware codes.zip`, 28-12-2026 packages

Read from the six 28-12-2026 packages inside `Firmware codes.zip` (README: source only, not built, not flashed). The `ARCHIVE 22-12-2026` folder was not used. Scope: the configuration path only. Gateway and repeater reply codes were not all traced; see "not checked" below.

| Item                       | Firmware evidence (28-12-2026)                                                                                                                                                                                                                                                      | Effect on status                                                                                                                                                                    |
| -------------------------- | ----------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- | ----------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| Part 1 replies, Receiver   | `aqua_config.c:318-327` (check and set with extra or too few fields → `format_error`); `:331-336` (11 fields → `format_error`, proof required); `:407-418` (`$2,wrong_device`, `$2,format_error`); `cfg_prod.c:89-91` (`store_failed`)                                              | Matches the app's handling.                                                                                                                                                         |
| A-3 restart timing         | Receiver `app_main.c:998-999`, `RESTART_DELAY_MS` 1000 (`:124`); Repeater FR1 `fr1_target_runtime.c:214` 1 s; Repeater FR2 `fr2_config.h:54` 1 s; Gateway ESP32 `gw_prodcfg.c:18` 1 s after the reply; Gateway FR `fr1_application.c:857-859` 1 s after the reply has left the UART | Firmware restarts about 1 s after the reply. The app's 2 s settle covers this if the reply leaves promptly. Still **BOARD**: measure the gap between reply and restart on hardware. |
| A-2 blank name             | Receiver `aqua_ble.c:513` advertises `SILRX` before setup (`aqua_config.h:15`); Gateway `gw_ble.c:218` `SILGW` before setup                                                                                                                                                         | Confirmed. Still **OPEN** in the app (`device_service_screen.dart:323-328`).                                                                                                        |
| A-4 resent identical set   | Receiver `aqua_config.c:338`: a set on a configured unit returns `already_configured`, not `saved`. The app's `already_configured` branch reads back and accepts a match (`config_link.dart:160-173`)                                                                               | Receiver handled correctly. Wording (A-4) unchanged. Repeater FR2 `saved` behaviour not traced.                                                                                     |
| A-8 / A-9 factory block    | Receiver refuses a set on a factory record with `already_configured` (`aqua_config.c:338`; flag set at boot from `app_main.c:90`). The check reply `$0,not_configured#` (`aqua_config.c:300`) does **not** report the factory record                                                | The number is still made and then burned. The app cannot see the factory block before creating a number. **BLOCKED** on F-1, which must add a factory signal to the check reply.    |
| A-19 / A-21 licence fields | Receiver requires field 8 flag to be `0` or `1` (`aqua_config.c:360-361`), proof 24 hex (`:362-381`), start not after end (`:358`)                                                                                                                                                  | The app should require these from the server, as the doc says. Still **OPEN**.                                                                                                      |
| A-26 11-field sets         | Receiver refuses them (`aqua_config.c:335-336`)                                                                                                                                                                                                                                     | App test `test/ble_config_test.dart:174-177` still asserts an 11-field frame. Still **OPEN**.                                                                                       |
| A-29 factory wording       | Gateway ESP32 has no factory-record code (`gw_prodcfg.c` has none)                                                                                                                                                                                                                  | Decide after the board test.                                                                                                                                                        |

**Not checked in this pass:** Repeater FR1 and FR2 and Gateway FR reply codes (`store_failed`, `busy`, `wrong_device`, `saved` on resend), the Gateway's two-number clear (A-6 and A-7), and the Gateway's proof handling. Firmware test files under `test/host` are a good place to check these next.

## Next steps (ordered)

1. Merge PR #126 (A-16).
2. A-1 (app, one screen): stop using `widget.previousSerial` after the first create.
3. A-5 and A-2 (app, `device_activation.dart` and `device_service_screen.dart`).
4. A-6 and A-7 together (second Reset and its text).
5. A-9 warning text (B option).
6. A-10 and A-12 (pending reports).
7. Board test for A-3, A-22 and A-23.
8. Firmware decision F-1 for A-8.
9. Everything else: SHOULD and LATER items.
