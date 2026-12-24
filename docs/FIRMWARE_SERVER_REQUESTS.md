# Requests to the firmware and server teams

What the Gateway, repeater, Receiver, TX and server teams must do before the app can fix the open items in [APP_FIXES.md](APP_FIXES.md). Each request says what the app sees now, what is needed, and what the app does in the meantime.

Basis: app `main` at `5172c40` (app code unchanged since `fe04099`). The firmware and server sources are not in this repo. Where a team's answer is taken from its own document, the request says so.

## Summary

| ID   | Team                   | Request                                                                                   | Status                                   |
| ---- | ---------------------- | ----------------------------------------------------------------------------------------- | ---------------------------------------- |
| F-1  | Gateway                | Clear a Gateway whose two copies hold different identities                                | Open. Recommendation: decision D-5       |
| F-2  | Repeater (FR#2)        | Advertise the blank name after its own copy is erased                                     | Open                                     |
| F-3  | Receiver               | Profile read returns the active pump mode and pulse                                       | Open                                     |
| F-4  | Gateway                | Test vector                                                                               | Given. Checksum tested in app (PR #93)   |
| F-4  | TX, repeater, Receiver | Test vectors                                                                              | Open                                     |
| F-5  | Receiver               | Optional: true tank level in a status frame during a pump pattern                         | Open                                     |
| F-6  | Receiver               | Confirm code 3 on a settings write                                                        | Confirm only                             |
| F-7  | Receiver               | Confirm the Receiver never sends `mismatch`                                               | Confirm only                             |
| F-8  | Gateway FR             | Factory record: accept a set, as FR#1 of 22-12 does                                       | Open. Recommendation: decision D-7       |
| F-9  | Gateway                | Send `status` with `src` `none` so the server raises the clock warning                    | Open (decision D-9)                      |
| F-10 | Receiver               | Uplink to the server: pump phase, time left, online state                                 | Server done, waiting for firmware        |
| S-1  | Server                 | `recreate-device/` accepts a serial-only `previous` for a device that is not configurable | Done in `Backend.zip`                    |
| S-2  | Server                 | Confirm `can_reset`, `can_recreate` and `recreate_problem` meanings                       | Confirmed in `Backend.zip`               |
| S-3  | Server                 | `share-device` for a Gateway already used by another tank                                 | Open. Decision D-8                       |
| S-4  | Server                 | M-07: `apk/create-child-user/`                                                            | Closed: route removed from `Backend.zip` |
| S-5  | Server                 | Replace of a Receiver while its pump runs: 409 `pump_running`                             | Done on server; check on bench (A-11)    |

## Gateway team

### F-1. Two different identities in one Gateway
- **Now:** the ESP32 holds identity A and the FR holds B. A clear for A: the ESP32 asks the FR, the FR refuses, the answer is `wrong_device`. A clear for B: the ESP32 refuses at once, `wrong_device`. Nothing is erased. The Gateway is stuck.
- **Needed:** a clear that works whatever the two chips hold.
- **Recommendation (from the Gateway team):** on a clear that names A while the ESP32 holds A, the ESP32 erases its own copy and reports `cleared`, even if the FR holds something else. Two Resets (A, then B) then return the Gateway to blank. No new frame, no app change.
- **Where:** `gw_prodcfg.c` lines 184-205 and 294-295 (current behaviour), 184-192 and 218-237 (the query path).
- **Decision:** D-5.
- **App meanwhile:** shows the mismatch text, tells the user to contact support.

### F-4. Gateway test vector (given)
- **Source:** `gateway_server_fw/test/host/gw_test_idcfg.c`, section 8. The secret is made up (bytes `01` to `20`). It is not a device secret.
- **Values:** UID `40000001`, serial `202611GW00000001`, name `SILGW0001`, enc_uid `1B9E97AF`, lic_start `1794421800`, lic_end `1952274599`, flag `1`, set_time `1794458765`.
- **Proof input:** `40000001,202611GW00000001,SILGW0001,1794421800,1952274599,1`. Proof `568CAFD07809C956123029A0`.
- **Checksums:** 12-field frame `39B1D7C1` (180 characters); 11-field frame `03247B67` (155 characters). CRC32C, capital hex, over the frame text up to and including the comma before the checksum.
- **App use:** the checksum can be asserted in app tests. The proof is computed by the server, so the app test does not cover it.

### F-8. Gateway FR factory record
- **Now:** the Gateway FR configuration store is older than FR#1 of 22-12. It refuses a set when a factory record (AFID) exists and no configuration record exists (`fr1_config_store.c`, test `test_afid_refuses_set`). A Gateway FR with a factory record can never be set. The app says "tell the support team".
- **Not known:** whether production Gateway FR chips carry a factory record. The FR team and production must answer.
- **Needed:** bring the Gateway FR store in line with FR#1 of 22-12 (remove the refusal). A unit with a factory record can then be set from the app, with no service step.
- **Decision:** D-7.

### S-3 (Gateway facts for the decision)
- The Gateway's local Wi-Fi link goes to one Receiver. The internet path serves all tanks.
- **Recommendation (from the Gateway team):** keep sharing allowed; the app tells the user that a second tank gets readings through the server only.
- **Decision:** D-8.

### F-9. Gateway status for the clock warning

- **Now:** the server raises the Gateway clock warning only when the Gateway sends `status` with `src` `none`. The Gateway firmware does not send it yet (server team's `MOBILE_APP_FIX_LIST.md`, APP-5). The app shows `warningText` on the tank screen, so no warning appears.
- **Needed:** send `status` with `src` `none` when the Gateway clock is wrong.
- **Decision:** D-9.
- **App meanwhile:** no app change (A-10). The device row shows the warning once the server sends it.

## Repeater team (FR#2)

### F-2. Name after its own copy is erased
- **Now:** after a mismatch clear, FR#2 has no copy of its own but still advertises `SILRP0001` until it restarts. Its back chip still holds the identity.
- **Needed:** restart FR#2 when it erases its own copy, or advertise the blank name `SILRP` straight away.
- **Where:** `fr2_prodcfg.c` (`clear_after_query`; the `not_configured` answer, which no longer restarts since 22-12), `fr2_app.c` (name set only at start-up).
- **App meanwhile:** Reset lists the blank name too (PR #85), but only after a restart.

## Receiver team

### F-3. Profile read returns the stored profile
- **Now:** a settings write is stored apart from the site profile. The profile read (characteristic 0004) still returns the old pump mode and pulse. The app shows old values, and a save can switch an option back off.
- **Needed:** the profile read returns the active pump mode (start-hold, stop-until-start) and the pulse.
- **Where:** `app_main.c` (`pumpcfg`, profile read), `aqua_mgmt.h` (profile version 1 layout).
- **App meanwhile:** the settings screen notes the values can be old; the send dialog says so (PRs #84, #85).

### F-4. Receiver test vector
- **Needed:** the input text that produces the Receiver proof `1A1D325720EA6ABFBF42DE65` and the 12-field checksum `8733E157`.

### F-5. True level during a pump pattern (optional)
- **Now:** the status frame gives relay outputs after the pump pattern is applied (`app_main.c`, `publish_status`). The app derives the level from them (`lib/ble/rx_frames.dart`), so the level is wrong during a pattern.
- **Needed:** a status frame version with the true tank level.
- **App meanwhile:** the level is hidden during a pump run or stop hold (PR #84).

### F-6. Code 3 on a settings write
- **Confirm:** BUSY on a settings write means the pump is not idle, including stop hold. The app text is "The Receiver is busy: the pump is running or in stop hold. Try again shortly." (PR #85).

### F-7. `mismatch` from the Receiver
- **Confirm:** the Receiver never sends `mismatch`. The app handles every Receiver reply listed in `docs/mismatch-reports/`.

### F-10. Receiver uplink to the server

- **Now:** the server reports the Receiver's pump phase and online state only after the Receiver's own status reaches it (`docs/MISMATCH_REPORT.md`, S-3 and S-4). Until then the tank screen shows "Not reported" and "unknown".
- **Needed:** the Receiver connects to the server and sends its status.
- **Server:** done.

## TX and repeater test vectors (F-4)

- **Needed:** the input text that produces these values:
  - TX proof `AEAF391818994B95904F1FC4`, 12-field checksum `F45C8050`
  - Repeater proof `F72AF80DB33F0C86C0C81C7C`, 12-field checksum `625193D9`
- **Without them:** the app cannot assert these in tests.

## Server team

### S-1. Re-issue with a serial-only `previous`
- **Now:** `recreate-device/` takes `previous` with `sl_no` only (`apps/apk/views/apk/production/device.py`, line 440). The app sends no `previous` on re-issue yet (A-1).
- **Done on the server:** serial-only `previous` accepted; a replaced device refused; a repeated call is safe (`previous` may already be gone).
- **Checked:** in `Backend.zip` (24-12-2026), source only, not run.
- **App:** re-issue opens Give Life with no old serial (`lib/features/devices/device_service_screen.dart`, about line 602). Fix in A-1: send `previous: {sl_no}`.

### S-2. Refusal fields
- **Now:** the app says a device on a customer or dealer cannot be reset or get a new number from the app, and a device on a tank must be removed from it first (`lib/ble/device_activation.dart` 190-192, `lib/features/devices/device_service_screen.dart` 158-159).
- **Now:** confirmed in `Backend.zip`; no server change needed.
- **Checked:** in `Backend.zip`, the names and values match the app texts.

### S-3. Shared Gateway
- **Now:** `share-device` (`docs/API.md`, line 551) allows a Gateway to be used by a second tank. The app offers it (`lib/data/customers.dart`, about line 208).
- **Needed:** a decision. Either refuse a Gateway already used by another tank, or the firmware supports sharing.
- **Recommendation (from the Gateway team):** keep sharing; the app notes that the second tank gets readings through the server only.
- **Decision:** D-8.

### S-5. Replace of a Receiver while its pump runs

- **Now:** the server refuses with 409 `pump_running` (`apps/data_api/customers.py`, line 308). The app passes the server message on.
- **Needed:** nothing on the server. Check the message on a bench (A-11 in `OPEN_ITEMS_REPORT.md`).

## Decisions

| #   | Decision                                                                                     | Who                    |
| --- | -------------------------------------------------------------------------------------------- | ---------------------- |
| D-5 | F-1: the ESP32 may erase its own copy on a matching clear (two Resets to blank)              | Project, firmware team |
| D-6 | F-4 Gateway vector: use the checksum in app tests                                            | App team               |
| D-7 | F-8: bring the Gateway FR store in line with FR#1 of 22-12                                   | Project, firmware team |
| D-8 | S-3: keep sharing with an app note                                                           | Project, app team      |
| D-1 | F-8 and P-1: can a factory record be set, or is a service step needed for units in the field | Project, firmware team |
| D-2 | S-3: refuse, or firmware supports sharing                                                    | Project, server team   |

## Not verified

- Firmware and server sources are not in this repo.
- `GATEWAY CHECK - SERVER SIDE 24-12-2026 (2).md` is not in the Desktop folder. S-1 and S-2 were checked in `Backend.zip` (source only).
- No device tests were run.
