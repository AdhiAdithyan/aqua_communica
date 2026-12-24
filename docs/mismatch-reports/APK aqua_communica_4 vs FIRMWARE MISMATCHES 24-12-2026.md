# App `aqua_communica_4.zip` compared with the firmware and server, 24-12-2026

> Status note (checked again 24-12-2026): checked against `main` at `35a7eaf`. The status in the update section at the end is current. Owners and open decisions: see `docs/OPEN_ISSUES.md`.

App: `aqua_communica_4.zip`, 24-12 10:48, SHA-256 E66ADC18D225472652A1F23CC921C4923C0B2818A44B449E6D8022629DF8380A, one commit after `aqua_communica_3` (e9f4b08).
Firmware: TX, repeater FR#1 and FR#2, Gateway (23-12) and Receiver (22-12), unchanged since the last comparison. Server: `Backend12.zip`, unchanged.
Read from source. Nothing was built or run.

## Summary

| No  | Mismatch                                                             | Fix in                    | Level       |
| --- | -------------------------------------------------------------------- | ------------------------- | ----------- |
| C-1 | The new refusal messages say the opposite of what the server does    | App                       | High, new   |
| C-2 | Re-issue of an old device does not work from a blank unit            | App                       | High        |
| C-3 | A lost success report leaves the customer on the old device          | App                       | High        |
| C-4 | The Reset screen cannot find some mismatched repeaters               | App                       | Medium, new |
| C-5 | Saving Receiver settings can put the pump mode back to an old value  | Receiver firmware and app | Medium      |
| C-6 | The tests use none of the firmware's test values                     | App                       | Medium      |
| C-7 | The mismatch message still says the app cannot clear it              | App                       | Low         |
| C-8 | After a mismatch clear a repeater keeps its old name until restarted | FR#2 firmware             | Low         |

## Details

### C-1. The refusal messages are the wrong way round
- Example: production resets a transmitter that belongs to a customer. The app says "It can be reset only when it is given to a customer or dealer." It is refused because it is given to a customer.
- Where: `lib/features/devices/device_service_screen.dart` (reset refusal, about lines 158-159); `lib/ble/device_activation.dart` lines 190-192 (new number refusal). Done.
- Server: it refuses a device that is given to a customer or dealer, and a device linked to a tank.
- Fix: "This device belongs to a customer or dealer and cannot be reset from the app." and "This device is linked to a tank. Remove it from the tank first." The same for a new number.

### C-2. Re-issue of an old device does not work from a blank unit
- Example: "Re-issue in Give Life" opens Give Life with no serial number. A blank unit gets an unrelated new number; the customer stays on the old one.
- Where: `device_service_screen.dart` line 602 (`const GiveLifeScreen()`); `give_life_screen.dart` line 17.
- Fix: pass the old serial number and send it as `previous`.

### C-3. A lost success report leaves the customer on the old device
- Example: the report fails for lack of signal and the technician presses Back. The server never moves the customer and tank.
- Where: `give_life_screen.dart` line 486 (`canPop` ignores a pending report). Done (PR #85).
- Fix: block leaving while a report is pending and keep it to send later.

### C-4. The Reset screen cannot find some mismatched repeaters
- Example: a repeater has lost its own copy of the identity while the back chip still holds it. It advertises `SILRP`, not `SILRP0001`. The Reset screen lists only the exact name, so the user cannot choose it, and the new mismatch clear is never reached.
- Where: `device_service_screen.dart` line 201 (`d.name == _name`). Done (PR #85): lines 188 and 206-207.
- Firmware: FR#2 shows the numbered name only when its own copy exists (`fr2_prodcfg.c` `fr2_prodcfg_name`).
- Fix: on Reset, also list units with the blank name of that type, and confirm by reading them. (The same may apply to the Gateway; not checked.)

### C-5. Saving settings can put the pump mode back to an old value
- Example: the user turns on "hold stop until next start" and saves. Later they open the screen: it shows the option off (the old profile value). They change only the pulse and save. The option is silently switched off again.
- Where: `lib/ble/rx_config.dart` (`fromProfile`); `receiver_config_screen.dart`. The app now shows a note that the values can be old.
- Firmware: a settings write is stored apart from the profile, and the profile read still returns the old mode and pulse.
- Fix: the Receiver should return the active mode and pulse in the profile read. Until then the app should not send back values it only read from the profile without the user confirming them.

### C-6. The tests use none of the firmware's test values
- Status: partly done. Gateway checksums are in `test/ble_config_test.dart` (PR #93). Proofs and TX, repeater and Receiver vectors still open.
- Fix: add proofs TX `AEAF391818994B95904F1FC4`, repeater `F72AF80DB33F0C86C0C81C7C`, Gateway `568CAFD07809C956123029A0`, Receiver `1A1D325720EA6ABFBF42DE65`, and 12-field checksums TX `F45C8050`, repeater `625193D9`, Gateway `39B1D7C1`, Receiver `8733E157`.

### C-7. The mismatch message still says the app cannot clear it
- Where: `lib/ble/device_mapping.dart`, `DeviceMismatch`. Done (PR #88): the text no longer says the device cannot be cleared.
- Why: the Reset screen can now clear it.
- Fix: in Give Life say "Use Reset Device with the serial number on the label."

### C-8. After a mismatch clear a repeater keeps its old name
- Example: a repeater whose back chip is empty is cleared. It is blank but still advertises `SILRP0001` until it is switched off and on.
- Where: FR#2 `fr2_prodcfg.c` (the clear answer `not_configured` no longer restarts, changed on 22-12) and `fr2_app.c` (the name is set only at start-up).
- Fix: restart also when FR#2 erases its own copy.

## Fixed in this version
- START is no longer disabled by the stop hold or a full tank.
- The level is not shown while the pump is being switched. (It is also hidden during a normal run, when the relays do show the level.)
- A mismatched device can be cleared from the Reset screen, using the server's identity (see C-4 for the exception).
- "Busy" now reads correctly for settings and restart.
- The history no longer shows a point twice.
- A reset number now stops a change of details with the server's message.

## Server
No newer server than `Backend12.zip`. The server and firmware items listed for it are unchanged.

No keys in this document.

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
