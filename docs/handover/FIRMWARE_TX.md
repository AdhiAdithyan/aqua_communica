# Firmware team: Transmitter (TX) (handover)

**Status as of 29-12-2026.** This file is a copy of `docs/team/FIRMWARE_TX.md`, kept for the handover pack. Edit `docs/team/FIRMWARE_TX.md` first, then copy it here (or regenerate the Word file).

For the Transmitter firmware team. Source: `TX 29-12-2026` in `Firmware codes.zip` (29-12-2026 16:50).

Decisions are in [DECISIONS.md](DECISIONS.md). Warning: no key values in this document or in tickets.

---

## Open

### Test vectors for proof and checksum (Open, Medium)

- **Where:** the TX, repeater and Receiver proof and CRC test vectors.
- **Problem:** the app has the Gateway vectors (`test/ble_config_test.dart`), and the app tests for TX, repeater and Receiver use the firmware answers (`test/receiver_vectors_test.dart`). The firmware side still needs the input text for the TX, repeater and Receiver proofs and checksums, so both sides test the same values.
- **Example:** the app computes a CRC32C for a TX set frame. The firmware computes a different one for the same text. The check fails on the board with `checksum_error`.
- **Fix:** provide the input text and the expected output for each vector, from the firmware source.
- **Check:** the firmware host test and the app test give the same value for each vector.

### Not re-checked (Open)

- The TX items from the earlier review (`REPLY_TO_FIRMWARE_DEVELOPERS_29-12-2026.md`, outside this repo) were not re-checked against the 29-12-2026 source. Re-check them against `TX 29-12-2026`.
- Advert company ID `0x2ED0` matches the app.

---

## Done in the latest firmware (29-12-2026)

- Nothing recorded for this board in the 29-12-2026 pass.

## Decisions needed

None recorded for TX.
