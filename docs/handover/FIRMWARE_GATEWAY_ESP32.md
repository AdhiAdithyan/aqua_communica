# Gateway ESP32 firmware (`gateway_server_fw`)

Package: `GATEWAY ESP32 28-12-2026.zip`, folder `GATEWAY ESP32/`. Source only (not built, not flashed). Config path: `main/gw_prodcfg.c` (the app's `$0`, `$1`, `$2` frames end here), with the back chip (Gateway FR, see `FIRMWARE_GATEWAY_FR.md`) answering for the FR copy. Identity store: `main/gw_portable/gw_idcfg.c`.

The Gateway is two chips: the ESP32 (this package) and the FR chip. The app talks to the ESP32 over Bluetooth. The ESP32 asks the FR chip for its identity and writes or clears both halves. A Gateway can hold a number on each half, so a Reset may need two passes.

## 1. What changed since 22-12-2026

| Change                                                                                                                           | Where                                                         | Effect for the app                                                                                     |
| -------------------------------------------------------------------------------------------------------------------------------- | ------------------------------------------------------------- | ------------------------------------------------------------------------------------------------------ |
| Owner decision A (CFG item 11): a clear that names the ESP32's own copy erases that copy even when the FR holds another identity | `gw_prodcfg.c` (clear, `GWID_RES_WRONG_DEVICE` with own copy) | The app gets `cleared` or `saved` on the first clear. The second Reset clears the FR copy (A-6, A-31). |
| CFG fix 13: a check the back chip does not answer gets `$0,busy#` (was silence)                                                  | `gw_prodcfg.c` (`ST_CHECK` timeout)                           | The app waits 1 s and sends once more, then shows "The device is busy" (`config_link.dart:403`).       |
| The restart is 1 s after the reply (unchanged)                                                                                   | `gw_prodcfg.c:18`                                             | Same as before.                                                                                        |

## 2. Reply paths the app relies on

| App sends                                      | ESP32 path                                                 | Reply                                                                   | Note                                                                                      |
| ---------------------------------------------- | ---------------------------------------------------------- | ----------------------------------------------------------------------- | ----------------------------------------------------------------------------------------- |
| `$0,config_check#`                             | Asks FR, answers from its own copy                         | `$0,configured,...#` / `$0,not_configured#` / `$0,busy#` (no answer)    | Fix 13 added `busy`.                                                                      |
| `$1,config,...#` (set)                         | Asks FR, writes own copy                                   | `$1,saved` / `$1,already_configured#` / `$1,store_failed#` / `$1,busy#` | `already_configured` is still sent from this file (2 places). Trace before you change it. |
| `$2,config_clear,...#` (clear), own copy named | FR clear answers `OK`, `NOT_CONFIGURED`, or `WRONG_DEVICE` | `$2,cleared#` or `saved` after erase                                    | Item 11: `WRONG_DEVICE` with own copy erases own copy.                                    |
| `$2,config_clear,...#`, own copy erase fails   | Any                                                        | `$2,store_failed#`                                                      | Owner decision 8: the own copy could not be cleared.                                      |

## 3. Items to decide or confirm

### 3.1 Split unit: own copy erased while FR keeps its identity (DONE in source, VERIFY)

**Problem:** the Gateway ESP32 and FR can hold different identities (a split unit). Before, a clear that named the ESP32's own copy could be refused, so the number could not be freed.

**Example:** the ESP32 holds `...03`, the FR holds `...07`. Reset is run for `...03`. The FR answers `WRONG_DEVICE`. The ESP32 erases `...03` and replies `cleared`. The FR still holds `...07`. A second Reset for `...07` clears the FR copy.

**Options (owner's decision A is in the source):**

| Option                                          | Pros                                                 | Cons                                                                                            |
| ----------------------------------------------- | ---------------------------------------------------- | ----------------------------------------------------------------------------------------------- |
| A. Erase own copy on `WRONG_DEVICE` (in source) | Frees the first number; the technician is not stuck. | The unit can hold one number on the FR; the second Reset is needed. The app says so (A-7 text). |
| B. Refuse until both halves are cleared         | One Reset is enough to reason about.                 | The first Reset refuses; the technician cannot free the number at all if the FR copy is lost.   |

**Verify:** host test in `test/host/gw_test_prodcfg.c` for the split case; board test (`BOARD_QA.md`, test 4).

### 3.2 A check with a silent back chip now says `busy` (DONE in source, VERIFY)

**Example:** the FR chip is rebooting. The app sends `$0,config_check#`. Before: no reply; the app waits its timeout and stops. Now: `$0,busy#` at once; the app retries after 1 s.

**Check:** the reply has the right sequence number (`s.num = '0'` in the source). Confirm that the app's retry gets a reply and does not read an old one.

### 3.3 `store_failed` and `busy` on the set path (VERIFY)

The set path sends `store_failed` when the back chip does not answer (`gw_prodcfg.c`, the timeout block) and on a failed write. Confirm both in `test/host/gw_test_prodcfg.c`.

**Why it matters:** the app shows "The device rejected the details" for `format_error`, and shows the store message for `store_failed`. A different status for the same fault confuses the technician.

### 3.4 `already_configured` on the ESP32 (VERIFY, feeds A-8 and A-29)

`gw_prodcfg.c` still contains `already_configured` (two places). The Gateway FR no longer refuses a set on a factory-only unit (item 9, option 1; see `FIRMWARE_GATEWAY_FR.md`). Check whether the ESP32 can still send `already_configured` for a factory-only unit. If it can, the app will show the held-identity text (`APP.md` 2.5).

**Example to test:** a Gateway with a factory record and no saved record. Set → expect `saved`, not `already_configured`.

### 3.5 Factory record in the ESP32 (no change needed, decide)

The ESP32 has no factory-record code (`gw_prodcfg.c`); the factory record lives on the FR chip. The app's A-29 text is about the Gateway as a whole, so the check is on the FR side (`FIRMWARE_GATEWAY_FR.md`).

## 4. Restart timing (BOARD)

The ESP32 restarts 1 s after the reply (`gw_prodcfg.c:18`). Measure the gap between the reply and the restart on the board (`BOARD_QA.md`, test 1). If the reply is queued on the BLE stack and not yet sent, the app's 2 s settle may not cover it.

## 5. Host tests and files to check

- `test/host/gw_test_prodcfg.c`: set, check and clear paths.
- `test/host/gw_test_idcfg.c`: identity store.
- `main/gw_portable/gw_idcfg.c`: identity store and the `WRONG_DEVICE` answer.

Run the host tests before and after any change. Keep the reply statuses listed in `README.md`.

## 6. Do not share

`gw_bench_settings.h`, `wifi_local.h`, `sdkconfig` and any key are left out of the package on purpose. The ESP32 build output (`build_esp32`) and the `router_backup` folder are not source; do not use them.
