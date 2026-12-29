# Server team: open items (handover)

**Status as of 29-12-2026.** This file is a copy of `docs/team/SERVER.md`, kept for the handover pack. Edit `docs/team/SERVER.md` first, then copy it here (or regenerate the Word file).

For the web server team (`Backend.zip`, 29-12-2026: Django REST, `production/device.py`, `apps/data_api/`, `apps/mqtt/`, `apps/apk/`).

Each item: what is wrong, where, a real example, the fix, how to check it, and what it waits for. Status: **Open**, **Confirm** (probably fine, needs a test or a look), **Blocked** (waits for a decision or another team).

Decisions: see [DECISIONS.md](DECISIONS.md).

Warning: `Backend.zip` contains `Backend/.env`. Do not send that zip outside the team. Build zips only with `deploy/make_source_zip.sh`. See SF-4.

---

## 1. Security and distribution

### SF-4. `.env` in the shared zip (Open, must fix now)

- **Where:** `Backend.zip` contains `Backend/.env`. The build script `deploy/make_source_zip.sh` (lines 9–11) refuses `.env`, `backups/` and dumps, but the zip was made another way.
- **Example:** the zip is sent to a developer outside the team. Anyone with it has the server's secrets.
- **Fix:** rebuild the zip only with `deploy/make_source_zip.sh`. If the zip has already left the team, rotate every secret in `.env` (Django secret key, database password, token signing key, mail and MQTT passwords, and any API key).
- **Check:** `unzip -l` on the new zip shows no `.env`, no `backups/`, no dumps.
- **Note:** the contents of `.env` were not read for this document. Do not paste them anywhere.

### S7. Secret in responses (Confirm, no change expected)

- **Check:** no endpoint returns a device secret except the details the app needs. The device check reply returns the secret to the phone by design (decision D-2 covers the Receiver side).

---

## 2. Configuration (device identity)

These come from the configuration close (29-12-2026). The firmware is already changed.

### S1. Replace does not check the old unit (Open, must fix)

- **Where:** `production/device.py`, lines 674–704 (replace).
- **Example:** technician replaces device `20000003`. The old unit is still registered and was never cleared. The server accepts the replace and gives the new unit's address to the same number. Two units now answer for one number.
- **Fix:** refuse the replace when the old unit is registered and not cleared. Return error code `old_unit_not_cleared` (409). The app then says "Clear the old unit first."
- **Check:** test: replace with a registered, uncleared old unit returns 409 `old_unit_not_cleared`. Replace with a cleared old unit succeeds.
- **Blocked by:** CD3.

### S2. Release trusts the app's `cleared` flag (Open, decision needed)

- **Where:** `production/device.py`, lines 754–772 (release-device).
- **Example:** the app sends `cleared: true` for a unit whose clear reply was lost. The server marks it cleared and returns the number to stock. The unit still holds the old number. A second unit can later get the same number.
- **Fix:** depends on CD1. Recommended (B): accept `cleared: true` only when the app has the unit's `$2,cleared#` reply, and store that result on the server.
- **Check:** test: release with `cleared: true` but no stored clear result is refused.
- **Blocked by:** CD1.

### S3. Reset allowed on a never-cleared unit (Open, decision needed)

- **Where:** `production/device.py`, lines 613–657 (reset).
- **Example:** a unit was never cleared and still advertises `SILRX0004`. Technician resets. The server marks `0004` dead, but the unit keeps advertising it. The number can never be used again.
- **Fix:** depends on CD2. Recommended (B): refuse reset unless the unit was cleared, or the technician confirms the unit is dead and gone.
- **Check:** test: reset of an uncleared unit is refused without the confirmation.
- **Blocked by:** CD2.

### S4. Unreadable secret gives an unhandled error (Open, must fix)

- **Where:** `core/models/encrypted_fields.py`, line 39 (raises `ValueError`).
- **Example:** the stored secret cannot be decrypted (the key changed). The details call fails with an unhandled error. The app shows a generic "server error", and the technician cannot tell the record is unreadable.
- **Fix:** return error code `secret_unreadable` with status 409. The app then shows "The record of this device cannot be read. Contact support."
- **Check:** test: a corrupted encrypted field returns 409 `secret_unreadable`, not 500.
- **Blocked by:** CD4 (recommended: yes).

### S5. Wrong `enc_uid` answer (Confirm)

- **Example:** the server creates details for a unit with a wrong `enc_uid` (for example after a key change). The Receiver refuses it with `$1,format_error#`. The technician sees "the device did not accept the details" with no reason.
- **Fix:** confirm the server's answer for such a unit is correct. The app stops on `format_error` and does not retry (see app A1 and CD6).
- **Check:** reissue of such a unit produces details that the Receiver accepts.

### S6. Bluetooth name reuse after 9999 (Confirm)

- **Where:** the name rule for SILTX and SILRX plus four digits.
- **Example:** the 9999th device is set up. The next device would take `SILRX0000` again. The app finds the old unit's name in the scan and reads the wrong unit.
- **Fix:** recommended (CD5 A): never reuse a name; stop at 9999 and open a new series.
- **Check:** test: the 10000th allocation does not reuse an existing name.

### S8. Release path and `cleared` from the app (Confirm, with S2)

- **Example:** a customer's Gateway is released with `cleared: true`, but the app never called release-device after a clear. The server has no record of the clear.
- **Fix:** confirm the app calls release-device after the clear reply, and the server accepts `cleared` only with that call (CD1).

