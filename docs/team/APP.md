# App team: open items

For the mobile app team (`aqua_communica`, Flutter, Android and iOS).

Basis: app `main` at `3802ce8` (29-12-2026, after PR #179). Each item: what is wrong, where, a real example, the fix, how to check it, and what it waits for. Status: **Open** = not done; **Confirm** = done or probably done, not proven; **Blocked** = waits for another team or a decision.

Decisions are listed in [DECISIONS.md](DECISIONS.md). Do not start a blocked item until its decision is recorded there.

---

## 1. Configuration (device identity), Open

These come from the configuration close (29-12-2026). The firmware for all boards is already changed; the app must match.

### A1. Accept an all-zero or all-F secret (Done)

- **Where:** `lib/ble/config_link.dart`, secret check (about lines 442 and 480–481). It accepts any 64 hex digits.
- **Example:** a technician enters 64 zeros for a new transmitter. The app sends it. Every board answers `$1,format_error#`. The user sees "device did not accept the details" after a wait. The server also refuses the secret, so the unit can never be registered.
- **Fix:** before sending, refuse a secret whose 64 digits are all `0` or all `F`. Message: "The secret is not valid. Generate a new one." Send nothing.
- **Check:** unit test: all-zero and all-F secrets fail the check and no frame is written.

### A2. Unreadable Receiver record says "send again" (Done)

- **Where:** `lib/ble/config_link.dart`, `store_failed` text (about line 212).
- **Example:** the Receiver's stored record is damaged. The check gets `$0,store_failed#`. The app says "The device could not store the details. Send again." The technician sends again; the record never becomes readable.
- **Fix:** on a Receiver check answering `$0,store_failed#`, show: "The record of this device cannot be read. Stop here and contact support. Do not configure it." No "send again".
- **Check:** unit test with a `$0,store_failed#` reply: the text has no "send again".

### A3. "Holds two different numbers" shown wrongly (Done, text only)

- **Where:** `lib/ble/device_mapping.dart` (about lines 51–52) and `lib/features/devices/give_life_screen.dart` (about lines 159–160).
- **Example:** a repeater's FR#1 holds number `20000003`, and FR#2 is blank. The app says "The device holds two different numbers. Reset clears one of them… Reset again." There is only one number, so the technician resets twice for nothing.
- **Fix:** show the "two numbers" text only when the device reports two different numbers. When only one copy is held: "The device holds a number that is not yet cleared. Clear it, then configure."
- **Done:** the text now says the number is not yet cleared, true for one or two copies. The app cannot tell one copy from two (the firmware sends only `$0,mismatch#`), so the separate single-copy text needs a firmware reply that says how many copies are held.
- **Check:** widget test `A-7/A3: a number not yet cleared` in `test/give_life_test.dart`.

### A4. Dead-end text on a repeated set (Done)

- **Where:** `lib/ble/config_link.dart`, line 191.
- **Example:** the record is stored but cannot be read back. The app says "The device holds a record the app cannot read or clear… do not send it again." A Clear would work here, but the app offers no way forward.
- **Fix:** when a clear would work, offer the clear step. Keep "do not send it again" only for a record that cannot be cleared at all, and tell the support team.
- **Check:** unit test for both branches.

### A5. A reply other than "configured" is treated as blank (Done)

- **Where:** `lib/ble/config_link.dart`, `_held` (about lines 416–420). It returns null for any status other than `configured`.
- **Example:** the check gets `$0,busy#` during a set. The app treats it as blank and sends the set again, without knowing whether the device already stored it. The device then answers `already_configured`, and the app shows a confusing message.
- **Fix:** only `$0,not_configured#` means blank. For `busy`, `store_failed` or `format_error`, show that status. Do not send the set again without a new check.
- **Check:** unit test: a `busy` read-back never triggers a second set.

### A6. "Reset again" after a Gateway reset (Confirm)

- **Where:** `lib/features/devices/device_service_screen.dart`, about lines 499 and 507.
- **Example:** a Gateway holds two numbers, one in its ESP32 and one in its chip. Reset clears both. The app still says "The device still holds a serial number. Reset again to clear it." The technician resets again for nothing.
- **Fix:** after a Gateway Reset, check both copies. If both are clear, show "Cleared." Say "Reset again" only when a copy is still held after the check.
- **Check:** widget test with both copies clear shows "Cleared".

### A7. Replace: proof from the server's details (Confirm)

- **Where:** `lib/features/devices/device_service_screen.dart` (about line 587); `lib/ble/device_activation.dart` (about lines 72–73).
- **Example:** a Receiver is replaced. The replace answer from the server has no proof. If the app builds the set without a proof, the firmware refuses it, and the replace fails.
- **Fix:** confirm the replace path takes the proof, `enc_uid` and licence seconds from the server's details (create, recreate or details answer), never from the replace answer.
- **Check:** unit test: the set frame for a replace is built from the details response.

### A8. Reply buffer sized for 159 bytes (Confirm)

- **Where:** `lib/ble/config_link.dart`, lines 13–14 (`configReplyMtu = 162`).
- **Example:** a Gateway sends a 160-byte configured reply. If the read buffer is sized for 159 bytes, the last character is cut, the checksum fails, and the app shows "The answer of the device is damaged. Send again."
- **Fix:** measure the real reply length on the bench after the firmware build. Set the buffer to at least that length, with margin.
- **Check:** bench log of the reply length. Record the number in this doc.

### A9. Release before reset of a customer unit (Confirm)

- **Where:** `lib/data/auth_repository.dart` (`releaseDevice`); `lib/features/devices/device_service_screen.dart` (`releaseFirst`, about lines 217–225). The code exists.
- **Example:** a customer's Gateway is reset. The server refuses reset with 409 `device_assigned`. Without the release step, the technician sees "cannot be reset" and no next step.
- **Fix:** none in code. Confirm on a device: release runs first, then reset, and the technician sees the next step.
- **Check:** live test against the server (see APP-G in section 4).

### A10. Unreachable mismatch branch (Open, cleanup, not blocking)

- **Where:** `lib/ble/config_link.dart`, `readIdentity` and `clearIdentity` (the `mismatch` cases). The transmitter never sends `$0,mismatch#`.
- **Fix:** remove the branch for devices that never send it, or add a comment.
- **Check:** analyzer clean; tests unchanged.

### A-12. Gateway retry with the same set time (Done, PR #227)

- **Where:** `lib/ble/config_link.dart`, `writeIdentity` (`_setTimes`).
- **Was:** every try used a new set time. A Gateway whose second chip failed answered `store_failed` every time, and `mismatch` to a check was not sent again.
- **Now:** a retry for the same serial sends the first try's set time. On `store_failed` then `mismatch` to a check, the same set is sent once more. A `mismatch` from `_held` raises `DeviceMismatch`, not the generic text. If it still fails: "The device could not store the details again. Use Reset Device, then send again."
- **Check:** `test/ble_config_test.dart`, "A-12".

### A-14. Receiver 1.2.0 `AQRX-` name (Done, PR #227)

- **Where:** `lib/ble/device_activation.dart` (`bleNameMatches`), `lib/ble/config_link.dart` (`scan`).
- **Now:** `AQRX-<uid>` matches no set-up type. A scan for `SILRX` that sees it reports "This Receiver has old firmware. Update it first." PR #215's acceptance is reversed.
- **Check:** `test/ble_name_alias_test.dart`.

### A11. UID 0 read from a blank Receiver (Done)

- **Where:** `lib/ble/rx_frames.dart` (`rxUid`, `txUid` from bytes 8–15); used in `lib/ble/rx_config.dart` (lines 91, 99) and `lib/ble/rx_link.dart` (lines 106, 112).
- **Example:** a blank Receiver sends UID `0` in its status frame. The app shows "Receiver 0", and a settings screen can send a signed command with UID `0`.
- **Fix:** treat UID `0` as "not configured". Do not use it for any signed command. Note: firmware fallback UID `0x50000001` (X1) also appears on blank units until firmware is fixed.
- **Check:** unit test: UID `0` is "not configured" and blocks signed commands.

### A12. CRC range and JSON key names (Confirm)

- **Where:** `lib/ble/config_frames.dart` (CRC32C of the set frame, about lines 13–28 and 73–88); JSON keys in the details and create responses.
- **Example:** the set frame CRC covers one field too many. Every board replies `checksum_error`; the technician sees a generic failure.
- **Fix:** confirm the CRC covers text up to and including the last comma. Confirm the keys `enc_uid`, `proof`, `lic_start`, `lic_end`, set time match the server.
- **Check:** `test/receiver_vectors_test.dart` and `test/ble_config_test.dart` pass with the firmware vectors.

### A-17 / A-18 status (Done)

A-17: serial format checked before the server is asked (`_find` in `device_service_screen.dart`). A-18: read-back keeps `id`, `uuid`, `enc_uid` (`config_link.dart`). Confirm both on a device.

---

## 2. Pump, levels and settings (Open)

### A-2. Settings save sends profile-read values (Blocked: F-3)

- **Where:** `lib/ble/rx_profile.dart` (`runRxProfile`, `profileBodyWith`); `lib/features/customers/receiver_config_screen.dart` (about line 145).
- **Example:** the Receiver's active run limit is 10 s. The app reads an old profile value (5 s) and writes it back with a new start pulse. The change is lost.
- **Done:** the send dialog warns that values can be old.
- **Fix when F-3 ships:** the read returns the active values; the app then uses them as the base for the write. Until then keep the warning.
- **Check:** after firmware F-3: write, read back, compare.

### A-4. Level hidden during a run (Blocked: F-5 or D-3)

- **Where:** `lib/features/ble/rx_control_screen.dart` (about line 167): level hidden during any run or stop hold.
- **Decision:** D-3 (keep hidden, or show when not stopping).
- **Check:** after decision: screen shows or hides the level as decided.

---

## 3. Alerts, roles and accounts (Open)

### A-12. Child user can reach the Ack button (Done)

- **Now:** child users see the Home tab only (`lib/features/home/home_shell.dart`, lines 96–98). The Ack button is hidden for `childUser` (`canAck`, `lib/features/alerts/alerts_screen.dart`). Test: `test/alerts_ack_role_test.dart`.
- **Check:** keep the test.

### A-13. Password change at first sign-in (Blocked: D-12)

- **Now:** not built. Customers sign in with email and OTP only (PR #109). This applies only if D-12 keeps the emailed password. A new owner or family member gets an emailed password.
- **Do if D-12 = yes:** the server adds a flag; the app adds a "choose a new password" step after first sign-in.
- **Check:** a new family member is forced to choose a password before the Home tab opens.

### A-8. Shared Gateway note (Done)

- **Now:** the site screen note (`lib/features/customers/site_config_screen.dart`, about line 624) says a Gateway sends readings to one Receiver only. Rule: `shareableFor` in `lib/data/customers.dart` (about line 208).

---

## 4. Give Life, release and manual checks

### A-14. Unsent success report (Done, not tested on device)

- **Now:** `PendingReportStore` (`lib/data/given_devices.dart`) keeps a report the server did not get. `_resendPending` in `give_life_screen.dart` sends it when Give Life opens.
- **Check:** unit test for the resend path (none yet).

### A-15. Gateway result code 2 text (Done)

- **Now:** `gatewayResultText` in `lib/core/result_texts.dart`: code 2 is "The Gateway's sender list is full." Test: `test/gateway_result_text_test.dart`.

### A-1. Re-issue sends old serial (Done)

- **Now:** `GiveLifeScreen(previousSerial:)` and `previous: {sl_no}` on `recreate-device/`. Test: `test/http_contract_test.dart`.

### A-3. `device` key on reset and replace (Done, PR #121)

- **Correction:** the server requires `device.sl_no`. The app now sends it. Test: `test/http_contract_test.dart`.

### A-9. Manual checks on hardware (Open)

Run on a Receiver and a production phone:

- START during stop hold and at a full tank: the Receiver's answer is shown.
- Restart during a pump run: "The Receiver is busy: the pump is running or in stop hold. Restart when it is idle."
- Settings write during stop hold: "The Receiver is busy: the pump is running or in stop hold. Try again shortly."
- Reset with a repeater that lost its own copy: listed by its blank name, cleared only after its mismatch.
- Give Life with a pending report: Back is blocked until the report is sent.

### APP-G. Live test of release and old_unit (Open)

- Run `test/live_server_test.dart` against a server with the release and old_unit routes.
- Check: release-device sends `cleared` only after the clear reply; replace sends `old_unit` after the second confirmation.

### APP-C. Delete the stored secret after a set (Blocked: CD8)

- **Where:** secret kept in secure storage on the phone after a set.
- **Example:** the secret stays on the phone after the device is given.
- **Fix when CD8 = yes:** delete it once the label and export are done.

### APP-D. Serial check before assign and replace (Open)

- **Example:** a 15-character serial reaches the server and returns a confusing 404.
- **Fix:** check `ConfigLink.isSerialNumber` before the assign or replace call, as Find does.

### APP-D1. Site device link in the live build (Blocked: CD7)

- **Where:** `lib/data/providers.dart` (about lines 80–84): the device link is a stub in the live build.
- **Example:** Assign or Replace of a Receiver at a customer site cannot confirm.
- **Fix when CD7 = yes:** connect the real device link in the live build.

### Legacy 0x01D9 (Open, cleanup)

- **Where:** `lib/ble/tx_scanner.dart`: old transmitter advert. Keep until no unit in the field sends it, then remove.

---

## 5. Decisions the app team needs

| Decision | Question                                                   | Items         |
| -------- | ---------------------------------------------------------- | ------------- |
| D-3      | Level hidden during a run: keep, or show when not stopping | A-4           |
| D-6      | Gateway checksum vector in app tests                       | A-7 (done)    |
| CD7      | Connect the real device link in the live build             | APP-D1        |
| CD8      | Delete the secret on the phone after a set                 | APP-C         |
| D-11     | Family member acknowledges alerts: no                      | A-12 (done)   |
| D-12     | Password change at first sign-in                           | A-13          |
| CD1–CD8  | Configuration decisions (see DECISIONS.md)                 | A-items above |

## 6. Done before this doc (no action)

A-5 vector tests; A-8 Gateway sharing note; A-14 pending report; A-15 Gateway result text; A-1 and A-3 re-issue and `device` key; A-12 child Ack.
