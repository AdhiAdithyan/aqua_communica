# Handover: configuration mismatches and open issues, 28-12-2026

This folder gives each developer the part of the configuration mismatches that they own. Read your file first. Each file is self-contained: what the problem is, where it is in the source, an example, the fix options with pros and cons, and what to check before you close it.

| File                                                   | Owner                                              | What it covers                                                               |
| ------------------------------------------------------ | -------------------------------------------------- | ---------------------------------------------------------------------------- |
| [APP.md](APP.md)                                       | Flutter app (`aqua_communica`)                     | Merged items, open app items, what waits on firmware or the board            |
| [FIRMWARE_RECEIVER.md](FIRMWARE_RECEIVER.md)           | Receiver firmware (`aqua_receiver`, 1.2.1)         | F-1 factory block, check reply, restart timing                               |
| [FIRMWARE_GATEWAY_ESP32.md](FIRMWARE_GATEWAY_ESP32.md) | Gateway ESP32 firmware (`gateway_server_fw`)       | Split-unit clear, check `busy`, `store_failed` paths                         |
| [FIRMWARE_GATEWAY_FR.md](FIRMWARE_GATEWAY_FR.md)       | Gateway FR chip firmware (`gateway_fr`)            | Factory-record rule (item 9), restart after reply, safe-mode identity frames |
| [FIRMWARE_TX.md](FIRMWARE_TX.md)                       | Transmitter firmware (`TX`)                        | Configured UID in the advert, connectable set-up window                      |
| [FIRMWARE_REPEATER_FR1.md](FIRMWARE_REPEATER_FR1.md)   | Repeater FR1 firmware (`REPEATER FR1`, FR1_R2)     | Reply codes not traced yet                                                   |
| [FIRMWARE_REPEATER_FR2.md](FIRMWARE_REPEATER_FR2.md)   | Repeater FR2 firmware (`REPEATER FR2`, FR2_R1)     | Identical resend answers `saved` (fix 6), mismatch check                     |
| [BACKEND.md](BACKEND.md)                               | Server (`apps/apk/views/apk/production/device.py`) | Repeat re-issue, stranded STOCK numbers, reset messages                      |
| [BOARD_QA.md](BOARD_QA.md)                             | Board and QA                                       | Tests that need real hardware                                                |

## Sources

- App: `main` of `aqua_communica` (merged through PR #154).
- Firmware: `Firmware codes.zip`, the six 28-12-2026 packages (README in the zip: source only, not built, not flashed, host tests only). The `ARCHIVE 22-12-2026` folder is old and was used only to see what changed.
- Backend: `Backend.zip`, which is truncated. 455 files were recovered from the local headers. Paths below are relative to `apps/apk/views/apk/production/device.py` in the recovered copy.
- Source document: `APP MISMATCHES - CONFIGURATION - COMPLETE 28-12-2026.md` (Desktop). Item numbers A-1 to A-31 and F-1 come from it.

## Status key

- **MERGED**: the app change is on `main`. Still check it on a board.
- **OPEN**: no change yet.
- **BLOCKED**: waits on a decision named in the file.
- **BOARD**: needs real hardware; source alone cannot close it.
- **VERIFY**: the source shows the behaviour, but no test or board run has confirmed it.

## Rules for everyone

- Do not share `.env`, `wifi_local.h`, `gw_bench_settings.h`, `bench_profile.h`, `sdkconfig`, or any key or secret from the packages or the backend. The firmware README says these were left out on purpose; keep it that way.
- Every create number is used up. Never test on a live number. Use a bench unit and the demo or host tests.
- A change to reply codes, frame layout or proof rules is a protocol change. Tell the app developer before merging, and update `docs/API.md` on the same change.
- Firmware is not built or flashed by this review. Build and test each package on its own toolchain (ESP-IDF for the ESP32 units, the Keil project for TX) before you rely on any statement here.

## Reply codes (the protocol the app relies on)

The app sends `$0,config_check#`, `$1,config,...#` (set, with proof) and `$2,config_clear,...#` (clear). Each unit answers with one of these statuses:

| Status                          | Meaning for the app                                                                  |
| ------------------------------- | ------------------------------------------------------------------------------------ |
| `saved` / `cleared`             | Done. The app reads back to confirm.                                                 |
| `configured` / `not_configured` | Answer to a check.                                                                   |
| `already_configured`            | Set refused: the unit already holds an identity.                                     |
| `format_error`                  | Frame wrong: field count, field value, or a set without proof.                       |
| `checksum_error`                | CRC32C does not match. The app sends once more.                                      |
| `busy`                          | Unit occupied or back chip silent on a check. The app waits 1 s and sends once more. |
| `store_failed`                  | The unit could not write its store.                                                  |
| `wrong_device`                  | Clear names an identity this unit does not hold.                                     |
| `mismatch`                      | Check answer disagrees with the other half of a split unit.                          |

Any other status stops the step and shows "The device answered ...". A new or renamed status is a breaking change for the app.