### S10. Registration, recreate and replace flow not reviewed (Confirm)

- **Where:** `production/device.py`: registration (lines 203–327), recreate (508–606), replace (662–704).
- **Example:** a unit is recreated after a failed registration. The review was not finished; a mismatch with the firmware's `already_configured` and `busy` replies may exist.
- **Fix:** confirm this flow against the firmware replies and report any mismatch.

### S11. Server-only rules and the Bluetooth name migration (Confirm)

- **Where:** server rules I13, I14, I19 (server-only identity rules); migration `0050` (Bluetooth name uniqueness).
- **Example:** the migration does not enforce a unique name, so two units can carry `SILRX0004`, and the app finds the wrong one in the scan.
- **Fix:** confirm the three rules. Confirm migration `0050` makes the name unique. Report any gap.

### S9. Reply wording in the firmware document (Open, document fix)

- **Where:** `REPLY_TO_FIRMWARE_DEVELOPERS_29-12-2026.md` (outside this repo), lines 58–59.
- **Example:** the document says proof is optional and a reversed licence is stored. Both are now refused. A firmware developer may build for the wrong rule.
- **Fix:** say that proof is required and a reversed licence is refused.

---

## 3. Commands, pump and gateway

### SF-1. Gateway commands the Gateway cannot run (Open, decision D4-gateway)

- **Where:** `apps/mqtt/services/commands.py`, lines 29–33 and 84–94. The server publishes `ADD_SOURCE`, `REMOVE_SOURCE`, `FW_UPDATE`.
- **Example:**

  ```
  POST /AQUACOMMUNICA/apk/tank-gateway-command/12/
  {"cmd": "ADD_SOURCE", "args": {"srcUid": "10000001", "srcCls": 1}}
  ```

  The Gateway answers `12 UNKNOWN_CMD`. The command fails with no reason the technician can act on.
- **Fix, option A (remove):** stop publishing the three commands; keep them out of the allowed list. Quick, no firmware work.
- **Fix, option B (keep):** keep them, and refuse them before publishing unless the Gateway firmware supports them. Needs firmware work (Gateway ESP32).
- **Check:** test: the three commands are refused (option A) or published only when the firmware flag is on (option B).
- **Trade-off:** A is quick but the feature waits. B keeps the feature but depends on firmware, and `FW_UPDATE` needs a signed update path.

### SF-2. Level fan-out between tanks (Confirm, test needed)

- **Where:** `apps/mqtt/services/ingest.py`, lines 437–446.
- **Example:** one Gateway serves two tanks. A level reading must update only the tank linked to that Receiver.
- **Fix:** none expected. Add a test with two tanks on one Gateway.
- **Check:** the test shows each tank gets only its own level.

### SF-3. Profile audit entry (Confirm)

- **Where:** `apps/data_api/ble.py`, lines 105–111 (`BleProfileView`).
- **Example:** a profile write is accepted but no audit entry is stored, so support cannot see who changed the pump settings.
- **Fix:** check that each accepted profile write stores an audit entry. Add one if missing.
- **Check:** test: a profile write creates an audit row.

### SF-6. Pump flag (Config only)

- **Where:** `backend/settings.py`, line 109: `PUMP_COMMANDS_ENABLED` (default `False`). Line 113: `RECEIVER_LEVEL_DOWNLINK_ENABLED` (default `False`).
- **Example:** internet pump control is off by default. The app shows the control, and the server refuses it.
- **Fix:** no code change. Turn `PUMP_COMMANDS_ENABLED` on deliberately, after firmware BE-2 is done.

### SF-5. `old_unit` required (Blocked by app release)

- **Where:** site replace endpoint.
- **Example:** an old app build sends no `old_unit`. Every site replace from it fails with 409 `old_unit_not_cleared`.
- **Fix:** make `old_unit` required only after the app that sends it is in every user's hands. Do not do it earlier.
- **Order:** app ships first (PR #161 sends it), then this server change.

### BE-4. Pump commands not in the list (Open, same as SF-1)

- **Where:** `apps/data_api/commands.py`, `COMMANDS` (line 29). Only `PUMP_START` and `PUMP_STOP` are in the list. Gateway commands are in SF-1.

### BE-5. Level fan-out (Confirm, see SF-2)

### BE-7. Retry of commands (App side fixed; server retry not live-tested)

- **Check:** live test of the retry path against `POST /api/v1/devices/{rx}/commands` with `Idempotency-Key`.

---

## 4. Testing and records

- **Live test:** run `test/live_server_test.dart` against the server (`LIVE_ORIGIN`, `LIVE_TOKEN`). Not run for this document.
- **Documents:** update `docs/API.md` when a route or field changes.

## 5. Decisions the server team needs

| Decision | Question | Items |
|---|---|---|
| CD1 | Does the server trust the app's `cleared` flag? (B recommended) | S2, S8 |
| CD2 | Reset of a never-cleared unit (B recommended) | S3 |
| CD3 | Replace of a registered, uncleared old unit (A recommended: refuse) | S1 |
| CD4 | Unreadable secret answer (A recommended: `secret_unreadable` 409) | S4 |
| CD5 | Bluetooth name reuse after 9999 (A recommended: never reuse) | S6 |
| CD6 | Wrong `enc_uid` (A recommended: stop and reissue) | S5 |
| D-4 | `ADD_SOURCE`, `REMOVE_SOURCE`, `FW_UPDATE`: remove or keep with a guard | SF-1, BE-4 |
| D-5 | Delete the stored secret on the phone | APP-C (app) |
