# Questions for the server team (30-12-2026)

Context: the server code is `Backend.zip` as received 30-12-2026 (not in git). The app is checked against `main` a41288a. Details are in `SERVER.md` and `COMMAND_MATRIX.md` in this folder. Earlier answers are in `config-close-30-12-2026/SERVER_TEAM_ANSWERS_30-12-2026.md`.

Please answer in writing.

## Q1. Receiver key match (critical)

The server signs Bluetooth frames with `BLE_APP_KEY_HEX`. Receivers check them with their own 32-byte key. Please confirm in writing that the two keys are the same value for each production batch. Do not send the key value; a fingerprint or a batch reference is enough.

Blocks: all signed Bluetooth commands (pump, config, profile). Without it the Receiver answers `BAD_AUTH`.

## Q2. Secrets in Backend.zip (security, now)

The zip holds `.env`, `DEVICE_SECRET_KEY.md` and two database dumps in `backups/`. Please:
- Remove them from any zip that has been shared.
- Confirm whether the zip left the company. If yes, which secrets are rotated?

Warning: do not rotate `BLE_APP_KEY_HEX` alone. Receivers hold the same key.

## Q3. Rules I13, I14, I19

Please send the text of the three server-only identity rules, so the app shows the same wording. Mark answer 9 done when this is in the server docs.

## Q4. "No data" time rule

When a transmitter stops reporting, after how long does the server set state `COMM_LOSS` or `WAIT_FRESH`? The app shows "No data" only from these states. Please confirm the time and that `OK` is kept only while data is fresh.

## Q5. Bluetooth name after 9999

After 9999 names, does the server stop, or reuse a name? Please confirm the rule in writing. The app finds a unit by its name in the scan.

## Q6. Reset of a never-cleared unit

`apk/reset-device/` accepts a reset when the app sends neither `cleared` nor `old_unit`, and records `cleared (not stated by the app)`. A unit that still advertises its number can then be reset. Should the server refuse this unless the unit is cleared, or the technician confirms it is dead (`old_unit: "released"`)?

## Q7. Release with `cleared: true`

Please confirm that `apk/release-device/` with `cleared: true` is refused with `409 device_not_cleared` when the server has no stored clear result. Please send the test that shows it.

## Q8. Wrong `enc_uid` after a key change

If a key change makes `enc_uid` wrong for a unit, the Receiver answers `$1,format_error#` and the technician sees no reason. Should the server check `enc_uid` against the current key before it returns details? If yes, which error code?

## Q9. Registration, recreate and replace

Please review `apk/create-device/`, `apk/recreate-device/` and `apk/replace-device/` against the firmware replies `already_configured` and `busy`. Send any mismatch you find.

## Q10. Route `device-delete/`

The route exists in `apps/apk/urls.py`. The app does not call it. Keep it (and document it in `docs/API.md`) or remove it?

## Q11. Secrets in responses

`device_data` returns `secret_code` and `proof`. Please list every endpoint that returns them, and confirm none other does.

## Q12. Test server with a Receiver

For the live pump test, the app needs a test server with a Receiver online. Otherwise the command gets `409 receiver_offline`. Can you provide one?

## Q13. Commit the server tree

Please put the server tree in git, excluding `.env`, `backups/` and dumps (add them to `.gitignore`). This is needed to review changes. Please send the repo link when done.

## Q14. JSON keys (from the close document, Q1 and Q2)

Please confirm the details and create responses return exactly these keys: `enc_uid`, `proof`, `lic_start`, `lic_end`, `secret_code`, `bluetooth_name`, `uid`, `serial_number`. Confirm whether `apk/replace-device/` returns `proof`, `enc_uid` or the licence seconds. The app takes them from `apk/device-details/` for the new unit.

---

## Answers received 30-12-2026

Source: `SERVER_ANSWERS_INTEGRATION_30-12-2026.md`, checked against `Backend.zip`.

| Q   | Server answer                                                                                              | Status                       |
| --- | ---------------------------------------------------------------------------------------------------------- | ---------------------------- |
| 1   | Not confirmed. Fingerprint command ready (`ble_key_fingerprint`). `BLE_APP_KEY_HEX` not set on test server | Open                         |
| 2   | Zip holds secrets. Product owner: did not leave the company                                                | Closed (no rotation)         |
| 3   | Wording not available; asks for the text                                                                   | Open                         |
| 4   | Limit 600 s or announced next report + 120 s. Product accepted (D4)                                        | Done                         |
| 5   | Never reused; series stops at 9999                                                                         | Done                         |
| 6   | Reset without clear refused (409 `device_not_cleared`)                                                     | Done                         |
| 7   | Release with `cleared: true` accepted; refused without a stored clear                                      | Done, test to run            |
| 8   | `enc_uid` made per answer; 409 `secret_unreadable` if not                                                  | Done                         |
| 9   | Reviewed; replace `old_unit` fixed                                                                         | Done                         |
| 10  | `device-delete/` kept and documented. Product confirmed keep                                               | Done (docs/API.md to update) |
| 11  | Secrets only in three production calls                                                                     | Done                         |
| 12  | Test server with Receiver not available                                                                    | Open                         |
| 13  | In git, uncommitted newer changes; visibility conflict (SERVER-16)                                         | Open                         |
| 14  | `sl_no` and `bt_name` differ from asked names; app already reads them                                      | Done                         |
