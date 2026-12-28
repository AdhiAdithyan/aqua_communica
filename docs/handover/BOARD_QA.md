# Board and QA

These checks need real hardware and a real server (a bench account). The source alone cannot close them. Run them after the firmware owners have built their packages with their own toolchains, and after the app build under test is installed.

## Before you start

- Build every firmware package from its own folder. Nothing in the handover has been built or flashed.
- Use bench units and a bench account. Every create uses up a number on the live server. Do not test with a customer's unit or a number that a customer uses.
- Record: app build (branch and commit), firmware version of each unit (the Receiver is 1.2.1), date, phone model and iOS or Android version.
- Keep the serial and UID of every unit you touch. You need them to read the server afterwards.

## Tests

| #   | Test                             | Items              | How                                                                                                                                         | Pass                                                                                                                                                                                                                   |
| --- | -------------------------------- | ------------------ | ------------------------------------------------------------------------------------------------------------------------------------------- | ---------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| 1   | Restart gap, each unit           | A-3, A-30          | Time the reply, then the restart (Receiver, Gateway ESP32, Gateway FR, Repeater FR1, Repeater FR2). Do a save and a clear on each.          | Gap from reply to restart is known for each unit. If the reply is lost in any case, raise the app's `settle` (`config_link.dart:50`) or the firmware owner fixes the restart (see the firmware files, section 3 or 4). |
| 2   | Blank check speed                | A-22               | Check a blank unit with the app and time it.                                                                                                | Returns at once. No 2 s wait.                                                                                                                                                                                          |
| 3   | Lost saved reply                 | A-23               | Save; disconnect during the reply; reconnect; Give Life again.                                                                              | The app reads the unit first and does not send a second set blindly. Read-back matches.                                                                                                                                |
| 4   | Gateway two numbers              | A-6, A-31          | Gateway whose ESP32 and FR hold different numbers. Reset once, then again.                                                                  | First Reset clears one number and says to Reset again. Second Reset clears the FR copy. Server shows both numbers reset.                                                                                               |
| 5   | Replace with two same-name units | A-5                | Two units with the same name nearby, one replaced.                                                                                          | The app writes to and confirms the right unit. If it cannot tell them apart, it refuses.                                                                                                                               |
| 6   | Re-issue sends only serial       | A-16               | Capture the `recreate-device/` body (proxy or log).                                                                                         | `previous` contains only `sl_no`. No `secret_code`.                                                                                                                                                                    |
| 7   | Next device after re-issue       | A-1                | Re-issue, then create the next device.                                                                                                      | The second create has no `previous`.                                                                                                                                                                                   |
| 8   | Blank unit reset                 | A-2                | A unit cleared to its blank name.                                                                                                           | Reset finds it and runs through the server.                                                                                                                                                                            |
| 9   | Factory block (Receiver)         | A-8, A-9, F-1      | Receiver with an AQFI block. Check, then Give Life.                                                                                         | Before F-1 is decided: the app stops on `already_configured` after the number is made; the warning shows. After F-1: the app stops before it makes a number.                                                           |
| 10  | Gateway item 9                   | A-29               | Gateway with an AFID record and no saved record. Give Life. Then a signed pump command.                                                     | The set is saved (not refused). Signed maintenance is refused on that unit (expected under option A in `FIRMWARE_GATEWAY_FR.md`). The "tell support" text does not show.                                               |
| 11  | iPhone, two phones               | A-25               | Replace a unit on phone 1. On phone 2, Reset the working unit.                                                                              | Phone 2 does not mark the working unit "Old device". Phone 1 does.                                                                                                                                                     |
| 12  | TX configured UID and window     | Fix 4, fix 12 (TX) | TX with no factory record, configured. Read it, clear it, read again at 10 s, 90 s and 150 s after the save. Measure current in the window. | The advert carries the configured UID. Connects succeed inside the window. Battery figure recorded.                                                                                                                    |
| 13  | Repeater FR2 resend              | Fix 6 (FR2)        | Save; lose one reply; send the same set again.                                                                                              | The second set answers `saved`. A wrong proof answers `already_configured`.                                                                                                                                            |
| 14  | Gateway busy on check            | Fix 13 (ESP32)     | Reset the FR chip (or hold it busy) and send a check.                                                                                       | `busy` at once; the app retries once after 1 s, then shows "The device is busy" if still busy.                                                                                                                         |
| 15  | Server answers                   | A-10, A-12, A-14   | Report a success for a reset number; report a success twice; Give Life on a reset number.                                                   | 404 `device_reset` then the app drops the report. A repeat answers as the server does (`409 already_registered`, confirm live). The reset text shows.                                                                  |

## Recording a result

For each test, write one line in the status doc or the PR:

`Test N | unit | firmware version | app commit | pass/fail | measured value or the reply seen | date`

A failure goes to the owner of the file named in the test (see `README.md`). Do not change a pass/fail after the fact. Add a new run instead.

## After the board run

- Update `CONFIG_MISMATCH_STATUS_28-12-2026.md`: A-3, A-22, A-23, A-30, A-6, A-29 (and A-25 for the iPhone run).
- If the restart gap is larger than the app's settle, open an app PR that changes `settle` only, with the measured numbers in the PR body.
