# Pending work and mismatches, by developer, 28-12-2026

Scope: configuration items (A-1 to A-31 of `APP MISMATCHES - CONFIGURATION - COMPLETE 28-12-2026.md`), the firmware decision F-1, and the board tests. Sections are per owner, so each developer can read only their part.

Sources: app `main`, `Firmware codes.zip` (28-12-2026 packages, source only), `Backend.zip` (truncated; recovered copy), and `docs/mismatch-reports/CONFIG_MISMATCH_DETAIL_28-12-2026.md`.

## 1. Status snapshot

### Merged to `main` (app)

| PR   | Item | What it fixed                                               |
| ---- | ---- | ----------------------------------------------------------- |
| #128 | A-1  | "Next device" no longer resends the old serial              |
| #129 | A-2  | Blank unit can be reset through the server                  |
| #130 | A-5  | Replace confirms the unit it wrote to, not a same-name unit |
| #131 | A-6  | Gateway's second number gets a second Reset                 |
| #132 | A-7  | Two-number text says what Reset does                        |
| #133 | A-9  | Change details warns about old factory records              |
| #134 | A-26 | Proof rule tested and documented                            |

### Open PRs (waiting for your merge)

| PR   | Item | Note                                                                                |
| ---- | ---- | ----------------------------------------------------------------------------------- |
| #126 | A-16 | Re-issue sends only `sl_no`. Security fix; merge first.                             |
| #127 | docs | Detail report and firmware check. Contains the detail document this file refers to. |

### Still pending

| Item                              | Owner                    | Blocked by                    |
| --------------------------------- | ------------------------ | ----------------------------- |
| A-8 factory block burns a number  | Firmware (F-1), then App | Firmware decision F-1         |
| A-3 / A-30 restart wait           | Board test, then App     | Measurement on hardware       |
| A-22 blank-check wait             | Board test               | Verify only                   |
| A-29 factory wording              | App                      | Board test and gateway item 9 |
| A-1 server repeat guard           | Backend                  | Decision (optional)           |
| A-13, A-15, A-18                  | Backend                  | Decisions (optional)          |
| The app items listed in section 2 | App                      | Nothing; can be done now      |

---

## 2. App developer (Flutter, `aqua_communica`)

### 2.1 Merge the open PRs

**Item:** #126 (A-16) and #127 (docs).

**Why:** #126 stops the full old identity, including `secret_code`, from being sent on the re-issue call. The server reads only `sl_no`. Until it is merged the secret still travels to the server.

**Example:** `recreate-device/` body before: `previous: {sl_no, uid, secret_code, enc_uid, proof, ...}`. After: `previous: {sl_no: "202611GW00000003"}`.

**Pros:** removes an unneeded secret from the network. Small, tested.
**Cons:** none found.

**Status:** open. Merge.

### 2.2 A-10: a 404 success report is resent forever

**Problem:** the server answers 404 `device_reset` when a success report arrives for a number that was reset. The app keeps the report and resends it each time the screen opens, with the same message.

**Example:** technician gives life to `...05`, the server marks `...05` reset, the report then gets 404. Every opening of Give Life shows "The server did not get the report".

**Where:** `_resendPending` and `_sendReport` in `lib/features/devices/give_life_screen.dart` (both keep the report on any error).

**Options:**

| Option                                                                                             | Pros                                         | Cons                                               |
| -------------------------------------------------------------------------------------------------- | -------------------------------------------- | -------------------------------------------------- |
| A. On 404 with code `device_reset`, drop the pending report and tell the user the number was reset | Stops the loop. Matches the server's answer. | The phone forgets a report; the user must be told. |
| B. Keep resending                                                                                  | Nothing lost.                                | Never succeeds; the message repeats forever.       |

**Recommendation:** A.

### 2.3 A-11: an interrupted Reset is lost

**Problem:** after the device is cleared, the server call fails and the user leaves the screen. The cleared serial lives only in screen state. Next time the unit is blank, the app says "no number" and the server is never told.

**Example:** unit cleared, server call times out, technician closes the screen. Opening Reset again finds a blank unit.

**Where:** `_runReset` in `device_service_screen.dart` (`_cleared` is screen state only).

**Options:**

| Option                                                                                                           | Pros                        | Cons                                                      |
| ---------------------------------------------------------------------------------------------------------------- | --------------------------- | --------------------------------------------------------- |
| A. Store the pending reset on the phone (same pattern as the pending report) and resume it when the screen opens | Works after the app closes. | Storage code; must handle a unit cleared by someone else. |
| B. Ask the technician to scan again; a blank unit whose serial the server still lists is now reset (A-2 path)    | No storage.                 | Relies on the technician to re-scan.                      |

