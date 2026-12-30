# App developers: tasks (30-12-2026)

Repo: `lib/`, `test/`, `integration_test/`. Checked against `main` 15a43a5. Evidence and the command list are in COMMAND_MATRIX.md.

## Test results on main

- `flutter test`: 498 passed, 8 skipped, 0 failed (30-12-2026).
- `flutter test test/live_server_test.dart` against the local server (see README): 6 passed, 2 skipped without `LIVE_PUMP`. With `LIVE_PUMP=true`: 7 passed, 1 failed (`pump command: accepted with a command id, then a status`), failing with `409 receiver_offline` because no Receiver is online on the test server.

## Tasks

### APP-1. Server error codes without app text (low)
- Codes with no app text in `lib/`: `secret_unreadable`, `device_not_cleared`, `bluetooth_names_used_up`, `already_reissued`, `device_in_use`. The server sends a `message` for each. Check that the app shows it when a code has no text.
- Done when: each code above shows a clear message in the app (own text or the server message), with a unit test per code.

### APP-2. Clear a record the check reads blank (A4 full fix) (open)
- Problem: the Receiver answers `$1,already_configured#`, then `$0,not_configured#`. The app cannot clear it.
- Needs: FIRMWARE-1 answer and written go-ahead. Do not change the clear gate before that.
- Done when: the firmware answer is recorded in `config-close-30-12-2026/APP_OPEN_ITEMS_30-12-2026.md`, and the change has a unit test for the blank-read case.

### APP-3. Bench checks still to run (open, needs hardware)
- A6: "Reset again" after a Gateway reset (only shown when still held).
- A7: replace proof comes from `device-details`, not the replace answer.
- A8: reply buffer 162 (`configReplyMtu`) covers the Receiver reply of 159 bytes. Measure the Gateway reply too.
- Done when: each check has a bench result in the close document.

### APP-4. Decide Wi-Fi write (0x11) scope (decision)
- Firmware has AQRC 0x11 on 843c0007 (64-byte write). The app and server do not send it.
- Done when: the owner writes yes or no. If yes, a new task is written with the frame layout from firmware `aqua_mgmt.h`.

### APP-5. Decide TX, FR2 and Gateway phone Bluetooth scope (decision)
- Firmware has phone services on TX and FR2 (843c504d) and on Gateway (843c1001, 843c1007, 843c1009). The app has none.
- Done when: the owner writes yes or no per device. If yes, each service gets a task with its frame list (COMMAND_MATRIX G-1, G-2).

### APP-6. Live pump test on a test Receiver (open)
- Run `flutter test test/live_server_test.dart` with `LIVE_PUMP=true` against a test server with a Receiver online (SERVER-10).
- Done when: the pump command test passes and the status poll reaches a final state.

### APP-7. Live test for replace, release, reset (open)
- The app calls `replace-device/`, `release-device/`, `reset-device/`, `recreate-device/`. The live tests do not cover them.
- Done when: a live test per endpoint passes on the test server, covering the `cleared` and `old_unit` cases.

### APP-8. Live test for staff customer write calls (open)
- Writes in `docs/STAFF_CUSTOMERS_API.md` (sites, devices, settings, users, transfer-ownership) are not verified against a live server.
- Done when: the live tests cover each write call and pass on the test server.

### APP-9. Remove dead mismatch branch (A10, cleanup)
- `config_link.dart` `mismatch` is only sent by Gateway and FR2. Check the comment at line 260 still matches firmware.
- Done when: comment matches firmware, no behaviour change, tests unchanged.
