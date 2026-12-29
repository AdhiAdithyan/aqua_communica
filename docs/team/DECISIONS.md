# Decisions

Every decision that blocks a fix. Each has an ID, the question, the options, the recommendation, and the items it blocks. Give one letter per decision. A blocked item does not start until its decision is recorded here.

ID scheme (so no two decisions share a number):

- **D-1 to D-5**: from the fix requests of 29-12-2026.
- **CD1 to CD8**: from the configuration close of 29-12-2026.
- **D-3, D-6, D-7, D-8, D-11, D-12** (app only, no prefix clash): from the app fixes list; each row names its items.
- **F-1**: firmware, factory record reporting.

Status column: **Open** until a letter is recorded in the "Decision" column.

---

## Receiver and firmware

| ID | Question | Options (recommended first) | Blocks | Decision |
|---|---|---|---|---|
| D-1 | How does a production Receiver get the key that verifies server-signed commands (AQRC, AQRP, AQRW)? | (a) per-device key written at Give Life; (b) one production key in protected storage. Shared key: a leak affects every unit. | FW-1 | Open |
| D-2 | May the device secret be read over BLE after configuration (`$0,config_check`)? | (a) no: reply `configured` without the secret (recommended); (b) yes, only in an authenticated session. | FW-2, app label flow | Open |
| F-1 | A Receiver with an old factory record refuses a set. Does the check report the factory state? | A. check reply carries it, e.g. `$0,not_configured,factory#` (recommended); B. separate query command; C. no change, app stops on `already_configured`. | Receiver F-1, app A-8, A-9 | Open |

## Gateway

| ID | Question | Options (recommended first) | Blocks | Decision |
|---|---|---|---|---|
| D-4 | `ADD_SOURCE`, `REMOVE_SOURCE`, `FW_UPDATE`: implement on the Gateway, or stop the server publishing them? | (a) implement (`FW_UPDATE` needs a signed update path); (b) server stops publishing them (quick). | Gateway D-4, server SF-1, BE-4 | Open |
| G-D5 | Blank Gateway reports no number (remove the bench UID `0x40000001`)? | (a) blank reports no number (recommended); (b) keep bench number. | Gateway G5 | Open |

## Configuration close (CD)

| ID | Question | Options (recommended first) | Blocks | Decision |
|---|---|---|---|---|
| CD1 | Does the server trust the app's `cleared` flag on release? | B. app sends release only after the unit's `$2,cleared#`, and the server stores that result (recommended); A. keep trusting the flag (number can be freed while the unit holds it); C. server requires a stored clear, new field. | Server S2, S8 | Open |
| CD2 | Reset of a never-cleared unit (it still advertises its number)? | B. refuse unless cleared, or the technician confirms the unit is dead and gone (recommended); A. allow as now; C. allow with a warning. | Server S3 | Open |
| CD3 | Replace of a registered old unit that was never cleared? | A. refuse until the old unit is cleared (recommended); B. allow and clear the old record on the server (old unit still advertises the number). | Server S1 | Open |
| CD4 | Unreadable stored secret (key changed)? | A. return `secret_unreadable` 409, show "contact support" (recommended); B. keep the generic server error. | Server S4 | Open |
| CD5 | Bluetooth name reuse after 9999? | A. never reuse; stop at 9999 and open a new series (recommended); B. reuse, checking the scan first. | Server S6 | Open |
| CD6 | Wrong `enc_uid` answer? | A. the app stops and the server reissues the details (recommended); B. the app retries once with the same details. | Server S5, app A1 path | Open |
| CD7 | Site device link in the live build (Assign and Replace of a Receiver cannot confirm)? | A. connect the real device link in the live build (recommended); B. keep the stub, do the site step by hand. | App APP-D1 | Open |
| CD8 | Keep the Receiver secret on the phone after a set? | A. do not keep it after the set is confirmed (recommended); B. keep it in secure storage. | App APP-C (same as D-5 in fix requests) | Open |

## Server and app (fix requests)

| ID | Question | Options (recommended first) | Blocks | Decision |
|---|---|---|---|---|
| D-5 | Delete the stored secret on the phone after a give? | Same as CD8. Record one answer and point the other at it. | App APP-C | Open |
| D-3 (battery) | Battery warning threshold | Closed: server and app both use `<= 3200 mV` (critical `3000`), and `< 20 %` only with no voltage. | none | Closed |

## App

| ID | Question | Options (recommended first) | Blocks | Decision |
|---|---|---|---|---|
| D-3 (app) | Level hidden during a pump run: keep it hidden, or show it when not stopping? | (a) keep hidden (safe, recommended); (b) show when not stopping. | App A-4 | Open |
| D-6 | Gateway checksum vector in app tests | Done (app A-7). | none | Closed |
| D-8 | Keep sharing a Gateway between tanks, with a note | Done (app A-8: note shown). | none | Closed |
| D-11 | Family member acknowledges alerts? | No (recommended, done: Ack hidden for child users). | none | Closed |
| D-12 | Password change at first sign-in? | (a) yes: server flag and app step (recommended for new owners); (b) no: emailed password stays. | App A-13 | Open |

Note: the app's "D-3 (app)" and the battery "D-3" are different decisions. The app one is about the level screen.

---

## Who records a decision

- The owner of the decision writes the letter in the "Decision" column and the date, in a pull request that changes this file.
- Items that were blocked start after that merge.