**Recommendation:** B now (it works after A-2), A later if field reports show it is needed.

### 2.4 A-12: success report is only kept after it fails

**Problem:** the device is saved on the phone, but the success report is kept only when sending fails. If the app closes before the server answers, nothing says the report is still owed.

**Example:** unit shows "On the device", the phone is closed during the report call. The server never learns the number, and no pending record exists.

**Where:** `_sendReport` and `_keepPending` in `give_life_screen.dart`.

**Options:** save the pending report before sending; remove it on success.
**Pros:** survives a closed app. **Cons:** one extra storage write per device.

**Recommendation:** do it. Small change.

### 2.5 A-13: a created number is stranded when the screen closes

**Problem:** the server creates a number (`create-device`) and the app holds it only in `_created`. If the technician leaves before the unit is written, the number stays STOCK on the server and is never reported.

**Example:** server creates `...12`, technician closes the screen before writing. `...12` is registered to nobody.

**Where:** `_create` in `give_life_screen.dart`.

**Options:**

| Option                                                                          | Pros                           | Cons                                                     |
| ------------------------------------------------------------------------------- | ------------------------------ | -------------------------------------------------------- |
| A. Store the created number on the phone until it is written or reported `fail` | Recoverable on the next visit. | Same storage as 2.4.                                     |
| B. Server expires unused STOCK numbers (backend item, section 4)                | Cleans everything.             | Policy decision; risk of expiring a number still in use. |

**Recommendation:** A now; B is a backend decision.

### 2.6 A-14: a reset number is refused with no next step

**Problem:** the unit holds a number the server marked reset. The text says "give the device a new number", but Give Life stops before it can do that.

**Example:** unit holds `...05` (reset on the server). Give Life shows "This number was reset and is not valid any more..." and nothing else.

**Where:** `deviceDetails` in `lib/data/auth_repository.dart` (message), `_heldState` in `give_life_screen.dart` (rethrows).

**Options:** use the source text "This number was reset. Give the device a new number with Give Life." Let Give Life clear the unit, after the technician confirms, and create a new number.
**Pros:** a real next step. **Cons:** creates a number for a unit the server says is reset; the clear must be confirmed first.

**Recommendation:** do the text now; the flow change after the text.

### 2.7 A-15: Reset on a site or dealer device has no next step

**Problem:** Reset refuses a device that belongs to a user or dealer, and gives no way forward.

**Example:** a unit on a customer site. Reset says "belongs to a customer or dealer and cannot be reset from the app."

**Where:** `_find` in `device_service_screen.dart`.

**Options:** for a tank-linked device, say "Remove it from the tank first." For an assigned device, say "Ask the server admin to unassign it." The server already says the tank message (backend `device.py:574-578`).
**Pros:** clear, matches the server. **Cons:** the assigned case still needs an admin.

**Recommendation:** do it.

### 2.8 A-17: serial format is not checked before the lookup

**Problem:** "GW123" is sent to the server and the answer comes back only after a wait.

**Example:** technician types `gw123`. The server answers 404 after the wait.

**Where:** `_find` in `device_service_screen.dart`. The serial rule already exists in `config_link.dart` (`_serial`).

**Options:** check the format before the lookup, using the same rule (YYYYMM, type code, 8 digits).
**Pros:** instant feedback. **Cons:** the rule must match the server's serial rule.

**Recommendation:** do it, sharing the rule with `config_link.dart`.

### 2.9 A-18: read-back loses the server's id, uuid and enc_uid

**Problem:** after the unit is read back, the given device keeps only what the unit reports. The label and the export lose `id`, `uuid` and `enc_uid`.

**Example:** the printed label has no UUID row after a read-back, even though the server sent one.

**Where:** `_identityOf` in `lib/ble/config_link.dart` (returns `id: 0`, no uuid, no enc_uid); `writeAndReadBack` in `device_activation.dart` returns that value.

**Options:**

| Option                                                                                      | Pros                       | Cons                  |
| ------------------------------------------------------------------------------------------- | -------------------------- | --------------------- |
| A. Keep the server's `id`, `uuid` and `enc_uid`; replace only the fields the unit confirmed | Label and export complete. | Two sources to merge. |
| B. Backend adds `uuid` (section 4)                                                          | One source of truth.       | Server change.        |

