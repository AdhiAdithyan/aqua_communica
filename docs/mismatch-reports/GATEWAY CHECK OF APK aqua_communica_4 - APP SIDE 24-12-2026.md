# GATEWAY CHECK OF aqua_communica_4.zip (APP SIDE) AGAINST THE GATEWAY FIRMWARE (24-12-2026)

> Status note (checked again 24-12-2026): checked against `main` at `35a7eaf`. The status in the update section at the end is current. Owners and open decisions: see `docs/OPEN_ISSUES.md`.

From: Gateway terminal (Gateway ESP32 `gateway_server_fw`, Gateway FR `gateway_fr`)
For: App developer
File checked: `D:\AQUA COMMUNICA APP\Adithyan chettan\aqua_communica_4.zip` (24-12-2026 10:48)
Compared with: `aqua_communica_3.zip` (23-12-2026 17:58), which the last Gateway check covered, and with the Gateway firmware source (no Gateway source has changed since 22-12-2026).

## 0. How this was checked (and what was not)
- Source only. No build, no app run, no phone or board test.
- Every file was compared with `aqua_communica_3.zip`. 11 source files and 3 test files changed. I read the changes in `lib/ble/*`, `lib/core/result_texts.dart`, `lib/features/devices/*` and `lib/data/providers.dart`.
- Receiver screens (`receiver_config_screen.dart`, `rx_control_screen.dart`) and the chart change in `providers.dart` are not Gateway. Not checked here.
- The Gateway side of the clear was read in the Gateway ESP32 source (`gw_prodcfg.c`). I did not re-read the Gateway FR source for this document; where I rely on the FR's answers I say so.
- The zip holds source only. There is no APK in it.

## 1. Summary
- **The main change:** when a device reports `mismatch`, the app now tries to clear it by sending `$2,config_clear` with the **server's** UID and serial. This is a real change in what the Gateway receives, so I checked it case by case (section 2).
- **Result:** it works for two of the three ways a Gateway can be in mismatch. The third (the two chips hold two different identities) still cannot be cleared, and the app text for it is misleading (G-1).
- No mismatch in the other changes. The earlier open points P-1, P-3 and P-4 are unchanged (section 4).

## 2. The change: clearing a mismatch with the server's identity

