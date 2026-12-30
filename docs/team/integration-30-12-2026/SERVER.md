# Server developers: tasks (30-12-2026)

Repo: `Backend` (the zip as received; it is not in git, see SERVER-6). Route and view paths below are from that tree.

## Test results

- `manage.py test apps` on PostgreSQL 16: 636 tests, 0 failures, 0 errors.
- With `--settings=backend.test_settings` (SQLite): fails at migration `0050_issued_name_unique` (`DO $$` is PostgreSQL only). See SERVER-1.

## Tasks

### SERVER-1. Test settings do not run without PostgreSQL (fix)
- `backend/test_settings.py` docstring says "without PostgreSQL". Migrations `apps/core/migrations/0050_issued_name_unique.py` and `0057_device_name_unique.py` use `DO $$` blocks, so SQLite fails.
- Done when: either the two migrations skip their SQL on non-PostgreSQL engines, or the docstring and `docs/TESTING.md` say PostgreSQL is required. `manage.py test apps --settings=backend.test_settings` then runs, or the docs say it cannot.

### SERVER-2. Stale comment on reset (fix)
- `apps/apk/views/apk/production/device.py`, `ResetDeviceView` docstring (around lines 704 to 709) says the app sends neither `cleared` nor `old_unit`. The app sends `cleared: true` (PR #192).
- Done when: the comment matches the code and the app behaviour.

### SERVER-3. Secrets in Backend.zip (security, now)
- The zip holds `.env`, `DEVICE_SECRET_KEY.md`, and `backups/aqua_20261222_121930.dump` and `aqua_20261223_034227.dump` (database dumps). Contents were not opened for this check.
- Do now: remove these from any zip or share. If the zip has left the company, rotate the values in `.env` and treat the dumps as personal data.
- Warning: do not rotate `BLE_APP_KEY_HEX` alone. The Receiver firmware holds the same key, so a rotation needs a firmware update on every Receiver first.
- Done when: the shared zip has none of these files and the rotation decision is written down.

### SERVER-4. Open answer text: I13, I14, I19 (answer 9)
- Still open in `config-close-30-12-2026/SERVER_TEAM_ANSWERS_30-12-2026.md`.
- Done when: the text is in the server code or docs and the answer is marked done.

### SERVER-5. Confirm the Receiver app key matches (critical)
- Server `BLE_APP_KEY_HEX` must equal the key in Receiver firmware. The key is not in either tree and must not be written in any doc or chat.
- Done when: the key owner confirms in writing that the server key and the Receiver key are the same value, for each production batch.

### SERVER-6. Commit the server tree to git (answer 13)
- The server tree is not committed. Without history, changes cannot be reviewed.
- Done when: the server tree is in the repo, with `.env` and dumps excluded by `.gitignore`.

### SERVER-7. `device-delete/` route is not used by the app (decision)
- `apps/apk/urls.py` has `device-delete/`. The app does not call it.
- Done when: the owner decides remove or keep. If keep, document it in `docs/API.md`.

### SERVER-8. Confirm freshness states (answer 4, No data)
- The app shows "No data" when `state` is `COMM_LOSS` or `WAIT_FRESH`. Confirm the server sets these when a transmitter stops reporting, and keeps `OK` only while data is fresh.
- Done when: a test shows the state change after the transmitter stops, and the result is written in the close document.

### SERVER-9. Bluetooth name reuse after 9999 (confirm)
- Names `SIL....` are unique by `bt_name` (migration 0057). Confirm the behaviour after 9999 issued numbers (`bluetooth_names_used_up`).
- Done when: the server team states the rule in writing.

### SERVER-10. Test Receiver for live pump tests (support)
- Live pump tests need a Receiver online on the test server. Without one the command gets `409 receiver_offline`.
- Done when: a test server with a Receiver is available for APP-6.
