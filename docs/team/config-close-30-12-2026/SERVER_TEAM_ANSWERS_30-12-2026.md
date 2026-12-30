# Server team answers: configuration close (30-12-2026)

Reply to `Server team questions 30-12-2026.md`. Checked against the server code that runs now and the app zip of 30-12-2026, 10:08. The server tests pass. Nothing here was tried with a real device or a live app.

## Needed from the app team

| # | Change | Why |
|---|---|---|
| 1 | Send `old_unit` in `apk/replace-device/`, and ask the technician **before** the number is written into the new unit | Today the app sends nothing, so replacing a registered unit always ends in 409 `old_unit_not_cleared`, after the new unit already holds the number |
| 2 | Read `can_replace` and `replace_problem` from `apk/device-details/` before a replace | New. A transmitter that has already sent readings cannot be replaced under the same number (question 5) |
| 3 | Send `cleared: true` in `apk/reset-device/` | Not blocking: the server accepts the call without it (question 4) |
| 4 | Decide "No data" from the server's `state`, not from a fixed 600 s | A transmitter may report less often than every 10 minutes |

`APK_FIXES_30-12-2026.patch` contains 1, 2 and 3. It applies cleanly to the 10:08 code. The Flutter tests were not run with it: please run them.

## Short answers

| Q | Item | Answer |
|---|---|---|
| 1 | Key names | Two differ: `sl_no` (not `serial_number`) and `bt_name` (not `bluetooth_name`). The app already reads these |
| 2 | Replace proof | Not returned by replace. Take it from `device-details`. Same seconds: yes |
| 3 | Release and `cleared` | Option B, done |
| 4 | Reset of a never-cleared unit | Option B, with one exception for the present app |
| 5 | Replace of an uncleared unit | Refused with 409 `old_unit_not_cleared`, done |
| 6 | Unreadable secret | 409 `secret_unreadable`, done |
| 7 | Wrong `enc_uid` | Ask `device-details` again: it is made new for every answer |
| 8 | Bluetooth names | Never reused, stops at 9999 |
| 9 | I13, I14, I19 and migration 0050 | Names are unique. **The three rules cannot be confirmed: send us their text** |
| 10 | Flow against the firmware replies | Reviewed. The one open mismatch is replace (change 1 above) |
| 11 | Secret in responses | Three production calls only |
| 12 | Reply wording | Corrected below |
| 13 | Which tree | `master`, plus changes that are not committed yet |

## Details

### 1. Details and create responses (A12)

`create-device/`, `recreate-device/` and `device-details/` return the same device fields inside `data`:

| You asked for | Server sends |
|---|---|
| `enc_uid`, `proof`, `lic_start`, `lic_end`, `secret_code`, `uid` | The same names |
| `serial_number` | **`sl_no`** |
| `bluetooth_name` | **`bt_name`** |

Also sent: `id`, `device_type`, `validity_from`, `validity_to`, `licence_check_enable`. `lic_start` and `lic_end` are whole UTC seconds. The names will not change.

`device-registration-status/` is different: it uses `serial_number` in the request and in the answer.

### 2. Replace proof (A7)

`replace-device/` returns only `sl_no` and `bt_address`. Take `proof`, `enc_uid`, `lic_start` and `lic_end` from `device-details/`.

A replacement unit gets the same identity as the old one, so the proof is the same too. The proof is made from exactly the `lic_start` and `lic_end` in that answer. Send them unchanged and do not work them out from the dates.

### 3. Release trusts the cleared flag (D1, S2)

Option B. Call `release-device/` with `cleared: true` only after the unit answered `$2,cleared`, or its check shows that it is blank. For a dead or lost unit that the technician confirmed, send `old_unit: "released"`. The server stores which one it was. Without either: 409 `device_not_cleared`.

`cleared: false` alone does **not** mean "dead or lost". It is refused with the same 409.

The server cannot see the Bluetooth reply, so it relies on the app to send `cleared: true` at the right moment only.

### 4. Reset of a never-cleared unit (D2, S3)

Option B, with one exception:

| The app sends | Server |
|---|---|
| `cleared: true`, or `old_unit: "cleared"` | Accepted |
| `old_unit: "released"` (confirmed dead or lost) | Accepted |
| `cleared: false` | 409 `device_not_cleared`, unless the unit was already recorded as cleared |
| Neither field (the 10:08 app) | **Accepted as cleared**, and the audit log says that the app did not state it |

