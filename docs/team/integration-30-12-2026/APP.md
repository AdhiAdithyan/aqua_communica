# App developers: mismatches, issues and tasks (30-12-2026)

Repo: `lib/`, `test/`, `integration_test/`. Checked against `main` a45880b.
Each item: what is wrong, where, an example, the options with pros and cons, the recommendation, what is needed, and when it is done.
Evidence for the Bluetooth and HTTP command rows is in `COMMAND_MATRIX.md`.

## Current test results

Updated 30-12-2026 for main d611645.

- `flutter test`: 501 passed, 8 skipped, 0 failed (after PR #199).
- `flutter test test/live_server_test.dart` against a local server with a seeded parent_user: 6 passed, 2 skipped (pump tests need `LIVE_PUMP=true`). With `LIVE_PUMP=true`: 7 passed, 1 failed, `pump command: accepted with a command id, then a status`, with `409 receiver_offline` because no Receiver is online on that server. This is expected, not an app bug.

---

## APP-1. Server error codes with no app text (low)

**Status (30-12-2026): done.** Texts added in PR #199 (three codes), PR #214 (`old_unit_not_cleared`, `pump_running`) and PR #216 (`already_reissued`, `device_in_use`, `device_type_mismatch`, `number_allocation_failed`, `reissue_open`, `transmitter_needs_new_number`). Product owner approved the texts (D3). Server message still shown for codes without text.

**What.** The app has its own text for pump and Bluetooth codes (`lib/core/api_error.dart`, `_codeTexts`). Originally five codes from the server had none: `secret_unreadable`, `device_not_cleared`, `bluetooth_names_used_up`, `already_reissued`, `device_in_use`. All now have text (see Status).

**Where.** `lib/core/api_error.dart`. Behaviour when a code has no text: the server `message` is shown.

**Example.** `secret_unreadable` (409): the server message is shown as is. If the server message is written for staff, a customer reads it too.

**Options.**
- A. Keep the server message. Pros: no app change, server team controls wording. Cons: English server text may not fit the user; no translation.
- B. Add app text for each code. Pros: consistent wording, can be translated. Cons: two places to change when the server changes a code.

**Recommendation.** B for `device_not_cleared` and `secret_unreadable` (production staff see these). A is fine for the rest.

**Needed.** Nothing. Product owner approved the texts (D3).

**Done when.** Done: every production and pump code the server raises has app text and a test in `test/a6_error_codes_test.dart`.

---

## APP-2. A4: the Receiver cannot be cleared when its check says blank (open, critical for production)

**Status (30-12-2026): blocked by FIRMWARE-1.**

**What.** The check and the set/clear commands read different parts of the Receiver record. A Receiver with an old factory record gets a check answer of "not configured", a set answer of "already configured", and no clear is allowed. The app is stuck.

**Where.** Firmware `components/aqua_config/src/aqua_config.c`:
- line 310: check. Replies `$0,not_configured#` when `!rec->configured`.
- line 348: set. Replies `$1,already_configured#` when `rec->configured || factory_present`.
- line 429: clear. Replies `$2,not_configured#` when `!rec->configured`.

App: `lib/ble/config_link.dart`, `readIdentity` (around line 127) and `_held` (around line 450).

**Example.**
1. Production runs `apk/create-device/`, then sets the identity over Bluetooth.
2. The Receiver answers `$1,already_configured#` (factory record present).
3. The app runs the check: `$0,not_configured#`, so `_held` returns null ("blank").
4. The app shows the "already configured" text, and offers no way to clear. Clear would also answer `$2,not_configured#`.
5. The device cannot be given a number. Each new `apk/create-device/` uses up one serial number.

**Options.**
- A. Firmware: make the check report `already_configured` when `factory_present` is set, so the app sees the real state. Pros: fixes the cause, no app logic change. Cons: firmware release and bench test; devices in the field need the new firmware.
- B. Firmware: let clear (`$2`) remove a factory record. Pros: the app can recover on the spot. Cons: clear would remove a record that the check reads as blank, and a wrong-record clear is possible.
- C. App: send `$2` clear without the check gate when set says `already_configured`. Pros: no firmware change. Cons: the app would clear a record it cannot read; the firmware clear gate at line 429 still refuses it, so this does nothing unless B is also done.

**Recommendation.** A now, because it is correct and blocks nothing else. B only with a written decision from the firmware owner. Do not do C alone.

**Needed.** FIRMWARE-1 answer. Owner decision between A and B.

**Done when.** A bench Receiver with a factory record shows one consistent state on check, set and clear, and the app shows the right text for it. A unit test covers `_held` for the factory case.

---

## APP-3. Bench checks not yet run (open, needs hardware)

Each check needs a physical device. Record the result in `docs/team/config-close-30-12-2026/APP_OPEN_ITEMS_30-12-2026.md`.

### A6: "Reset again" after a Gateway reset
- **What.** After a Gateway reset the app re-checks the device. If the check still finds a number held, the app shows "Reset again".
- **Where.** `lib/features/devices/device_service_screen.dart`, around line 493 (`if (left != null)`).
- **Example.** Gateway reset succeeds; the re-check throws `DeviceMismatch`; the screen must not offer "Reset again".
- **Options.** Keep the current check. Pros: already coded. Cons: only a bench run proves it.
- **Done when.** Bench run: reset with a number still held shows "Reset again"; reset with no number held does not.

### A7: replace proof comes from `device-details`
- **What.** Replace must take its proof from `apk/device-details/`, not from the replace answer.
- **Where.** `lib/data/auth_repository.dart`, `deviceReplaced`, which sends no proof.
- **Done when.** Bench run of a replace shows the server accepts the request with the proof from `device-details`.

### A8: reply buffer size
- **What.** `configReplyMtu = 162` (`lib/ble/config_link.dart:14`). The Receiver reply is 159 bytes. Gateway reply length is not measured.
- **Example.** If the agreed MTU is smaller than 162, the app refuses to read the reply (`config_link.dart:18`), so the set fails at the last step.
- **Options.** Keep 162 and measure. Pros: no change. Cons: Gateway may be longer.
- **Needed.** FIRMWARE-2 measured length.
- **Done when.** Measured Gateway reply length is recorded and fits in 162.

---

## APP-4. Wi-Fi write (0x11): in scope (decided)

**Status (30-12-2026): decided yes (D1).** Not started. Blocked by FIRMWARE-3 (frame spec).

**What.** Receiver firmware has a Wi-Fi write: `AM_CMD_WIFI_WRITE = 0x11`, characteristic 843c0007, 64-byte frame. The app and the server do not send it.

**Example.** A site needs its Receiver on a Wi-Fi network. Today the only way is a separate tool; the app cannot do it.

**Options.**
- A. Out of scope. Pros: no app work; the firmware doc marks it as out of scope. Cons: Wi-Fi setup stays outside the app.
- B. In scope. Pros: one tool for production and staff. Cons: a new signed frame on the server (the server would sign it like AQRC), new screen, new tests, and a password entry the app must handle safely.

**Recommendation.** Not applicable: product owner chose B (D1). Write the frame layout from `aqua_mgmt.h` first.

**Needed.** FIRMWARE-3 frame spec. Scope decided (D1).

**Done when.** Frame spec received, Wi-Fi screen and tests done, checked on a Receiver.

---

## APP-5. TX, FR2 and Gateway Bluetooth: in scope (decided)

**Status (30-12-2026): decided yes (D2).** Not started. Blocked by FIRMWARE-6 (frame lists).

**What.** The firmware has phone Bluetooth services the app does not use:
- TX and FR2: service 843c504d (status 843c2001, command 843c2002, result 843c2003, config 843c2004).
- Gateway: 843c1001 (status), 843c1007 (settings), 843c1009 (senders).

The app talks to these devices only through the production service 843c5052 (identity). Pump control over Bluetooth is for Receivers only.

**Example.** Gateway settings: the Gateway firmware accepts a 178-byte settings write on 843c1007 (AQGW). The app has no code to send it, so staff must use another tool.

**Options.**
- A. Keep as is. Pros: no work. Cons: Gateway and TX settings cannot be changed from the app.
- B. Add a screen per device. Pros: one tool. Cons: significant work and new signed frames. The Gateway settings frame is 178 bytes (AQGW).

**Recommendation.** Not applicable: product owner chose B (D2). Start with FIRMWARE-6.

**Needed.** FIRMWARE-6 frame lists. Scope decided (D2).

**Done when.** Each device has its screen, frames match FIRMWARE-6, tests pass, bench check done.

---

## APP-6. Live pump test on a test Receiver (open)

**Status (30-12-2026): blocked by SERVER-10.** No test server with a Receiver yet (server Q12).

**What.** The pump test (`LIVE_PUMP=true`) fails on a test server without a Receiver: `409 receiver_offline`. The server requires a fresh Receiver status before it queues a command.

**Example.** `POST /api/v1/devices/{uid}/commands` returns `409 receiver_offline` with message "Use Bluetooth next to the Receiver."

**Options.** Run the test on a test server with a Receiver online. Pros: real end-to-end. Cons: needs hardware and a test server.

**Needed.** SERVER-10 test Receiver.

**Done when.** The pump test passes: command accepted, then status poll reaches a final state.

---

## APP-7. Live tests for replace, release and reset (open)

**What.** The app calls `replace-device/`, `release-device/`, `reset-device/` and `recreate-device/`. The live test file does not cover them. The routes exist on the server (checked in the route files); the app has not run against them.

**Example.** `release-device/` with `cleared: true` after a clear reply, and with `old_unit: "released"` for a dead unit. Both must return 200 on the test server.

**Options.** Add live tests. Pros: catches contract drift. Cons: needs a test device with a known state for each case.

**Done when.** One live test per endpoint and per `cleared` / `old_unit` case passes on the test server.

---

## APP-8. Live tests for staff customer write calls (open)

**Status (30-12-2026): partly checked.** Paths and methods match the server. Body fields and live run not done: see APP-10.

**What.** Write calls in `docs/STAFF_CUSTOMERS_API.md` (sites, devices, settings, users, transfer-ownership) are not verified against a live server. Reads are verified.

**Example.** `PUT /api/v1/sites/{id}/settings` with an invalid value: the app must show the server's field error, not a generic one.

**Done when.** Live tests cover each write call, including one validation error, and pass on the test server.

---

## APP-9. Mismatch branch cleanup (A10, cleanup)

**What.** The app handles a `mismatch` reply, but only the Gateway and FR2 send it (`config_link.dart` around line 260).

**Example.** A TX sends `$0,mismatch#` if the firmware changes. The app would show the generic "unexpected reply" text.

**Options.** Keep the branch and note its source. Pros: safe if firmware changes. Cons: dead code for TX and Receiver. Remove it. Pros: less code. Cons: must be restored if firmware adds it.

**Recommendation.** Keep, with the comment updated to say which devices send it.

**Done when.** The comment matches the firmware; behaviour and tests are unchanged.

---

## APP-10. Customer write bodies not checked field by field (open)

**What.** Paths and HTTP methods for the staff and customer writes match the server (checked 30-12-2026). The request body fields were not compared with the server serializers, and the writes have no live test.

**Where.** `lib/data/customers.dart` (POST, PUT, PATCH, DELETE calls) against `apps/data_api/customer_views.py` on the server.

**Example.** If the app sends a field name the server does not accept, the request fails with a validation error, and the app shows the generic text.

**Options.** Compare each body with the server serializer and fix mismatches. Pros: quick, no hardware. Cons: a reading check only. Also run the live tests (APP-8).

**Needed.** The server serializers (the zip is enough).

**Done when.** Each write body is listed with its server fields, mismatches are fixed, and APP-8 live tests pass.

---

## APP-11. Customer transfer code-entry step (done in PR #208, live test open)

**Status (30-12-2026): done in code.** Two steps: `POST .../transfer-ownership/request`, then `.../confirm` with the 6-digit code (`lib/features/auth/transfer_code_screen.dart`, `register_screen.dart`, `customers.dart`). Holder keeps login.

**What.** Transfer needed a code (decision 30-12-2026). The app had only the one-call route.

**Options.** Done as the recommended option A (two routes, one-call removed on server).

**Needed.** Live run against a server with the routes (APP-8 setup).

**Done when.** Live transfer: wrong, expired and reused codes refused; holder keeps login; the one-call route returns 404 or 405.

