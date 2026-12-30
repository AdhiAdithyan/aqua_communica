# Questions for the firmware team (30-12-2026)

Context: the app side is checked against `main` a41288a and Firmware codes.zip (29-12-2026). Details are in `FIRMWARE.md` and `COMMAND_MATRIX.md` in this folder.

Please answer in writing. For code answers, give the file and line.

## Q1. Factory record: check, set and clear

The Receiver answers the check with `$0,not_configured#` (`aqua_config.c` line 310), the set with `$1,already_configured#` (line 348, when `factory_present`), and the clear with `$2,not_configured#` (line 429). The app cannot clear such a device.

- Should the check report `already_configured` when `factory_present` is set?
- Is clearing a factory record safe, and should clear remove it?

Blocks: APP-2 (critical for production).

## Q2. Gateway reply length

The app reads configuration replies with a 162-byte buffer. The Receiver reply is 159 bytes. What is the length of the Gateway `$0`, `$1` and `$2` replies, measured on the bench?

Blocks: APP-3 (A8).

## Q3. Interface version and scope of 0x11 and 0x20

- Which interface version ships: v0.9 or firmware 1.2.1?
- Are Wi-Fi write (`0x11`, 843c0007) and OTA enter (`0x20`, 843c0005 and 843c0006) in scope for the app? The app and server do not send them.

Blocks: APP-4 and the interface document.

## Q4. Repeater FR1 phone Bluetooth

No `843c` service was found in the FR1 tree. Does FR1 have a phone Bluetooth service? If yes, send the UUIDs and frame list.

Blocks: FIRMWARE-4 and any FR1 screen.

## Q5. TX company ID

The app reads company ID `0x2ED0` and the Origin24 frame from the TX advertisement. `0x2ED0` was not found in `TX/hal/hal_ble_adv.c`. Which file sets it? Is the Origin24 layout the one the app reads?

Blocks: transmitter detection in Nearby.

## Q6. Phone frame lists for TX, FR2 and Gateway

Are these final: TX and FR2 service 843c504d (status 843c2001, command 843c2002, result 843c2003, config 843c2004); Gateway 843c1001, 843c1007 and 843c1009?

Blocks: APP-5, only if the product owner puts these in scope.

## Q7. App key provisioning

How is the 32-byte app key loaded into a Receiver at production, and how is a replacement key rolled out? Do not send the key value in writing.

Blocks: SERVER-5 and field replacement.

## Q8. Wording of `$0,mismatch#`

Which devices send `$0,mismatch#`? The app comment says only Gateway and FR2. Please confirm, and update the interface document (S9).

Blocks: APP-9 (clean-up only).
