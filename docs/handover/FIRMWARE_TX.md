# Transmitter firmware (`TX`)

Package: `TX 28-12-2026.zip`, folders `common/`, `hal/`, `transmitter_fr/`, and the Keil project. Source only (not built, not flashed). Advertising and identity: `transmitter_fr/src/tx_application.c`. Config commands: `transmitter_fr/src/tx_config_cmd.c` (the same reply codes as the other units). Config store: `transmitter_fr/src/tx_config_store.c`. Codec: `common/src/config_codec.c` (unchanged since 22-12).

The app does not talk to the TX directly in the normal flow. The app reads and writes the TX identity over Bluetooth during Give Life and Replace. Readings from the TX reach the server through the Gateway. So a TX change affects both the set-up flow and the data path.

## 1. What changed since 22-12-2026

Compared with `ARCHIVE 22-12-2026/TX 22-12-2026.zip` (layout differs; compared by file name):

| Change                                                                                                                                                                                                                                         | Where                                             | Effect                                                       |
| ---------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- | ------------------------------------------------- | ------------------------------------------------------------ |
| Fix 4: a configured identity (production set-up) is advertised first. Before, only a factory record set the advertised UID; a configured unit with no factory record advertised UID `00000000` and its readings were refused.                  | `tx_application.c` (advert start, the T2 comment) | A configured unit is seen by the Gateway with its real UID.  |
| Fix 12: a configured unit stays connectable until its set-up window ends: 2 min after power-on, or 3 min after a save. On disconnect it restarts maintenance advertising inside that window. Before, the first disconnect stopped advertising. | `tx_application.c` (disconnect handler)           | The app's next step (read, then clear or write) can connect. |
| `tx_config_cmd.c` and `config_codec.h`                                                                                                                                                                                                         | —                                                 | Unchanged from 22-12.                                        |

## 2. Fix 4: the advertised UID (VERIFY)

**Example:**
- A TX with no factory record is configured with UID `10000002` (saved, recovered at boot).
- 22-12 build: advert UID `00000000` (no factory record), Gateway refuses the readings.
- 28-12 build: advert UID `10000002`.

**Risk to check:** a TX that had a factory record and is then configured now advertises the configured UID, not the factory UID. Any server record, label or gateway table that still has the factory UID for that unit will not match.

**Options:**

| Option                                          | Pros                                          | Cons                                                                                                              |
| ----------------------------------------------- | --------------------------------------------- | ----------------------------------------------------------------------------------------------------------------- |
| A. Configured first, factory second (in source) | Configured units work with no factory record. | A unit that was factory-configured changes its advertised UID. Server side must accept the new UID for that unit. |
| B. Factory first, configured second             | No change for factory units.                  | A configured unit without a factory record still advertises `00000000`.                                           |

**Recommendation:** A, once the server confirms that a configured UID replaces the factory UID for the same unit. Record that decision in `BACKEND.md`.

**Check:**
- Host test: `transmitter_fr/tests/host/tx_config_tests.c` (add a case: configured, no factory record → advert UID is the configured UID).
- Board test: a TX with no factory record is configured, then read by the app; the Gateway accepts its readings.

## 3. Fix 12: the set-up window (VERIFY)

**Source behaviour:** a configured TX is connectable for 2 minutes after power-on, and for 3 minutes after a save. The disconnect handler restarts maintenance advertising while the window lasts (`ev.now_ms - app->config_boot_ms < cfg_win_ms`).

**Example:** the technician reads the unit (connect 1), then clears it (connect 2). Before fix 12, the first disconnect stopped advertising, so connect 2 failed. Now connect 2 works while the window is open.

**Pros:** the app's read-then-clear and read-then-write flows work. **Cons:**
- Radio on-time for up to 3 minutes after each save. Battery use rises on a unit that is set up often.
- A unit left powered in the window stays connectable for that long. A nearby phone can connect to it during the window.

**Options:**

| Option                                               | Pros                     | Cons                                                           |
| ---------------------------------------------------- | ------------------------ | -------------------------------------------------------------- |
| A. Window as in source (2 min boot, 3 min save)      | Matches the app's flow.  | Battery and reachability inside the window.                    |
| B. Shorter window (for example 60 s after save)      | Less radio time.         | The app's read-then-clear may miss the window on a slow phone. |
| C. Window closes when the app sends a "done" command | Ends the window at once. | New command in the protocol; both sides change.                |

**Recommendation:** A now, measure battery and connect time on the board. Then choose B or C if battery use is a problem.

**Check:**
- Board test: connect at 10 s, 90 s and 150 s after a save; record which connects succeed.
- Battery test: current draw in the window against normal advertising.

## 4. Reply codes (matched, no change)

`tx_config_cmd.c` answers with: `$0,busy#`, `$0,not_configured#`, `$1,busy#`, `$1,checksum_error#`, `$1,format_error#` (4 places), `$1,already_configured#`, `$1,store_failed#`, `$2,busy#`, `$2,format_error#`, `$2,checksum_error#`, `$2,not_configured#`, `$2,wrong_device#`, `$2,store_failed#`. These match the app's handling (`README.md`).

## 5. Restart timing (BOARD)

The TX restart timing is not in the pending list. If the TX restarts after a save or clear, add it to `BOARD_QA.md` test 1 and measure it the same way as the other units.

## 6. Host tests

- `transmitter_fr/tests/host/tx_config_tests.c` covers the config commands. The `_backup_before_*` files in `src/` and `tests/host/` are old copies: do not use them, do not build them.
- Run the host tests before and after any change.

## 7. Do not share

`config/app_config.h` and `config/tx_production_gate.h` may hold production gate values. Check them for key material before the package goes further. Do not add them to any handover.
