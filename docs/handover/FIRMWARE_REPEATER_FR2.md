# Firmware team: Repeater FR#2 (REPEATER FR2) (handover)

**Status as of 29-12-2026.** This file is a copy of `docs/team/FIRMWARE_REPEATER_FR2.md`, kept for the handover pack. Edit `docs/team/FIRMWARE_REPEATER_FR2.md` first, then copy it here (or regenerate the Word file).

For the Repeater FR#2 firmware team. Source: `REPEATER FR2 29-12-2026` in `Firmware codes.zip` (29-12-2026 16:50).

Decisions are in [DECISIONS.md](DECISIONS.md). Warning: no key values in this document or in tickets.

---

## Open

### R6. FR#2 sends the configured number; FR#1 expects the factory number (High)

- **Where:** the number sent in the transmitted frame.
- **Example:** FR#2 sends the configured number. FR#1 sends the factory number. The server accepts only one rule, so readings from one of them do not arrive.
- **Fix:** keep the configured number (the server's rule). FR#1 changes to match (see the FR#1 doc, R6).
- **Check:** FR#2 and FR#1 send the same number for the same unit.

### Resend of an identical set (Trace, Medium)

- **Not yet traced:** a resent identical set should answer `saved`. Confirm in the source.
- **Why it matters:** the app treats a repeat as "already saved" only when the reply says so. Another code shows "The device answered ..." and stops the step.
- **Check:** trace in `test/host`; note any difference.

### Reply codes (Trace, Medium)

- **Not yet traced:** `busy`, `wrong_device`, `store_failed`, `saved` on resend (same list as the other boards).
- **Check:** trace in `test/host`.

### Restart timing (Measure, Medium)

- **Facts in source:** FR#2 restarts 1 s after a change (`fr2_config.h`, line 54).
- **Question:** is "reply has left the UART" reliable? Measure on the board.

---

## Done in the latest firmware (29-12-2026)

- Nothing recorded for this board in the 29-12-2026 pass.

## Decisions needed

R6 needs agreement on the number rule between FR#1 and FR#2. See [DECISIONS.md](DECISIONS.md) (number rule).
