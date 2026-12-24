# aqua_communica_4.zip against the Receiver firmware (24-12-2026)

> Status note (24-12-2026, later): the open items in this report were re-checked against `main` at `fb49345`. Current status and owners: see `docs/OPEN_ISSUES.md`.

From: Receiver firmware. To: APK team.
Compared: `aqua_communica_4.zip` (24-12-2026 10:48, 914,510,710 bytes) against the Receiver source of 22-12-2026 (version 1.2.1) and against `aqua_communica_3.zip` (23-12 17:58), which I compared yesterday.
Basis: 12 source files changed since the `_3` zip, none added or removed. I read the differences of all 12: `lib/core/result_texts.dart`, `lib/ble/device_mapping.dart`, `device_activation.dart`, `config_link.dart`, `lib/data/providers.dart`, `receiver_config_screen.dart`, `rx_control_screen.dart`, `give_life_screen.dart`, `device_service_screen.dart`, and the tests `ble_config_test.dart`, `give_life_test.dart`, `result_texts_test.dart` (the last two only by size). I did not re-read files that did not change. Nothing was run on a phone or a board.

## 1. Earlier items now fixed

| Earlier item | Now |
|---|---|
| P1: restart text for code 3 said "The pump is running" | `result_texts.dart` now says "The Receiver is busy: the pump is running or in stop hold. Restart when it is idle." This matches the firmware (`app_main.c` 371, `aqua_pump.c` 28, 65-68). |
| P3: pump mode and pulse on opening could be older values | The settings screen now shows a note that the values come from the stored profile and can be older than the last save (`receiver_config_screen.dart`). The cause on the Receiver is unchanged (see item N2). |
| P6: any 404 treated as "not replaced" | `give_life_screen.dart`: a 404 with the code `device_reset` now stops the change. |

## 2. Result for the new changes

| # | Change | Receiver result |
|---|---|---|
| N1 | Clearing a device that reports `mismatch`, using the identity from the server (`config_link.dart`, `device_activation.dart`, `device_service_screen.dart`, new `DeviceMismatch`). | **No effect on the Receiver.** The Receiver never sends `mismatch` (the word is not in the Receiver source). A Receiver that is configured gives its own UID and serial, and the app clears with those, as before. The new clear frame is built by the same code, so it still matches the Receiver's `$2` rules. |
| N2 | Settings write (command `0x03`): code 3 now reads "The Receiver is busy (pump or update running). Try again shortly." (`result_texts.dart`, used in `receiver_config_screen.dart` 182 and 237). | **Small mismatch.** The Receiver answers BUSY to a settings write whenever the pump phase is not idle (`app_main.c` 362-366, `aqua_pump.c` 17-22). That includes the stop hold after a stop, and with the "hold until next start" option it stays until the next start. A firmware update does not cause BUSY on this command. The text says "pump or update running", which is wrong for the stop-hold case. Suggested text: "The Receiver is busy: the pump is running or in stop hold." |
| N3 | The run-limit write (profile, command `0x10`) also passes `settings: true`. | The Receiver never answers BUSY to a profile write (`app_main.c` 398-420). Harmless. |
| N4 | The Receiver screen hides the tank level while the pump is running or stopping, and the START button is no longer disabled for stop hold or a full tank (`rx_control_screen.dart` 163-170, 211-216). | START: matches. The Receiver answers BUSY (stop hold) or FULL, and the app shows the answer. The level text is more careful than needed. With the "pulse" start option (A) the relays show the real level again once the pulse is over, and the Receiver still reports "running". The text "Not available while the pump is being switched" is then shown although the level is available. Not wrong, only cautious. |
| N5 | `providers.dart` keeps one level point per time. | Server data only. No Receiver link. |
| N6 | `device_activation.dart`, `device_service_screen.dart`: new texts for a device on a site or tank ("can get a new number only when given to a customer or dealer"). | Server rule only. No Receiver link. |

## 3. Still open from my 23-12 list

| # | Item | File |
|---|---|---|
| P2 | The run-limit flow may not finish while the pump is held. Keep the "power-cycle" hint. | `receiver_config_screen.dart` |
| P4 | `can_recreate` is used on Give Life; the change-details flow checks assigned and on-tank, not `can_recreate` itself. | `device_service_screen.dart` |
| P5 | The app tests have no Receiver proof or CRC vector (`1A1D325720EA6ABFBF42DE65`, `8733E157`). The new tests in this zip add only `mismatch` cases. | `test/` |
| RX-27 | A unit with a factory record cannot take a new identity (`$0` not configured, `$1` already_configured, even after a clear). Needs a service step. | not an app change |

## 4. Summary
One small mismatch (N2), one cautious display (N4), and three earlier items fixed. The configuration frames are unchanged in this zip and still match the Receiver.

No firmware was changed. No keys in this document.

## Update: firmware and server needs (24-12-2026)
Status against app `main` at `1dba133` (PRs #84 and #85 merged). Firmware and server sources are not in the app repo, so their answers are still open.

| Item | App status | Firmware or server needed |
|---|---|---|
| C-1 refusal texts | Done: "belongs to a customer or dealer" / "Remove it from the tank first" | Server: confirm `can_reset` and `recreate_problem` (`device_assigned`, `device_on_tank`) mean that. `Backend12.zip` not checked. |
| C-2 re-issue, old serial | Open. `device_service_screen.dart:602` opens `GiveLifeScreen()` with no `previous` | Server: `recreate-device/` accepts `previous` as a serial-only object for a device that is not configurable (no secret, enc_uid or proof). |
| C-3 lost report | Done: `give_life_screen.dart:486` blocks Back while the report is pending | None |
| C-4 blank-name repeater on Reset | Done: lists the blank name, clears only when the device reports a mismatch | Firmware: see C-8 |
| C-5 settings revert | Partly: send dialog warns the values may be old (`receiver_config_screen.dart:145`) | Firmware: profile read returns the active pump mode and pulse, not the stored site profile |
| C-6 test vectors | Open: no proof or 12-field checksum tests | Firmware: the input text that produces each TX, repeater, Gateway and Receiver proof and checksum |
| C-7 mismatch text | Done on Give Life (`give_life_screen.dart:111`). `device_mapping.dart:51` still says "cannot be cleared from the app" for other callers | None |
| C-8 FR#2 name after clear | Open (app side is correct once the name is advertised) | Firmware: restart or re-advertise the blank name when FR#2 erases its own copy (`fr2_prodcfg.c` clear path, `fr2_app.c` name at start-up) |
| G-1 case 3, two identities | Shown as the mismatch text (`config_link.dart:245`); cannot be cleared from the app | Firmware: a Gateway and FR clear that works whatever the two chips hold |
| P-1 / RX-27 factory record | Open: app stops with "tell the support team" (`config_link.dart:167`) | Firmware: whether a factory record can be set or needs a service step. Project decision. |
| P-3 shared Gateway | Open: app allows it (`customers.dart:204-218`) | Server: refuse `share-device` for a Gateway already used by another tank, or firmware must support sharing. Project decision. |
| N2 settings BUSY text | Done: "pump running or in stop hold" (`result_texts.dart:20`) | Firmware: confirm code 3 on a settings write means pump running or stop hold |
| N4 level during a run | Open, display only (`rx_control_screen.dart:167`) | Firmware, optional: a status frame version with the true tank level during a pump pattern |
