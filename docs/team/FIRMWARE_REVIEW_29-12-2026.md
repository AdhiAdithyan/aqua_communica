# Firmware review: latest package, 29-12-2026 17:23

For: all teams. Mainly the Repeater FR#2 team, and the app team (its handling of silent replies).

Source: `Firmware codes (1).zip` (29-12-2026 17:23, 12 MB), six packages, each `<BOARD> 29-12-2026.zip`. Extracted to a new folder and compared file by file with the earlier package `Firmware codes.zip` (29-12-2026 16:50).

Result: **only Repeater FR#2 changed**, in four files. The other five boards are byte-identical to the 16:50 package, so their open items in `docs/team/` are unchanged.

| File | Change |
|---|---|
| `fr2/repeater_fr2/src/fr2_prodcfg.c` | config window, FR#1 record recovery, set-time rule, tick latch |
| `fr2/repeater_fr2/include/fr2_prodcfg.h` | `FR2_PC_CONFIG_WINDOW_MS` (180000), `cfg_window_closed`, `window_refused` counter |
| `fr2/common/include/config_codec.h` | `CFG_REQUIRE_PROOF` set to 1 |
| `fr2/repeater_fr2/tests/host/test_prodcfg.c` | host tests for the above |

Warning: no key values, secrets or bench keys in this document or in any ticket.

---

## Issues found

### X-1. Configured FR#2 goes silent after 3 minutes (High)

- **Where:** `fr2_prodcfg.c`, in the command handler: `if (p->own_configured && p->cfg_window_closed) { ++p->window_refused; return; }`. Window set in `fr2_prodcfg.h`: `FR2_PC_CONFIG_WINDOW_MS 180000u`.
- **What it does:** a configured FR#2 answers `$0`, `$1` and `$2` frames only in the first 3 minutes after power-on. After that it sends no reply. A blank FR#2 always answers.
- **Example:** a technician powers up a configured FR#2 on site, 20 minutes later opens the app, and taps Check. The app sends `$0,config_check#`. FR#2 does not reply. The app waits 6 s (`timeoutFor`, `RP` = 6 s), retries once, then shows "No answer from the device. Send again." (`lib/ble/config_link.dart`, line 382). Sending again does nothing until the unit is power-cycled. The message does not say why.
- **Same for:** Clear, Set and Reset of FR#2 after the window.
- **Mismatch with FR#1:** FR#1 has no window and still answers. Two repeaters at one site now behave differently.
- **Mismatch with the app:** the app has no text for "the unit only accepts setup in its first 3 minutes". Its only silent-reply text is "No answer from the device. Send again."
- **Pros of the window:** a phone near the site cannot read or change a configured repeater later.
- **Cons:** a technician who arrives late is blocked, with no reason shown.

**Options**

| Option | Pros | Cons |
|---|---|---|
| A. Reply `$<cmd>,window_closed#` after the window (no silence) | The app can show a clear reason at once. Same reply style as `busy`. | New status word: the app must handle it (or it shows "The device answered ..."). Protocol change: tell the app team first; update `docs/API.md`. |
| B. Keep silence; app shows a window text after the second timeout | No firmware change. | Only a text fix; the technician still waits about 12 s. The app cannot tell silence from a broken link. |
| C. Window only for Set and Clear, not for Check | Technicians can still read a configured unit. | Leaves a way to read the record later, the reason for the window. |

**Recommended:** A, and the app text from B for older firmware. Confirm the window decision with its owner first (the comment says "user decision"; the decision is not in this repo).

**Check:** power up FR#2, wait 4 minutes, Check from the app. Expect the window text (A) or the window reason (B), not "No answer".

### X-2. FR#2 can take FR#1's record as its own (To confirm, possibly High)

- **Where:** `fr2_prodcfg.c`, new branch in the set handler: when FR#2 has no own copy and FR#1 holds a usable record, FR#2 writes its own copy from FR#1's record (`store_write(p, 1u, a.record)`), then answers `configured`.
- **Why it matters:** FR#2 then transmits the UID inside that record from the next power-on. If that UID is FR#1's number, both repeaters transmit the same number. The server cannot tell them apart; readings from one can be filed under the other.
- **Example:** FR#1 holds `20000003`. FR#2's own copy is lost. A set for FR#2 arrives with FR#1's record. FR#2 writes `20000003` to its own copy and answers `configured`. After the next power-on, FR#1 and FR#2 both send `20000003`.
- **Note:** the comment says "No restart here: the on-air number follows the own copy from the next power-on." So the duplicate appears after a power cycle, not at once. A check on the bench does not show it.
- **Fix:** confirm what record FR#1 holds for the site. If the record is meant for FR#2, the number inside it must be FR#2's. If the record holds FR#1's number, refuse the branch (`mismatch`) or ask the app for FR#2's own record.
- **Check:** after the branch runs, read the UID FR#2 transmits and the UID FR#1 transmits. They must differ.

### X-3. Proof required on FR#2 only (Medium)

- **Where:** `fr2/common/include/config_codec.h`, line 32: `CFG_REQUIRE_PROOF 1`. The same header in the FR#1 and TX packages still has `0` (accept 11 or 12 fields).
- **Why it matters:** the same site has a repeater that refuses a set without proof and one that accepts it. A set without proof is stored by FR#1 and TX. This is the same gap as the Gateway item G3.
- **Example:** a set with 11 fields (no proof) for FR#1 is stored. The same set for FR#2 is refused with `$1,format_error#`.
- **App impact:** none. The app always sends the 12-field frame with proof.
- **Fix:** set `CFG_REQUIRE_PROOF` to 1 on FR#1 and TX too, after the app team confirms every set has a proof.
- **Check:** an 11-field set is refused by every board.

### X-4. Set time ignored in the read-back compare (Matches app, no change)

- **Where:** `fr2_prodcfg.c`: the already-configured compare now uses bytes 0–75 (`memcmp(p->own_record, a.record, 76u)`). Bytes 76–79 (set time) are ignored.
- **App:** the app sets the time from the phone clock for each device (`config_link.dart`). The compare on the firmware side no longer depends on that time, so a repeat set with a new time is accepted as the same identity.
- **Status:** no mismatch. Confirm with the app test for A-20 (read-back compares seconds, not dates).

### X-5. Repeaters differ in reply code for a resend (Medium, carried over)

- **Where:** `fr2_prodcfg.c` (busy reply: every config command gets `$<cmd>,busy#`). FR#1 is not in this package's change set.
- **Why it matters:** the app treats `busy` as "wait 1 s and send once". A different code on FR#1 stops the step.
- **Fix:** trace the FR#1 reply codes for the same cases (see `docs/team/FIRMWARE_REPEATER_FR1.md`, trace item).

---

## Decisions

| ID | Question | Owner | Blocks |
|---|---|---|---|
| X-1 | Window reply: A, B or C | Firmware + app | X-1 |
| X-2 | FR#2 takes FR#1's record: allowed, or refused | Firmware + server | X-2 |
| X-3 | Proof required on all boards | Firmware + app | X-3 |

## Not changed in this package (still open)

From `docs/team/`: Receiver FW-1, FW-2, X1/RX-D3, F-1, F-3, F-5; Gateway ESP32 G5, G7, D-4; Gateway FR F1; Repeater FR#1 R1/R2/R4; Repeater FR#2 R6 (number rule). Their status is unchanged by this package.
