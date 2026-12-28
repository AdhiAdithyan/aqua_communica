# Repeater FR2 firmware (`REPEATER FR2`, FR2_R1)

Package: `REPEATER FR2 28-12-2026.zip`, folder `REPEATER FR2/fr2/repeater_fr2/`. Source only (not built, not flashed). Text config path (the one the app sees): `src/fr2_prodcfg.c`, with the header `include/fr2_prodcfg.h`. Restart delay: `config/fr2_config.h:54` (1 s). Identity: `src/fr2_identity.c`. The FR#1 chip answers the binary UART side (see `FIRMWARE_REPEATER_FR1.md`).

## 1. What changed since 22-12-2026

| Change                                                                                                                        | Where                                                     | Effect for the app                                                                        |
| ----------------------------------------------------------------------------------------------------------------------------- | --------------------------------------------------------- | ----------------------------------------------------------------------------------------- |
| Fix 6: the same identity sent again (the first reply was lost) is answered `saved`, not refused. Requires the proof to match. | `fr2_prodcfg.c` (`$1` handler and `FR2_PC_ST_SET_Q` case) | The app's read-back after a lost reply succeeds. This is the A-4 case in the source list. |
| A different identity on a configured unit is still `$1,already_configured#`                                                   | `fr2_prodcfg.c`                                           | Unchanged.                                                                                |
| A wrong proof on a resend is never answered `saved`                                                                           | `fr2_prodcfg.c` (`cfg_proof_check`)                       | Unchanged rule; now checked on the resend too.                                            |

## 2. Reply statuses in the source

From `fr2_prodcfg.c` (counted in this pass):

| Frame                          | Statuses sent                                                                                                                           |
| ------------------------------ | --------------------------------------------------------------------------------------------------------------------------------------- |
| `$0,config_check#`             | `$0,not_configured#`, `$0,configured,...#` (via `reply_configured`), `$0,mismatch#`, `$0,busy#`                                         |
| `$1,config,...#` (set)         | `$1,saved,...#` (via `reply_saved`), `$1,already_configured#`, `$1,checksum_error#`, `$1,format_error#`, `$1,store_failed#`, `$1,busy#` |
| `$2,config_clear,...#` (clear) | `$2,cleared#`, `$2,not_configured#`, `$2,wrong_device#`, `$2,format_error#`, `$2,checksum_error#`, `$2,store_failed#`, `$2,busy#`       |

All of these are in the app's handling (`README.md`). The `mismatch` answer on a check is used when the unit's own half and FR#1 disagree.

## 3. Items to confirm (VERIFY)

### 3.1 Identical resend answers `saved` (DONE in source, VERIFY on host and board)

**Example:**
1. The set is saved on FR#2 and FR#1. The reply is lost on the BLE link.
2. The app reads back: no match, so it sends the same set again.
3. FR#2 sees its own record matches the new set and the proof is correct. It forwards to FR#1.
4. FR#1 already holds the same identity, so FR#2 answers `$1,saved,...#`.

**Risk:** a resend with a wrong proof must not be answered `saved`. The source checks the proof (`cfg_proof_check`). Test it.

**Check:**
- Host test in `tests/host/test_prodcfg.c`: identical resend → `saved`; identical resend with a bad proof → `already_configured`; different identity → `already_configured`.
- Board test: lose one reply (for example disconnect during the reply) and confirm the second set answers `saved`.

### 3.2 `mismatch` on a check (VERIFY)

**Source:** a check answers `$0,mismatch#` when the own half and FR#1 disagree (`fr2_prodcfg.c` around line 459). The app shows "The device answered ..." for an unknown status, but `mismatch` is one the app knows.

**Question:** does the app's check path show a useful message for `mismatch`? Check `config_link.dart` (the check branch) and the text it shows.

**Example:** own half configured `...05`, FR#1 blank. The check answers `mismatch`. What should the technician do: Reset, or Give Life again?

**Options:**

| Option                                                                 | Pros                             | Cons                                                         |
| ---------------------------------------------------------------------- | -------------------------------- | ------------------------------------------------------------ |
| A. Keep `mismatch` and give the app a message that says "Reset Device" | Clear next step.                 | App text change.                                             |
| B. Repair the split in firmware (copy the missing half)                | Technician does not need to act. | Firmware work; the rule for which half wins must be decided. |

**Recommendation:** A now; B only with an owner decision on which half is correct.

### 3.3 Restart after a save (BOARD)

The unit restarts 1 s after `saved` (`p->restart_wanted`, `fr2_config.h:54`). Measure the gap between the reply and the restart (`BOARD_QA.md`, test 1). Fix 6 makes a resend possible after a lost reply, so the restart timing matters more.

## 4. Host tests

- `tests/host/test_prodcfg.c`: the set, check and clear paths. Add the cases in 3.1 and 3.2.
- The `_backup_before_*` files in `src/` and `tests/host/` are old copies: do not use them.

## 5. Do not share

`include/` and `config/` may hold bench or flash layout values. Check them for key material before the package goes further. Do not add them to any handover.
