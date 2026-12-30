# Firmware developers: tasks (30-12-2026)

Source: `Firmware codes.zip` (29-12-2026): `RECEIVER`, `TX`, `GATEWAY ESP32`, `GATEWAY FR`, `REPEATER FR1`, `REPEATER FR2`. Matches are in COMMAND_MATRIX.md.

## Matches confirmed

- Receiver: status, command, result and profile UUIDs (843c0001 to 843c0004), AQRS 32 B, AQRC 32 B, AQRA 12 B, AQRP 64 B, command codes 0x01, 0x02, 0x03, 0x10, 0x30, result codes 0 to 8, state list of nine. App matches.
- Config service 843c5052 with 843c3001 and 843c3002: present on Receiver, TX, Gateway, FR2. App matches.

## Tasks

### FIRMWARE-1. Can a record the check reads blank be cleared? (needed for APP-2)
- The Receiver answers `$1,already_configured#` but the check then says `$0,not_configured#`. Is it safe to send `$2` clear in that state, and what does the Receiver store?
- Done when: a written answer, with the firmware file and line that decides it.

### FIRMWARE-2. Gateway reply length (needed for APP-3, A8)
- Measure the Gateway `$0`/`$1`/`$2` reply length. The app buffer is 162 bytes; the Receiver reply is 159.
- Done when: the measured length is written in the close document.

### FIRMWARE-3. Interface versions and out-of-scope commands
- Headers cite interface v0.9 and firmware 1.2.1. Wi-Fi write 0x11 (843c0007) and OTA 0x20 (843c0005, 843c0006) are in the Receiver firmware but not in the app or server.
- Done when: the team writes which version ships, and marks 0x11 and 0x20 as in scope or out of scope for the app (APP-4).

### FIRMWARE-4. Repeater FR1 phone Bluetooth
- No `843c` service was found in the FR1 tree.
- Done when: the team confirms FR1 has no phone service, or sends the UUIDs.

### FIRMWARE-5. TX advertisement company ID (not re-verified)
- The app's transmitter scanner reads company ID `0x2ED0` and the Origin24 frame. `0x2ED0` was not found in `TX/hal/hal_ble_adv.c` during this check.
- Done when: the team names the file that sets `0x2ED0`, and confirms the Origin24 layout the app reads.

### FIRMWARE-6. Phone services for TX, FR2, Gateway (follows APP-5)
- Frame lists are in the headers (`hal_ble_periph.h`, `gw_ble.h`). The app has none of them.
- Done when: the team confirms the frame lists are final, so APP-5 can start.

### FIRMWARE-7. Receiver key provisioning (follows SERVER-5)
- Write how the 32-byte app key is loaded into the Receiver, and how a replacement key would be rolled out.
- Done when: the procedure is in the firmware docs. No key values in the docs.