**Recommendation:** A now.

### 2.10 A-19 and A-21: licence fields are guessed, and the flag cast is brittle

**Problem (A-19):** when the server omits `lic_start`, `lic_end` or the flag, the app works them out from the dates or uses 0. The proof then fails after the destructive step.

**Problem (A-21):** `licence_check_enable` is cast as a number. A JSON boolean throws.

**Example (A-19):** server sends a proof for flag 1 without the flag. App sends 0. The unit refuses the set after the number was used.

**Where:** `device_activation.dart` (`CreatedDevice.fromJson`, the flag line); `config_link.dart` (`_licenceSeconds`).

**Options:** when a proof is present, require flag, start and end; refuse otherwise. Accept `0`, `1`, `true`, `false`.
**Pros:** nothing is guessed. **Cons:** refuses a device the server could have configured with its own dates.

**Current risk:** the backend always sends the three fields with an int flag (`device.py:47-51`). This is a guard for the future, not a live bug.

**Recommendation:** do both; small changes.

### 2.11 A-20: read-back compares dates, not seconds

**Problem:** the proof is made from the seconds. The read-back compares date text, so two units with the same date but different seconds pass.

**Example:** two units with validity `2026-11-12` but different `lic_start` seconds compare equal.

**Where:** `CreatedDevice.matches` in `device_activation.dart`.

**Options:** compare `licStart` and `licEnd` in seconds once the read-back keeps them (depends on 2.9).
**Recommendation:** after 2.9.

### 2.12 A-22: wait after "not configured"

**Status:** appears done. `readIdentity` does not wait and `clearIdentity` returns at once on `not_configured` (`config_link.dart`).
**Action:** board test to confirm a blank check is quick (section 5).

### 2.13 A-23: a lost "saved" reply, then a retry

**Problem:** the set was saved but the reply was lost. The retry reads the unit first (good), but the unit may still be restarting, so the read fails with "link failed" although the unit saved.

**Example:** set saved, reply lost, screen retries 1 s later, unit restarts for about 1 s, read fails.

**Options:** on a read failure right after a write, wait and read once more, then tell the user to check the unit.
**Pros:** handles the restart. **Cons:** longer wait on real failures.

**Recommendation:** do it after the board measurement (section 5).

### 2.14 A-24: messages do not list the possible causes

**Problem:** "format does not match" covers several different causes.

**Example:** a reversed licence range and a wrong proof both show "format does not match".

**Where:** `config_link.dart` (the `format_error` branches, `readIdentity` and `writeIdentity`).

**Options:** list the likely causes in each text; remove branches the Receiver never uses.
**Recommendation:** do it together with A-3 (the texts change together).

### 2.15 A-25: iOS identifiers change per phone

**Problem:** on iOS the Bluetooth identifier differs between phones. The app's address-based "replaced" check can mark a working unit as replaced.

**Example:** unit A stored with the iPhone's identifier. A second iPhone scans the same unit with a different identifier: the unit looks "replaced" or missing.

**Where:** `isReplaced` in `device_activation.dart`; the address comparison in `device_service_screen.dart`.

**Options:** on iOS, match by serial instead of address.
**Pros:** correct on iOS. **Cons:** needs a connect to read the serial; more work per check.

**Recommendation:** do it only if iOS is a supported platform for this flow. The `ios/` folder exists, so decide that first.

### 2.16 A-27 and A-28: demo data does not match the real server

**Problem (A-27):** the demo serial is `$code + date + n` and the UID is `'1000$n'`. The real serial is 16 characters and the UID is 8 hex.

**Problem (A-28):** the demo reset frees the number, so a reset number can be reused. The server refuses it.

**Where:** demo `createDevice` and `resetDevice` in `lib/data/auth_repository.dart`.

**Recommendation:** fix both together; low risk, demo only.

### 2.17 A-4: mismatch wording

**Problem:** the mismatch text says "Clear it or use Reset Device". The source list asks for: "The device holds a different number. Use Reset Device, then give it the new number."

**Where:** `config_link.dart` (`writeIdentity`, `already_configured` with a different held identity).

**Recommendation:** use the source text. One line.

---

## 3. Firmware developer

### 3.1 F-1: a factory record must be reported by the check (decision pending)

**Problem:** a Receiver with an old factory record (AQFI block) refuses a set with `$1,already_configured#` even after a clear. The check reply `$0,not_configured#` does not say the factory record exists. So the app creates a number, the set is refused, and the number is burned.