### What the app does now
- `config_link.dart` `clearIdentity(device, {identity})` (new parameter). On `$0,mismatch` it uses the identity the server holds for that serial (`identity`) and sends `$2,config_clear,<uid>,<serial>` (`config_link.dart` about lines 200-240). Reason in the app: the `mismatch` reply names no UID or serial.
- `device_service_screen.dart` (about lines 300-320): on a mismatch it clears with the server details of the serial being reset.
- If no identity is given, it throws `DeviceMismatch` with the 23-12 text (changed in PR #88) "cannot be cleared from the app ... Tell the support team" (`device_mapping.dart` 45-54).

### What the Gateway does with that `$2` (checked in `gw_prodcfg.c`)
A Gateway is in mismatch when its two copies differ: the ESP32 copy (NVS) and the Gateway FR copy. There are three ways:

| Case | ESP32 copy                  | FR copy             | Server identity X sent by the app | Gateway result                                                                                                                                                                                                                                               |
| ---- | --------------------------- | ------------------- | --------------------------------- | ------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------ |
| 1    | holds A                     | empty               | X = A                             | ESP32 accepts (`gw_prodcfg.c` 194-205), asks the FR to clear A. The FR has nothing: its answer "not configured" is accepted (`gw_prodcfg.c` 284). The ESP32 copy is erased and the Gateway answers `$2,cleared`. **Cleared.**                                |
| 2    | empty                       | holds B             | X = B                             | Clear query first (`gw_prodcfg.c` 184-192, 218-237). The FR holds B, equal to X, so the FR clears and the Gateway answers `cleared`. **Cleared.**                                                                                                            |
| 3    | holds A                     | holds B (different) | X = A or X = B                    | With X = A the ESP32 accepts, then the FR answers "wrong device" for A (`gw_prodcfg.c` 294-295), so the Gateway answers `$2,wrong_device`. Nothing is erased. With X = B the ESP32 answers `wrong_device` at once (`gw_prodcfg.c` 195-196). **Not cleared.** |
| any  | holds something else than X |                     |                                   | `wrong_device`. Nothing is erased.                                                                                                                                                                                                                           |

- **Safe:** in every case a wrong identity changes nothing. The Gateway never clears an identity that does not match what was sent.
- **Simple example for case 1:** the app wrote the new details to the ESP32 but the FR never stored them (power cut). The ESP32 says A, the FR says empty. The app checks: `mismatch`. The app sends clear for A (the server's identity for this serial). Cleared. The user can then write the details again.
- **Simple example for case 3:** the ESP32 holds serial A from an old run and the FR holds serial B from another. The server knows only one of them. The app can clear neither: one chip refuses.
- Source behind the FR answers used above: the result codes of the Gateway FR (0 done, 1 not configured, 3 wrong device) as used by `gw_prodcfg.c`. I did not run them on a board.

### Result
Matches the firmware for cases 1 and 2. Case 3 is G-1.

## 3. Mismatches and risks

### G-1. Case 3 (two different identities) is still not clearable, and the text the user gets is wrong

Status 2026-12-24: the text is fixed (PR #85). After a mismatch, `wrong_device` raises the mismatch text (`config_link.dart:242-247`). Firmware case 3 is still open.
- App: with the server identity X, the clear for case 3 ends in `wrong_device` and the app shows "The device does not hold the number that was asked to clear." (`config_link.dart`, `wrong_device` branch).
- Firmware: the Gateway does hold an identity: one chip holds A, the other B. Neither chip can be cleared with one frame for X.
- Simple example: the user sees "does not hold the number" and thinks the device is blank, then writes the details. The write fails with `already_configured`. The user is confused.
- Suggestion: on `wrong_device` after a mismatch, show the same text as `DeviceMismatch` ("holds inconsistent data ... tell the support team"). A real fix needs a firmware step (a clear that works whatever the two chips hold). That is Gateway/FR work, not started. Decision needed.

### G-2. The `DeviceMismatch` text now says something the app sometimes does differently

Status 2026-12-24: done (PR #88). The text no longer says the device cannot be cleared.
- `device_mapping.dart` 45-54 (23-12 text, changed in PR #88): "cannot be cleared from the app ... Do not switch it off and on ... Tell the support team."
- The device service flow now does try to clear a mismatch from the app (section 2), and it works in cases 1 and 2. The text appears only where no server identity is given. A user can read the text as "never clearable".
- Suggestion: keep the text for the places that stop, and word the clear failure for G-1 separately. Low priority.

## 4. Other changes (checked, no Gateway effect)
| File                                                                   | Change                                                                                                                                  | Gateway view                                                                                       |
| ---------------------------------------------------------------------- | --------------------------------------------------------------------------------------------------------------------------------------- | -------------------------------------------------------------------------------------------------- |
| `device_activation.dart` 189-191, `device_service_screen.dart` 155-159 | Reset / new number only "when it is given to a customer or dealer" instead of "remove it from the site"                                 | Server rule, not firmware. Not a Gateway matter.                                                   |
| `give_life_screen.dart` 377-382                                        | A 404 with code `device_reset` stops the change; any other 404 still means "not registered"                                             | Matches the server code `device_reset` (404) seen in Backend2 (`device.py` 218-224). Not firmware. |
| `result_texts.dart` 7-25                                               | Code 3 has a new text for a settings write: "The Receiver is busy (pump or update running)". Now: "pump running or in stop hold" (done) | Receiver wording. See P-4.                                                                         |
| `providers.dart` 341-345                                               | Chart points: one point per time                                                                                                        | Not Gateway.                                                                                       |

## 5. Points from earlier checks, still open (nothing changed)
| #   | Point                                                                                                                                                 | Still true? |
| --- | ----------------------------------------------------------------------------------------------------------------------------------------------------- | ----------- |
| P-1 | A Gateway FR with a factory record can never be set (app stops with "tell the support team"). Waits for the project decision on the Gateway FR store. | Yes         |
| P-3 | The app lets tanks share one Gateway; the Gateway sends locally to one Receiver.                                                                      | Yes         |
| P-4 | Code 3 is worded for the pump or the Receiver. A Gateway BUSY would read wrongly if shown. No Gateway command screen exists, so no effect today.      | Yes         |

## 6. Decisions needed
| #   | Item                                                                                               | From                      |
| --- | -------------------------------------------------------------------------------------------------- | ------------------------- |
| 1   | G-1: use the "inconsistent data, tell the support team" text for a failed clear after a mismatch   | App developer             |
| 2   | G-1: a firmware way to clear case 3 (two different identities)                                     | Project decision, FR team |
| 3   | P-1: Gateway FR store in line with FR#1 22-12, and whether production chips carry a factory record | Project decision, FR team |

No keys in this message.

## Update: status on 2026-12-24

Checked against app `main` at `35a7eaf` (PRs #84 to #94 merged). Firmware and server sources are not in the app repo, so their answers are still open.

| Item                             | Status                                                                                                                               | Firmware or server needed                                                                                        |
| -------------------------------- | ------------------------------------------------------------------------------------------------------------------------------------ | ---------------------------------------------------------------------------------------------------------------- |
| C-1 refusal texts                | Done: `device_service_screen.dart:158-159`, `device_activation.dart:190-192`                                                         | Server: confirm `can_reset` and `recreate_problem` mean that. Server document not in the repo.                   |
| C-2 re-issue, old serial         | Open: `device_service_screen.dart:602` opens `GiveLifeScreen()` with no `previous`                                                   | Server: `recreate-device/` accepts `previous` as a serial-only object for a device that is not configurable      |
| C-3 lost report                  | Done (PR #85): `give_life_screen.dart:486` blocks Back while the report is pending                                                   | None                                                                                                             |
| C-4 blank-name repeater on Reset | Done (PR #85): `_blankName`, `device_service_screen.dart:188` and `206-207`                                                          | Firmware: see C-8                                                                                                |
| C-5 settings revert              | Partly: `receiver_config_screen.dart:145` warns that the values can be old                                                           | Firmware: profile read returns the active pump mode and pulse                                                    |
| C-6 test vectors                 | Partly: Gateway checksums `39B1D7C1` and `03247B67` in `test/ble_config_test.dart` (PR #93). TX, repeater and Receiver vectors open. | Firmware: input text for the TX, repeater and Receiver proofs and checksums                                      |
| C-7 mismatch text                | Done (PR #88): `device_mapping.dart:51` no longer says the device cannot be cleared. Give Life text at `give_life_screen.dart:111`.  | None                                                                                                             |
| C-8 FR#2 name after clear        | Open                                                                                                                                 | Firmware: restart or re-advertise the blank name (`fr2_prodcfg.c`, `fr2_app.c`)                                  |
| G-1 case 3, two identities       | Firmware case open. App text fixed (PR #85): `config_link.dart:242-247`                                                              | Firmware: a clear that works whatever the two chips hold                                                         |
| P-1 / RX-27 factory record       | Open: app stops with "tell the support team" (`config_link.dart:167`)                                                                | Firmware: whether a factory record can be set or needs a service step. Project decision.                         |
| P-3 shared Gateway               | Open: app allows it (`customers.dart:208`)                                                                                           | Server: refuse `share-device` for a Gateway already used by another tank, or firmware support. Project decision. |
| N2 settings BUSY text            | Done: `result_texts.dart:18-20`                                                                                                      | Firmware: confirm code 3 on a settings write                                                                     |
| N4 level during a run            | Open: `rx_control_screen.dart:167`                                                                                                   | Firmware, optional: a status frame with the true tank level during a pump pattern                                |
