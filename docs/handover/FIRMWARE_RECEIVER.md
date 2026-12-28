# Receiver firmware (`aqua_receiver`, version 1.2.1)

Package: `RECEIVER 28-12-2026.zip`, folder `RECEIVER/`. Source only (not built, not flashed). Main config code: `components/aqua_config/src/aqua_config.c`. Startup and restart: `main/app_main.c`. Factory and production flags: `main/cfg_prod.c`.

## 1. What changed since 22-12-2026 (config path)

Compared with the 22-12 package (`RECEIVER 22-12-2026 CLEAN no-secrets.zip`):

| Change                                                                            | Where                    | Effect for the app                                       |
| --------------------------------------------------------------------------------- | ------------------------ | -------------------------------------------------------- |
| A `$0,config_check` frame with extra fields gets `$0,format_error#` (was silence) | `aqua_config.c` (Fix 15) | The app never sends such a frame. No change for the app. |
| A `$1` set with 2 to 10 fields gets `$1,format_error#` (was silence)              | `aqua_config.c` (Fix 15) | The app always sends 12 fields. No change.               |
| A `$1` set with 11 fields (no proof) gets `$1,format_error#`                      | `aqua_config.c` (Fix 16) | Matches app PR #134 (A-26).                              |
| The `CFG_REQUIRE_PROOF` branch is removed; proof is always checked when present   | `aqua_config.c`          | Same rule: no set without proof is saved.                |

## 2. F-1: the check does not report the factory record (DECISION PENDING)

**Problem:** a Receiver with an old factory record (AQFI block) refuses a set with `$1,already_configured#`. The check reply `$0,not_configured#` does not say that a factory record exists. The app cannot see the block before it makes a number.

**Evidence (28-12-2026 source):**
- `aqua_config.c:300`: check with no configuration record → `$0,not_configured#`. The `factory_present` argument is not used here.
- `aqua_config.c:338`: `if (rec->configured || factory_present) return "$1,already_configured#"`.
- `app_main.c:90`: `factory_present` set at boot from the AQFI block.

**Example:**
1. Technician runs Give Life on a Receiver with an AQFI block.
2. The app checks: `$0,config_check#` → `$0,not_configured#`.
3. The app makes number `...05` on the server.
4. The app sends the set: `$1,config,...#` → `$1,already_configured#`.
5. The app reports `fail` for `...05`; the server deletes it. The next try makes `...06`.

**Options:**

| Option                                                                        | Pros                                                             | Cons                                                                                                                     |
| ----------------------------------------------------------------------------- | ---------------------------------------------------------------- | ------------------------------------------------------------------------------------------------------------------------ |
| A. Check reply carries the factory state, e.g. `$0,not_configured,factory#`   | The app can stop before it makes a number. This is the real fix. | The app parser must accept the new field. Older apps see an unknown field: check that they still parse `not_configured`. |
| B. A separate query command for the factory state (e.g. `$3,config_factory#`) | The check reply stays the same.                                  | A new command in the protocol on both sides; more test work.                                                             |
| C. Keep as is                                                                 | No firmware work.                                                | Numbers are still burned, just after the set instead of before.                                                          |

**Recommendation:** A. The owner must decide, because it changes the check reply.

**Example of A (for the decision only, not tested):** `$0,not_configured,factory#` on a unit with an AQFI block and no configuration record; `$0,not_configured#` on any other blank unit. The CRC32C value covers the whole reply, so the checksum must be recalculated for the new text.

**Blocks:** app item A-8 (`APP.md` 2.2) and the detection part of A-9.

**Check when done:**
- Host test: a unit with `factory_present = true` and no record answers the new check reply (`test/host/test_config.c`).
- Board test: a Receiver with an AQFI block shows the new reply; the app stops before it makes a number (`BOARD_QA.md`, test 9).

## 3. Restart timing (BOARD)

**Source:** the Receiver restarts 1 s after a saved or cleared reply (`app_main.c:998-999`, `RESTART_DELAY_MS` 1000 at `:124`).

**Question:** does the 1 s start when the reply is queued or when it has left the radio? If it is queued, a slow link could cut the reply.

**Example:** a set is saved, the reply is queued, the radio is busy for 1.5 s; the restart happens before the reply leaves. The app sees no reply, and it reads back after its 2 s settle (`APP.md` 2.4).

**Options:**

| Option                                       | Pros                    | Cons                                      |
| -------------------------------------------- | ----------------------- | ----------------------------------------- |
| A. Restart after the reply has left the link | Reply always delivered. | Needs a "sent" signal from the BLE stack. |
| B. Keep 1 s and rely on the app's 2 s settle | No change.              | Relies on the app's wait.                 |

**Recommendation:** measure first (`BOARD_QA.md`, test 1). Choose A only if the reply is lost in the measurement.

## 4. Reply codes already matched by the app

| Status                                         | Source                  | Notes                                                                                            |
| ---------------------------------------------- | ----------------------- | ------------------------------------------------------------------------------------------------ |
| `$1,checksum_error#`, `$1,format_error#`       | `aqua_config.c`         | Matches.                                                                                         |
| `$2,wrong_device#`, `$2,format_error#`         | `aqua_config.c:407-418` | Matches.                                                                                         |
| `store_failed`                                 | `cfg_prod.c:89-91`      | Matches.                                                                                         |
| `already_configured` on a resent identical set | `aqua_config.c:338`     | The app reads back and accepts a match (`config_link.dart:160-173`). Wording A-4 is an app item. |

## 5. Host tests

- `test/host/test_config.c` covers the config path. Run `tools/run_host_tests.sh`.
- The test logs are in `test/logs_2026-11-12` and `test/logs_2026-11-13`; they predate 28-12-2026, so re-run them.

## 6. Do not share

`main/bench_profile.h` and `main/wifi_local.h` are left out of the package on purpose (the README says so). Do not add them to any handover.
