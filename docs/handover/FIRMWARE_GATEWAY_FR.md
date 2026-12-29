# Firmware team: Gateway FR (GATEWAY FR) (handover)

**Status as of 29-12-2026.** This file is a copy of `docs/team/FIRMWARE_GATEWAY_FR.md`, kept for the handover pack. Edit `docs/team/FIRMWARE_GATEWAY_FR.md` first, then copy it here (or regenerate the Word file).

For the Gateway FR firmware team. Source: `GATEWAY FR 29-12-2026` in `Firmware codes.zip` (29-12-2026 16:50).

Decisions are in [DECISIONS.md](DECISIONS.md). Warning: no key values or bench keys in this document or in tickets.

---

## Open

### F1. Power cut during a save loses the record (Medium)

- **Where:** the record write path (`GATEWAY FR/fr1/hal/hal_flash.c` and the config store that calls it).
- **Example:** the Gateway FR saves its identity. Power is cut mid-write. After restart the record is empty, and the Gateway is unknown to the server.
- **Fix:** write the new record to a new slot, verify it, then switch the pointer. Keep the old record until the switch is done.
- **Check:** in a test rig, cut power at each step of the save. After restart the record is either the old one or the new one, never empty.

### Reply codes (Trace, Medium)

- **Not yet traced:** `busy`, `wrong_device`, `store_failed`, `saved` on resend.
- **Why it matters:** the app treats these codes the same for every unit. A different code shows "The device answered ..." and stops the step.
- **Check:** trace in `test/host`; note any difference.

### Lost reply after a save (Medium)

- **Same as Gateway ESP32 G7:** send the reply only after the save is confirmed; keep the report until the server answers.
- **Check:** cut the link during the reply; the next connection delivers the report once.

### Restart timing (Measure, Medium)

- **Facts in source:** restart timing not confirmed for this board (28-12 source list).
- **Fix:** measure on the board (see the restart question in the Receiver doc).

---

## Done in the latest firmware (29-12-2026)

- Nothing recorded for this board in the 29-12-2026 pass.

## Decisions needed

None for this board. Items depend on the shared rules in [DECISIONS.md](DECISIONS.md) (reply and restart after save).
