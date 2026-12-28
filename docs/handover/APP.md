# App developer (Flutter, `aqua_communica`)

Repository: `aqua_communica`, branch `main` (merged through PR #154). Status as of 28-12-2026.

## 1. Merged to main (done, check on a board)

| PR         | Item       | What changed                                                                                      |
| ---------- | ---------- | ------------------------------------------------------------------------------------------------- |
| #126       | A-16       | Re-issue sends only `{sl_no}` as `previous`. The secret no longer travels to the server.          |
| #128       | A-1        | "Next device" does not resend the old serial.                                                     |
| #129       | A-2        | A blank unit (blank name) is found and reset through the server.                                  |
| #130       | A-5        | Replace confirms the unit it wrote to, not a unit with the same name.                             |
| #131       | A-6, A-31  | A Gateway with a second number gets a second Reset.                                               |
| #132       | A-7        | Two-number text says what Reset does.                                                             |
| #133       | A-9        | Change details warns before a factory-record unit loses its number.                               |
| #134       | A-26       | Proof is required on the Bluetooth set; documented; test added.                                   |
| #137       | A-10       | A report answered 404 `device_reset` is dropped, not kept.                                        |
| #138       | A-11       | An unfinished replace stays on the phone until the server knows.                                  |
| #139       | A-12       | The success report is kept on the phone before it is sent.                                        |
| #140       | A-13       | A number made but not written is kept and resumed.                                                |
| #141       | A-14       | A unit holding a reset number is cleared and gets a new number.                                   |
| #142       | A-15       | A reset on an owned device says what to do next.                                                  |
| #143       | A-17       | Serial format checked before Reset or Replace looks it up.                                        |
| #144       | A-19, A-21 | Licence start, end and flag are required; no date fallback; flag as bool, 0 or 1.                 |
| #145       | A-20       | Read-back compares licence seconds, not dates.                                                    |
| #146       | A-18       | Read-back keeps the server's `id`, `uuid`, `enc_uid`.                                             |
| #147       | A-22       | No wait after `not_configured` (test only; the code already had none).                            |
| #148       | A-23       | After a set with no answer, the app reads the unit before it sends again.                         |
| #149       | A-24       | `format_error` texts name their possible causes.                                                  |
| #150       | A-27       | Demo UIDs use the real format (type digit, 8 digits).                                             |
| #151       | A-28       | Demo refuses a reset number (`device_reset`) and answers a repeat report as `already_registered`. |
| #152       | A-25       | On iPhone, "replaced" is judged by this phone's record, not the server's address.                 |
| #153, #154 | docs       | Status rows and the A-29 row.                                                                     |

## 2. Open app items

### 2.1 A-4: wording for "already has details" (OPEN, can do now)

**Problem:** the app says "This device already has details. Clear it or use Reset Device." The source list asks for text that says which device holds a different number and what to do.

**Where:** `lib/ble/config_link.dart:165` and `:196`.

**Example:** unit holds `...05`; the technician has `...12` on screen. Today: "Clear it or use Reset Device." Wanted: "The device holds a different number. Use Reset Device, then give it the new number."

**Options:**

| Option                 | Pros                               | Cons                                  |
| ---------------------- | ---------------------------------- | ------------------------------------- |
| A. Use the source text | Matches the source list. One line. | Text is longer.                       |
| B. Keep as is          | No change.                         | Technicians may clear the wrong unit. |

**Recommendation:** A.

**Check:** a widget or unit test asserts the new text.

### 2.2 A-8: factory block burns a number (BLOCKED on firmware F-1)

**Problem:** a Receiver with an old factory record refuses the set with `already_configured`. The app has already made the number, so it is burned (`fail` report deletes it on the server).

**Example:** Give Life makes `...05`, the set answers `already_configured`, the report `fail` deletes `...05`. The next try makes `...06`.

**Current app behaviour:** the number is made before the set (`give_life_screen.dart`, around lines 169-199). The app stops on `already_configured` only after the number exists.

**What unblocks it:** firmware decision F-1 (see `FIRMWARE_RECEIVER.md`). Once the check reply carries the factory state, the app can check before it makes a number.

**Options for the app, after F-1:**

| Option                                                                 | Pros              | Cons                                                               |
| ---------------------------------------------------------------------- | ----------------- | ------------------------------------------------------------------ |
| A. Check first; if the check says factory, stop before `create-device` | No number burned. | Needs the new check reply field. An older Receiver never sends it. |
| B. Keep the current order; show a clear message after the refusal      | No change.        | Still burns a number each time.                                    |

**Recommendation:** A, once F-1 ships. Keep B as the path for older firmware.

### 2.3 A-9 detection (BLOCKED on F-1)

The change-details warning (PR #133) is shown for every unit. The source asks for a warning only on a factory-block unit. The detection needs the same signal as A-8.

### 2.4 A-3, A-22, A-23, A-30: restart timing (BOARD)

**Problem:** the app waits 2 s after a save or clear (`config_link.dart:50`, `settle`). The firmware restarts about 1 s after the reply on every unit, but only the source says so.

**Options:**

| Option                                       | Pros                    | Cons                                          |
| -------------------------------------------- | ----------------------- | --------------------------------------------- |
| A. Keep 2 s                                  | Safe margin.            | Slower on each save.                          |
| B. Lower to 1.5 s                            | Faster.                 | Less margin on a slow unit.                   |
| C. Wait for the link to drop, then reconnect | Follows the real event. | More code; BLE link loss is not always clean. |

**Recommendation:** keep 2 s until the board test (`BOARD_QA.md`, tests 1 to 3) gives a measured gap. Then choose A or B.

### 2.5 A-29: "tell support" text for a factory record (BOARD)

**Problem:** the Gateway FR accepts a set on a unit with a factory record since item 9 (option 1). The app text for the held-identity case still says "Stop here and tell the support team; do not send it again." (`config_link.dart:191`).

**Example:** technician gives life to a Gateway with a factory record. The set is saved. The app does not show the text, but the wording still exists for units that do refuse (Receiver before F-1).

**Options:** after the board test, remove the wording for gateways only, or keep it for every refusal.

**Recommendation:** wait for the board test on gateway item 9, then decide.

### 2.6 A-25: iPhone (MERGED, not run on a phone)

PR #152 uses this phone's record on iOS. Nothing was run on an iPhone.

**Check:** on two iPhones, replace a unit on phone 1; on phone 2, the working unit must not show "Old device". On phone 1, it must.

**Known trade-off (agreed):** a replace done on another phone is not recognised here; the technician chooses the old unit by hand.

### 2.7 Demo and text items

Demo items A-27 and A-28 are merged. The text in `device_mapping.dart:52` and `give_life_screen.dart:160` says "tell the support team if that does not help". Keep it: the reply codes of the Repeater FR1 and the Gateway clear path are not fully traced yet (see the firmware files).

## 3. Verification before you change anything

- `flutter test` (485 tests on `main` at PR #152; check the count again on your branch).
- `flutter analyze lib test` must be clean.
- For each change, run the test on `main` first and confirm it fails. The team does this for every item.
- Give Life and Reset are tested with the demo (`USE_FAKE_AUTH=true`) and with the live server only on a bench account.

## 4. Known gaps in the app's own docs

- `CONFIG_MISMATCH_DETAIL_28-12-2026.md` and `PENDING_BY_DEVELOPER_28-12-2026.md` still show some items as open. Use `CONFIG_MISMATCH_STATUS_28-12-2026.md` (refreshed through #154) for status.
- `docs/API.md` does not yet document the 404 `device_reset` and 409 `device_assigned` / `device_on_tank` answers for Reset. Add them when you next change the API page.
- An untracked stray file `give_life_screen.dart` is at the repository root. It is not part of any change. Ask the owner before deleting it.
