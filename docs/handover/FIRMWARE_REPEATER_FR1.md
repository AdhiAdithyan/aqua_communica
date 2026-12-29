# Firmware team: Repeater FR#1 (REPEATER FR1) (handover)

**Status as of 29-12-2026.** This file is a copy of `docs/team/FIRMWARE_REPEATER_FR1.md`, kept for the handover pack. Edit `docs/team/FIRMWARE_REPEATER_FR1.md` first, then copy it here (or regenerate the Word file).

For the Repeater FR#1 firmware team. Source: `REPEATER FR1 29-12-2026` in `Firmware codes.zip` (29-12-2026 16:50).

Decisions are in [DECISIONS.md](DECISIONS.md). Warning: no key values in this document or in tickets.

---

## Open

### R6. FR#1 and FR#2 send different numbers (High)

- **Where:** the number sent in the transmitted frame. FR#1 uses the factory number (`fr1_identity.h`, struct at line 53, factory identity base `FR1_FLASH_FACTORY_ID_BASE`). FR#2 uses the configured number.
- **Example:** a site has FR#1 and FR#2. FR#1 sends the factory number; the server expects the configured one. No readings from that site reach the server.
- **Fix:** agree one rule. The server already uses the configured number (the FR#2 rule). FR#1 changes to match.
- **Check:** both repeaters send the same number for the same unit. Readings reach the server from each.
- **Blocked by:** agreement with the FR#2 team on the rule (both boards must use the same one).

### R1, R2. Factory number stays in use after a save (Medium)

- **Where:** FR#1 transmit path after a save.
- **Example:** after a configuration save, FR#1 still transmits the factory number. The server does not know factory numbers. Records under an unknown number are stored as unregistered and do not reach a tank.
- **Fix:** after a save, transmit the configured number only. Remove the factory number from the transmit path.
- **Check:** the number in the transmitted frame is the configured one after a save.

### R4. Lost reply after a save (Medium)

- **Same as Gateway ESP32 G7:** send the reply and restart only after the save is confirmed. A lost reply means the set-up may never be reported.
- **Check:** cut the link during the reply; the next connection delivers the report once.

### Restart timing (Measure, Medium)

- **Facts in source:** FR#1 restarts 1 s after a change (`fr1_target_runtime.c`, line 214).
- **Question:** is "reply has left the UART" reliable? Measure on the board.

---

## Done in the latest firmware (29-12-2026)

- Nothing recorded for this board in the 29-12-2026 pass.

## Decisions needed

R6 needs agreement on the number rule between FR#1 and FR#2. See [DECISIONS.md](DECISIONS.md) (number rule).
