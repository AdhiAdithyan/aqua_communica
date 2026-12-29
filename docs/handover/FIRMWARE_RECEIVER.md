# Firmware team: Receiver (RECEIVER) (handover)

**Status as of 29-12-2026.** This file is a copy of `docs/team/FIRMWARE_RECEIVER.md`, kept for the handover pack. Edit `docs/team/FIRMWARE_RECEIVER.md` first, then copy it here (or regenerate the Word file).

For the Receiver firmware team. Source: `RECEIVER 29-12-2026` in `Firmware codes.zip` (29-12-2026 16:50).

Each item: what the firmware does, where, a real example, the fix, how to check it, and what it waits for. Decisions are in [DECISIONS.md](DECISIONS.md).

Warning: no key values, device secrets or bench keys go into this document or any ticket about these items.

---

## Open

### FW-1. Production Receiver cannot verify server-signed commands (High)

- **Where:** `main/app_main.c:108`: `static const uint8_t s_app_key[AM_KEY_LEN] = BENCH_APP_KEY;`. `components/aqua_mgmt/include/aqua_mgmt.h:15`: "bench builds only".
- **Example:** the server signs a `PUMP_START` frame (AQRC, command `0x01`). The Receiver computes the MAC with the bench key. The MAC does not match, so the Receiver answers `4 BAD_AUTH`. The pump does not start.
- **Fix:** after decision D-1 (how a production Receiver gets its verification key):
  1. Remove `BENCH_APP_KEY` from the production build. Keep it only behind a bench build flag.
  2. Store the production key where D-1 says. Never in source.
  3. Make a production build fail to compile if `BENCH_APP_KEY` is used.
- **Check:** build the production configuration. Send one server-signed `PUMP_START` to a test Receiver. Expect `0 OK` or a valid refusal, not `4 BAD_AUTH`.
- **Blocked by:** D-1.

### FW-2. Device secret returned to any BLE client (High, security)

- **Where:** `components/aqua_config/src/aqua_config.c`, line 318 (`$0,configured,...` reply puts the secret bytes in the reply, in the check path).
- **Example:** a BLE client writes `$0,config_check#` and reads `$0,configured,<UID>,<serial>,<name>,<64 hex>,...`. The 64 hex characters are the secret that proves the unit belongs to the server.
- **Fix:** after decision D-2 (may the secret be read over BLE?):
  - If no (recommended): reply `$0,configured,<UID>,<serial>,<name>,...` without the secret field. Keep the secret in protected storage only.
  - If yes: allow it only in an authenticated session. Design the session first.
  - Coordinate with the app: the app's label flow may use the secret (see app APP-C and D8).
- **Check:** a BLE client reads `config_check` and finds no 64-hex run. A configured Receiver still passes the app's read-back.
- **Blocked by:** D-2.

### FW-3. Name `AQUA-RX` when management is off (Low)

- **Where:** `components/aqua_ble/src/aqua_ble.c`, line 607: `ble_svc_gap_device_name_set(s_mgmt_on ? s_name : "AQUA-RX");`
- **Example:** a Receiver with management off advertises `AQUA-RX`. The app used to ignore it.
- **Status:** the app now accepts `AQUA-RX` (app PR #178). The firmware can stay as is.
- **Optional fix:** use `SILRX` as the off-state name too. Then the app's list needs no special case. Confirm with the app team first.
- **Check:** scan with the app; the Receiver shows in Nearby.

### X1 / RX-D3. Bench UID for a blank unit (Medium)

- **Where:** `components/aqua_mgmt/include/aqua_ident.h`, line 9: with no identity block (all `0xFF`) or a damaged block, the firmware uses bench UID `0x50000001`.
- **Example:** two blank Receivers both report `0x50000001`. Their identities collide on the server. A blank unit can carry a customer's number.
- **Fix:** a blank unit reports no UID. Remove the bench fallback from the production build.
- **Check:** a blank Receiver reports no UID; Give Life writes an identity and then the UID shows.

### F-1. Factory record is not reported by the check (Decision pending, Medium)

- **Where:** `components/aqua_config/src/aqua_config.c` line 300 (check reply), line 338 (refusal `already_configured` with `factory_present`), `main/cfg_prod.c`, `app_main.c` line 90 (flag set at boot).
- **Problem:** a Receiver with an old factory record (AQFI block) refuses a set with `$1,already_configured#` even after a clear. The check reply `$0,not_configured#` does not say the factory record exists.
- **Example:** Give Life creates number `0005`. The set answers `already_configured`. `0005` is reported as failed and deleted on the server. The next try makes `0006`. Numbers are burned.
- **Options:**
  - **A (recommended):** the check reply carries the factory state, for example `$0,not_configured,factory#`. The app can stop before a number is made. Needs an app parser change; old apps must still work.
  - **B:** a separate query command for the factory state. Keeps the check reply unchanged; more work on both sides.
  - **C:** no change. The app stops on `already_configured`. Numbers are still burned, just after the set.
- **Check:** with A, a unit with a factory record answers `not_configured,factory`; the app shows a stop message before any number is created.
- **Blocked by:** decision F-1 (option A, B or C).

### F-3. Profile read returns the active values (Open)

- **Where:** the profile read (`843c0004`, 26 bytes) and the app's settings write.
- **Example:** the Receiver's active run limit is 10 s. The app reads a stale value (5 s), writes it back with a new starter pulse, and the run limit silently drops to 5 s.
- **Fix:** the profile read returns the active values, not the last stored one.
- **Check:** write a profile, read it back, compare with the active run in a test run.
- **Effect on app:** app item A-2 uses it (until then the app shows a warning).

### F-5. True level in a status frame (Open)

- **Where:** the status frame (`rx_frames.dart` reads it; the firmware writes it).
- **Example:** during a pump run the Receiver hides the level, because the status frame does not carry the true level.
- **Fix:** add the true level to the status frame.
- **Effect on app:** app item A-4 uses it. Decision D-3 (app) decides until then.

### Restart timing (Measure, Medium)

- **Facts in source:** the Receiver restarts 1 s after saved or cleared (`app_main.c` lines 998–999).
- **Question:** is "reply has left the UART" a reliable moment? Radio queuing can delay the reply after it leaves the UART.
- **Fix:** measure on the board. If the delay is not reliable, send the reply and restart after a longer wait.

### A-29 gateway factory set (Board test)

- The gateway (not the Receiver) accepts a set on a factory record. The app text still says "tell support". Wait for the board test. Then the app text changes (app section 4).

---

## Done in the latest firmware (29-12-2026)

- A1 (app side): zero and all-F secret refused in Receiver set (`aqua_config.c` line 357).
- X8: no `nvs_flash_erase()` in `RECEIVER/main`.

## Not changed by this document

- Firmware FW-1, FW-2 and X1 remain open until D-1 and D-2 are decided.

## Decisions needed

| Decision | Question | Items |
|---|---|---|
| D-1 | How does a production Receiver get its verification key? | FW-1 |
| D-2 | May the device secret be read over BLE? | FW-2 |
| F-1 option | A, B or C (see above) | F-1 |
