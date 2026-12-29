# Handover pack: open items, 29-12-2026

This folder is the handover pack for each development team. The text is a copy of `docs/team/`. Edit `docs/team/` first, then copy here, then regenerate the Word files in `word/`.

Read your team's file first. Each file says what is wrong, where, an example, the fix, how to check it, and what it waits for. Decisions that block fixes are in `docs/team/DECISIONS.md`.

| File | Owner | What it covers |
| --- | --- | --- |
| [APP.md](APP.md) | Flutter app (`aqua_communica`) | Configuration items A1–A12, pump and level, alerts and accounts, Give Life, manual checks |
| [BACKEND.md](BACKEND.md) | Server (`Backend.zip`) | Security (`.env` in zip), replace, release, reset, secret errors, gateway commands, pump flag |
| [FIRMWARE_RECEIVER.md](FIRMWARE_RECEIVER.md) | Receiver firmware | Bench key, secret over BLE, bench UID, factory record, profile read, level in status frame |
| [FIRMWARE_GATEWAY_ESP32.md](FIRMWARE_GATEWAY_ESP32.md) | Gateway ESP32 firmware | Bench Gateway UID, lost reply, gateway commands, reply code trace |
| [FIRMWARE_GATEWAY_FR.md](FIRMWARE_GATEWAY_FR.md) | Gateway FR firmware | Power cut during save, reply code trace, restart timing |
| [FIRMWARE_REPEATER_FR1.md](FIRMWARE_REPEATER_FR1.md) | Repeater FR#1 firmware | Number rule (R6), factory number after save, lost reply |
| [FIRMWARE_REPEATER_FR2.md](FIRMWARE_REPEATER_FR2.md) | Repeater FR#2 firmware | Number rule (R6), identical resend, reply code trace |
| [FIRMWARE_TX.md](FIRMWARE_TX.md) | Transmitter firmware | Test vectors, re-check of earlier items |
| [BOARD_QA.md](BOARD_QA.md) | Board and QA | Hardware tests B-1 to B-24 |

## Status key

- **Open**: not done.
- **Confirm**: probably done; needs a test or a look.
- **Blocked**: waits on a decision in `docs/team/DECISIONS.md`.
- **Done**: fixed in code on the sources named in each file.

## Sources (29-12-2026)

- App: `main` of `aqua_communica` at `603c725` (after PR #180).
- Firmware: `Firmware codes.zip` (29-12-2026 16:50), six packages, each `<BOARD> 29-12-2026.zip`.
- Server: `Backend.zip` (29-12-2026 10:13).
- Configuration close: "APP AND SERVER CONFIGURATION CLOSE 29-12-2026" (outside the repo).

## Rules for everyone

- No key values, device secrets, bench keys or `.env` contents in documents, tickets, logs or pull requests.
- Never test on a live number. Use bench units and host tests.
- A change to reply codes, frame layout or proof rules is a protocol change. Tell the app developer before merging, and update `docs/API.md` in the same change.
- Firmware is not built or flashed by this pack. Build each package with its own toolchain before relying on any statement here.

## Earlier handover

The 28-12-2026 handover files were replaced by this version. They remain in git history.
