# Repeater FR1 firmware (`REPEATER FR1`, FR1_R2)

Package: `REPEATER FR1 28-12-2026.zip`, folder `REPEATER FR1/`. Source only (not built, not flashed). The package holds the FR chip side: `fr1/repeater_fr1/` (application, identity, config store, UART transport) and the shared codec `fr1/common/src/config_uart_codec.c`. Restart after a change: `code/fr1_target_runtime.c` (about line 214).

## 1. What this package contains

The Repeater FR1 talks to its partner chip over UART with binary frames (`AQIQ` query, `AQIW` write, `AQIX` clear, `AQIA` answer). The result codes are defined in `fr1/common/include/config_uart_codec.h`:

| Code                          | Name               | Value |
| ----------------------------- | ------------------ | ----- |
| `CFG_UART_RES_OK`             | OK                 | 0     |
| `CFG_UART_RES_NOT_CONFIGURED` | not configured     | 1     |
| `CFG_UART_RES_ALREADY`        | already configured | 2     |
| `CFG_UART_RES_WRONG_DEVICE`   | wrong device       | 3     |
| `CFG_UART_RES_STORE_FAILED`   | store failed       | 4     |
| `CFG_UART_RES_BAD_FRAME`      | bad frame          | 5     |

**Important:** the app sees text replies (`$0,...#`, `$1,...#`, `$2,...#`), not these binary codes. For a Repeater, the text replies come from the Repeater FR2 package (`fr2_prodcfg.c`, see `FIRMWARE_REPEATER_FR2.md`). This package does not contain the text reply path. Confirm which chip answers the app for a Repeater FR1 before you change anything here.

## 2. What changed since 22-12-2026

Not compared in this pass. The restart at `fr1_target_runtime.c:214` (1 s after a change) is the only item in the pending list for this package.

## 3. Items to confirm (VERIFY)

### 3.1 Restart timing (BOARD)

**Source:** 1 s after a change (`fr1_target_runtime.c:214`).

**Question:** is the 1 s measured from the reply or from the change? If the reply is still queued, the app's 2 s settle may not cover it.

**Check:** measure on the board (`BOARD_QA.md`, test 1), the same way as the Gateway FR (`FIRMWARE_GATEWAY_FR.md`, section 3).

### 3.2 Which result the app gets for each UART result (VERIFY)

**Example:** the FR1 answers `CFG_UART_RES_ALREADY` to a write. The FR2 (text side) must turn that into `$1,already_configured#`. Confirm the mapping in the FR2 source (`fr2_prodcfg.c`, `IDU_RES_ALREADY_CONFIGURED` branch) and in the host test for each code.

**Why it matters:** an unmapped result gives the app no known status, and the app shows "The device answered ...". Map every code in `config_uart_codec.h`.

### 3.3 Factory record (F-1 analogue, VERIFY)

The Receiver's F-1 issue (a factory record refuses a set and the check does not show it) is decided in `FIRMWARE_RECEIVER.md`. Check whether the Repeater FR1 has the same gap: a factory record on the FR1 side, and a check that answers `NOT_CONFIGURED` for it.

## 4. Host tests

- Look for host tests under `fr1/repeater_fr1/tests/` and `fr1/common/tests/` (not checked in this pass).
- Add a test that every `CFG_UART_RES_*` value maps to a text reply.

## 5. Do not share

`code/fr1_bench_config.h` and `code/app_config.h` are in this package. Check them for key material before the package goes further. Do not add them to any handover.
