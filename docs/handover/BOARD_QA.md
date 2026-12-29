# Board and QA (handover)

**Status as of 29-12-2026.** These checks need real hardware and a real server (a bench account). Source and host tests cannot close them. Each team's open items are in its own file in this folder.

## Before you start

- Build every firmware package from its own folder with its own toolchain (ESP-IDF for the ESP32 units, Keil for TX). Nothing here has been built or flashed by the review.
- Use bench units and a bench account. Every create uses up a number on the live server. Never test with a customer's unit or a number a customer uses.
- Record for each run: app branch and commit, firmware version of each unit, server build, date, phone model and OS version.
- Keep the serial and UID of every unit you touch. You need them to read the server afterwards.
- Never put a key, secret or bench key in a log, screenshot or report.

## Tests

| # | Test | Unit | Pass when | Open item |
|---|---|---|---|---|
| B-1 | Receiver: a server-signed `PUMP_START` is accepted on a production build | Receiver | Reply `0 OK` or a valid refusal, not `4 BAD_AUTH` | FW-1 (after D-1) |
| B-2 | Receiver: `$0,config_check#` returns no secret | Receiver | No 64-hex run in the reply | FW-2 (after D-2) |
| B-3 | Receiver: power-cycle 20 times, and after a forced partition error | Receiver | Identity survives every normal start | X8 (done; confirm) |
| B-4 | Receiver: blank unit reports no UID | Receiver | No `0x50000001` in the status frame | X1 / RX-D3 |
| B-5 | Receiver: reply and restart timing | Receiver | Measured delay after `saved` / `cleared`; decide if 1 s is enough | Restart timing |
| B-6 | Receiver: profile read returns the active run limit | Receiver | Read matches the active value after a write | F-3 |
| B-7 | Receiver: check on a factory record | Receiver | Reply says factory state (after F-1 decision) | F-1 |
| B-8 | Gateway ESP32: a set without proof is refused | Gateway ESP32 | Refused with an error reply | G3 (done; confirm) |
| B-9 | Gateway ESP32: cut the link during the reply | Gateway ESP32 | Next connection delivers the report once | G7 |
| B-10 | Gateway ESP32: blank unit reports no UID | Gateway ESP32 | No `0x40000001` | G5 / G-D5 |
| B-11 | Gateway ESP32: set on a factory record | Gateway ESP32 | Behaviour as decided; app text matches | A-29 |
| B-12 | Gateway FR: power cut at each step of a save | Gateway FR | After restart the record is old or new, never empty | F1 |
| B-13 | Gateway FR: reply and restart timing | Gateway FR | Measured on the board | Restart timing |
| B-14 | Repeater FR#1 and FR#2: same number for the same unit | Repeater FR1 and FR2 | Both send the agreed number; readings reach the server | R6 |
| B-15 | Repeater FR#2: identical set resent | Repeater FR2 | Answers `saved` | Trace |
| B-16 | Repeater: reply and restart timing | Repeater FR1 and FR2 | Measured | R4, restart timing |
| B-17 | Transmitter: proof and checksum vectors | TX | Firmware and app give the same values | Test vectors |
| B-18 | App: reply length from a Gateway configured reply | Gateway ESP32 + app | Length measured; app buffer at least that, with margin | A8 |
| B-19 | App: manual checks A-9 (START during hold, busy texts, reset of a lost-copy repeater, pending report) | Receiver + production phone | Each text and behaviour as listed in `docs/team/APP.md` | A-9 |
| B-20 | App: pending success report resent after a lost reply | Phone + server | Report sent on next Give Life open | A-14 |
| B-21 | App: release before reset of a customer unit | Phone + server | Release first, then reset; next step shown | A9 |
| B-22 | App: live server tests for release and `old_unit` | Server + app | `test/live_server_test.dart` passes against the release routes | APP-G |
| B-23 | Server: replace with a registered, uncleared old unit | Server | Refused with `old_unit_not_cleared` (after CD3) | S1 |
| B-24 | Server: corrupted encrypted secret | Server | 409 `secret_unreadable` (after CD4) | S4 |

## Result record

For each test: date, unit serial, firmware version, app build, result (pass, fail or blocked), and what was seen. Put the record in the team file of the owner, not in this folder.

## When a test fails

Stop the test on that unit. Note the reply the unit sent. Tell the owner of the item. Do not repeat a create or set on the same unit to "see if it works".