The exception exists because your Reset screen calls the server only after the clear. Please never call it at another time. A unit on a customer or dealer account must be released first (409 `device_assigned`).

### 5. Replace of a registered, uncleared old unit (D3, S1)

Refused with 409 `old_unit_not_cleared`. Send `old_unit: "cleared"` or `old_unit: "released"`. It is needed when `unit_holds_number` in `device-details/` is `true`.

New rule: a **transmitter that has already sent readings** cannot be replaced under the same number. The answer is 409 `transmitter_needs_new_number`, and `device-details/` says it beforehand with `can_replace: false`. A new unit counts its readings from the start again, so the server and the Receiver would ignore them. Set the new unit up with Give Life and replace the transmitter on the site.

### 6. Unreadable secret (D4, S4)

Yes: status **409**, code **`secret_unreadable`**, message "The record of this device cannot be read. Contact support." You get it from `device-details/`, and also when such a device is checked by serial number or put on a site. Lists and readings keep working, and the device can still be released, reset or given a new number.

### 7. Wrong enc_uid (D6, S5)

`enc_uid` is not stored. The server works it out from the UID, serial number and secret for every answer, so calling `device-details/` again is the reissue. Stopping on `$1,format_error#` without a retry is right. If fresh details are refused too, send us the serial number and the firmware version, never the secret. `recreate-device/` gives the unit a new number.

### 8. Bluetooth name after 9999 (D5, S6)

Confirmed. A name is never used again, also not after a reset or delete. After 9999 the server refuses to create the device, with code `bluetooth_names_used_up`. This is counted for each type (SILTX, SILRP, SILGW, SILRX). A new series needs a decision together with the firmware teams, because the units accept only four digits.

### 9. Server-only rules and migration 0050 (S11)

- **I13, I14, I19:** we do not have the text of these rules in the server code or in the documents we hold, so we cannot confirm them. Please send the wording.
- **Migration 0050** makes the name unique in the list of issued numbers. **Gap found and closed:** the device table itself had no such rule. Migration 0057 adds it.
- If a database already holds repeated names, the migration does not create the rule. `manage.py check_device_numbers` reports this. The present database has no problems, but it holds no devices yet: run the command on the live server too.

### 10. Registration, recreate and replace flow (S10)

| Device reply | Meaning | Server call |
|---|---|---|
| `$0,configured` with the expected number | The unit holds it | `device-registration-status/` with `success`: 201, or 200 with `already_registered: true` for a repeat |
| `$0,not_configured` after a set | The unit never took the number | `fail`: the number is deleted. 409 `device_in_use` if it is registered or a unit holds it |
| `$1,already_configured`, same number | Counts as saved | `success` |
| `$1,already_configured`, another number | The unit belongs to another record | None. Clear it first |
| `$1,already_configured`, but the check says blank | An old factory record | None. Stop, as the app does now |
| `$2,cleared` | The unit is blank | `reset-device/`, `release-device/` or `recreate-device/` |
| `$2,wrong_device` | Nothing was cleared | None. Do not report it as cleared |

`recreate-device/` is never refused because `cleared` is missing: the unit is already blank then, and a refusal would leave it without a number. Read `can_recreate` first. 409 `already_reissued` means that the new number is already in use.

The one open mismatch is replace: see change 1 at the top.

### 11. Secret in responses (S7)

Confirmed. `secret_code` is returned only by `create-device/`, `recreate-device/` and `device-details/`, and only to the production role. It is not in the audit log or on the admin page, and it is stored encrypted. `check-device-serial/` returns `encrypted_uuid`, which is encrypted and is not the secret.

### 12. Reply wording (S9)

The server copy of `REPLY_TO_FIRMWARE_DEVELOPERS_29-12-2026.md` is no longer kept. This replaces its lines 58 and 59: **the proof is required, and a licence that ends before it starts is refused.** All units of the final firmware do both.

### 13. Which tree?

Branch `master`. The last commit is `bcb4ddf`, but the answers above also depend on newer changes that run on our test server and are **not committed yet**. Check S1 to S11 against the next commit. Until then, search by name, because line numbers move. In `apps/apk/views/apk/production/device.py`:

| Item | Name |
|---|---|
| Device fields | `device_data` |
| Registration | `DeviceRegistrationView` |
| Recreate | `RecreateDeviceView` |
| Reset (S3) | `ResetDeviceView` |
| Replace (S1) | `ReplaceDeviceView` |
| Release (S2) | `ReleaseDeviceView` |
| Unreadable secret (S4) | `_unreadable` |

No keys in this document.
