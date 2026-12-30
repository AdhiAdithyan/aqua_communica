# Team documents: open items, 29-12-2026

**Current (30-12-2026):** see [integration-30-12-2026/README.md](integration-30-12-2026/README.md) for app, server and firmware status and tasks per owner. The open-item files below are older; the integration folder supersedes their status.

One document per development team. Read your team's file. Read [DECISIONS.md](DECISIONS.md) for every decision that blocks a fix.

| Team | File | Scope |
|---|---|---|
| App (Flutter, Android and iOS) | [APP.md](APP.md) | `aqua_communica` items A-, APP- |
| Server (Django, `Backend.zip`) | [SERVER.md](SERVER.md) | SF-, S-, BE- items |
| Firmware: Receiver | [FIRMWARE_RECEIVER.md](FIRMWARE_RECEIVER.md) | FW-, X-, F- items |
| Firmware: Gateway ESP32 | [FIRMWARE_GATEWAY_ESP32.md](FIRMWARE_GATEWAY_ESP32.md) | G- items, D-4 commands |
| Firmware: Gateway FR | [FIRMWARE_GATEWAY_FR.md](FIRMWARE_GATEWAY_FR.md) | F1 and traces |
| Firmware: Repeater FR#1 | [FIRMWARE_REPEATER_FR1.md](FIRMWARE_REPEATER_FR1.md) | R- items |
| Firmware: Repeater FR#2 | [FIRMWARE_REPEATER_FR2.md](FIRMWARE_REPEATER_FR2.md) | R- items, traces |
| Firmware: Transmitter | [FIRMWARE_TX.md](FIRMWARE_TX.md) | test vectors, re-check |

## How each item is written

- **What is wrong:** the behaviour, in one line.
- **Where:** file and line in the source.
- **Example:** a real case, with the values involved.
- **Fix:** what to change.
- **Check:** how to prove the change.
- **Blocked by:** the decision in DECISIONS.md, if any.

Status words: **Open**, **Confirm** (probably fine, needs a test or a look), **Blocked**, **Done**.

## Rules for everyone

- No key values, device secrets or bench keys in documents, tickets or pull requests.
- Line numbers are from the sources named in each file (29-12-2026). Check them against your own branch before editing.
- When an item is fixed, change its status in your team's file in the same pull request as the fix.

## Sources

- App: `main` after PR #179 (29-12-2026).
- Server: `Backend.zip` (29-12-2026 10:13).
- Firmware: `Firmware codes.zip` (29-12-2026 16:50), six boards, each as `<BOARD> 29-12-2026.zip`.
- Configuration close: "APP AND SERVER CONFIGURATION CLOSE 29-12-2026" (outside this repo). Its items are carried into APP.md, SERVER.md and FIRMWARE_RECEIVER.md.

## Earlier documents

Removed on 29-12-2026, replaced by the files above: `MISMATCHES_28-12-2026.md`, `FIX_REQUESTS_29-12-2026.md`, `FIRMWARE_FIXES_29-12-2026.md`, `SERVER_FIXES_29-12-2026.md`, `APP_FIXES.md`, `mismatch-reports/`, `audits/`. They stay in git history.