**Evidence:** `RECEIVER_28-12-2026/RECEIVER/components/aqua_config/src/aqua_config.c:300` (check reply), `:338` (refusal with `factory_present`), `main/cfg_prod.c` and `app_main.c:90` (flag set at boot).

**Example:** Give Life on the unit creates `0005`. The set answers `already_configured`. `0005` is reported `fail` and deleted on the server. The next try makes `0006`.

**Options:**

| Option                                                                                                              | Pros                                                  | Cons                                                        |
| ------------------------------------------------------------------------------------------------------------------- | ----------------------------------------------------- | ----------------------------------------------------------- |
| A. Check reply carries the factory state, for example `$0,not_configured,factory#`                                  | The app can stop before the number is made. Real fix. | App parser change; older apps must still work.              |
| B. Separate query command for the factory state                                                                     | Keeps the check reply unchanged.                      | New command in the protocol; more work on both sides.       |
| C. Keep as is; app stops on `already_configured` (interim option for A-8 in `CONFIG_MISMATCH_DETAIL_28-12-2026.md`) | No firmware work.                                     | Numbers still burned, just after the set instead of before. |

**Recommendation:** A. Decision needed from the owner (the source list says "decision pending").

**Blocks:** A-8 (app) and the detection part of A-9.

### 3.2 A-29: gateway accepts a set on a factory record (after the board test)

**Problem:** the gateway now accepts a set on a unit with a factory record (item 9, option 1). The app still says "tell support" in that case.

**Example:** technician gives life to a gateway with a factory record; the set is saved; the app still shows the old "tell support" text.

**Options:** after the board test, remove the wording, or keep it only where a unit still refuses.
**Recommendation:** wait for the board test. Then the app text change (section 2).

### 3.3 Reply codes not yet traced

**Problem:** the firmware check (`CONFIG_MISMATCH_DETAIL_28-12-2026.md`, firmware section) traced the Receiver's reply codes. Not yet traced: repeater FR1 and FR2, gateway FR, and the gateway's clear path.

**What to check:**
- Repeater FR2: a resent identical set answers `saved` (source list A-4). Confirm in the source.
- Gateway FR and ESP32: `busy`, `wrong_device`, `store_failed`, `saved` on resend.
- Gateway two-number clear (A-6 and item 11): the ESP32 clear leaves the FR copy. Confirm the reply to the second clear.

**Why it matters:** the app now handles these codes the same way for every unit. A different code on one unit shows as "The device answered ..." and stops the step.

**Recommendation:** trace these in `test/host` and note any difference in the firmware check document.

### 3.4 Restart timing: source confirmed, board to measure

**Facts in source (28-12-2026):** Receiver 1 s after saved or cleared (`app_main.c:998-999`); Repeater FR1 1 s after a change (`fr1_target_runtime.c:214`); Repeater FR2 1 s (`fr2_config.h:54`); Gateway ESP32 1 s after the reply (`gw_prodcfg.c:18`); Gateway FR 1 s after the reply has left the UART (`fr1_application.c:857-859`).

**Question for firmware:** is "reply has left the UART" a reliable moment? Radio queuing can delay the reply after it leaves the UART.

**Recommendation:** confirm the gateway FR timing on the board (section 5).

---

## 4. Backend / server developer

The backend source is `apps/apk/views/apk/production/device.py` (Backend.zip, recovered copy).

### 4.1 Repeat old serial from a different unit (A-1, server side)

**Problem:** a second re-issue of an old serial returns the same new device (`device.py:482-488`). The app fix (merged, #128) stops the app sending it, but any client or any repeat from another unit still gets the same number.

**Example:** unit A re-issued `...03` to `...10`. Unit B, through any client, sends `previous: ...03` and receives `...10`. Both units now have one identity.

**Options:**

| Option                                                                                                                                  | Pros                        | Cons                                                                  |
| --------------------------------------------------------------------------------------------------------------------------------------- | --------------------------- | --------------------------------------------------------------------- |
| A. Refuse a repeat unless it comes from the same user and the same Bluetooth unit                                                       | Stops the duplicate.        | Needs the Bluetooth address on the call, which the API does not send. |
| B. Refuse any repeat after the first success; keep the idempotent answer only for a repeat whose answer was lost, within a short window | Keeps the lost-answer case. | Window and rule need a decision.                                      |
| C. Keep as is; rely on the app                                                                                                          | No change.                  | Any other client still duplicates.                                    |

**Recommendation:** B, with the window decided by the owner.

### 4.2 Stranded STOCK numbers (A-13, server side)

**Problem:** a number created by `create-device` stays STOCK until a `fail` report deletes it (`device.py:296-299`). A number that is never written and never reported stays forever.

**Options:** expire unused STOCK numbers after N hours (policy decision). Risk: expiring a number a technician is still writing.
**Recommendation:** owner decides N; the app fix (section 2.5) handles most cases first.

### 4.3 Assigned device reset (A-15, server side)

**Problem:** Reset refuses a device assigned to a user or dealer (`device.py:569-573`) with no step to follow. A tank-linked device has its message (`device.py:574-578`).

**Options:** an admin unassign path, or keep the refusal and let the app say "ask the server admin".
**Recommendation:** keep the refusal; the app text covers it (section 2.7). An app self-service unassign needs a new endpoint and a permission rule.

### 4.4 uuid in device data (A-18, server side)

**Problem:** `device_data` (`device.py:31-52`) has no `uuid`. The app's model has the field and shows it when present.

**Options:** add `uuid` to `device_data`. Pros: one source. Cons: server change and a migration check if the field is new.
**Recommendation:** decide with the label owner; the app works without it.

### 4.5 Success report after reset (A-10, server side)

**Problem:** a success report for a reset number returns 404 `device_reset` (`device.py:218-224`). The app now drops it (section 2.2, once done).

**Options:** keep 404 (the number is dead, and the report is wrong); or return 200 with `reset: true` so the app does not need the special case.
**Pros of 200:** simpler client. **Cons:** hides a real error from other clients.
**Recommendation:** keep 404; the app handles it.

### 4.6 Backend text for reset-device-type 404 (A-14)

**Problem:** `device-details` on a reset device returns 404 with code `device_reset` and the message "Device not found." The app builds its own text.

**Options:** add a server message such as "This number was reset" so any client can show it.
**Recommendation:** optional; the app text covers it.

### 4.7 Backend evidence

- `Backend.zip` is truncated (no end-of-central-directory). 455 files were recovered from the local headers. The recovered copy includes `.env`; it was not read and must not be shared.
- All six endpoints in the source list exist in `device.py`.

---

## 5. Board and QA

These need real hardware. Nothing else can close them.

| Test                             | Items             | Pass condition                                                                                     |
| -------------------------------- | ----------------- | -------------------------------------------------------------------------------------------------- |
| Restart gap                      | A-3, A-30         | Measure from the reply to the restart on each unit. If the gap is larger than 2 s, raise `settle`. |
| Blank check speed                | A-22              | A blank check returns at once (no 2 s wait).                                                       |
| Lost saved reply                 | A-23              | Read-after-write works after a restart; if not, the wait from the restart test is applied.         |
| Gateway second number            | A-6               | Reset, then the second Reset clears the FR copy; server reset happens twice.                       |
| Replace with two same-name units | A-5               | The unit written to is confirmed; the app refuses when it cannot tell them apart.                  |
| Re-issue sends only serial       | A-16 (after #126) | Request body has only `sl_no` in `previous`.                                                       |
| Next device after re-issue       | A-1               | Second create has no `previous`.                                                                   |
| Blank unit reset                 | A-2               | A unit cleared to its blank name can be reset.                                                     |
| Factory-record warning           | A-9               | The warning shows before a change.                                                                 |
| Two numbers text                 | A-7               | The text matches what Reset does.                                                                  |

Each PR's test plan lists the same checks; the box is still unticked.

---

## 6. Documentation

- `docs/mismatch-reports/CONFIG_MISMATCH_DETAIL_28-12-2026.md` (PR #127): detail per item and the firmware check. Update the statuses after the merges above. The statuses in that document are as of before #128–#134.
- `docs/API.md`: the proof rule is now stated (#134). Other API notes for the reset and report 404 cases are not yet written.

---

## 7. Order of work

1. Merge #126 (security) and #127 (docs).
2. App: 2.2 (A-10), 2.4 (A-12), 2.6 (A-14 text), 2.7 (A-15), 2.8 (A-17), 2.9 (A-18 option A), 2.10 (A-19, A-21), 2.16 (A-27, A-28), 2.17 (A-4 text).
3. Board tests from section 5 (A-3, A-22, A-23, A-30).
4. Firmware: decide F-1 (3.1), then trace the reply codes (3.3).
5. App after F-1: A-8 detection, A-9 detection, A-23 and A-3 values from the board.
6. Backend decisions: 4.1 (window), 4.2 (N), 4.4 (uuid).
