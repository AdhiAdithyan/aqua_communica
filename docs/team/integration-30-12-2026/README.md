# Integration check: app, server, firmware (30-12-2026)

Checked: app `main` d611645 (PRs #194 to #222 merged, 30-12-2026); server code from `Backend.zip` (12:18, 30-12-2026; no git history in the zip); server answers `SERVER_ANSWERS_INTEGRATION_30-12-2026.md`; firmware from `Firmware codes.zip` (29-12-2026 builds; 30-12-2026 source zips, 18:03). Firmware answers: none received.

## Files, by owner

| File                                   | For                 | What it holds                                                     |
| -------------------------------------- | ------------------- | ----------------------------------------------------------------- |
| [APP.md](APP.md)                       | App developers      | Mobile tasks, each with evidence and done-when                    |
| [APP_PENDING_30-12-2026.md](APP_PENDING_30-12-2026.md) | App developers | Summary of pending app items, by blocker, with refs to APP.md |
| [SERVER.md](SERVER.md)                 | Server developers   | Server tasks, security items, test fixes                          |
| [FIRMWARE.md](FIRMWARE.md)             | Firmware developers | Firmware questions and gaps against the app                       |
| [SERVER_PENDING_REPORT.md](SERVER_PENDING_REPORT.md) | Server developers | Nine server items the app waits on, with options and pros and cons |
| [FIRMWARE_REQUEST_30-12-2026.md](FIRMWARE_REQUEST_30-12-2026.md) | Firmware developers | Request for firmware answers Q1 to Q8, with pros and cons |
| [PRODUCTION_COMM_REPORT_30-12-2026.md](PRODUCTION_COMM_REPORT_30-12-2026.md) | Everyone | Production comm issues by developer: where, example, pros and cons, action |
| [TESTING_PLAN_30-12-2026.md](TESTING_PLAN_30-12-2026.md) | QA, developers | Combined test levels L1 to L5 and areas A to J |
| [COMMAND_MATRIX.md](COMMAND_MATRIX.md) | Everyone            | Every command, code and frame: app, server, firmware side by side |

Each task has an ID, an owner, and a done-when line.

Questions to answer, one file per team: `QUESTIONS_FIRMWARE.md` (8), `QUESTIONS_SERVER.md` (14), `QUESTIONS_PRODUCT_OWNER.md` (4 decisions). IDs stay the same when a task moves between files.

## Status

| Link                              | Result                                                                                                                      | Evidence                                                                             |
| --------------------------------- | --------------------------------------------------------------------------------------------------------------------------- | ------------------------------------------------------------------------------------ |
| App to server, HTTP paths         | Match. Every path the app calls has a server route.                                                                         | Route files `apps/apk/urls.py`, `apps/core/urls.py`, `apps/data_api/urls.py`         |
| App to server, read calls (live)  | 6 of 6 pass                                                                                                                 | `flutter test test/live_server_test.dart` against local server, parent_user seeded   |
| App to server, Bluetooth signing  | Pass: `ble-command` returns a 32-byte signed frame                                                                          | Same live run                                                                        |
| App to server, pump command       | Not verified. Local test gets `409 receiver_offline` (no live Receiver). Expected by design.                                | Same live run with `LIVE_PUMP=true`                                                  |
| Server unit tests                 | 636 pass on PostgreSQL 16 (older zip). Server answers say 691 pass on its test server.                                      | `manage.py test apps`                                                                |
| App unit tests                    | 501 passed, 8 skipped (main bd16d50)                                                                                        | `flutter test`                                                                       |
| Server answers 30-12-2026         | Received. Status per question in QUESTIONS_SERVER.md                                                                        | Open: Q1 key fingerprint, Q3 I13/I14/I19 text, Q12 test server, Q13 repo visibility. |
| App to Receiver, Bluetooth        | Match: UUIDs, frame sizes, command codes 0x01, 0x02, 0x03, 0x10, 0x30, state list (9 states), result codes                  | Firmware `RECEIVER/components/aqua_mgmt/include/aqua_mgmt.h`, `aqua_control.h`       |
| App to Receiver, signing layout   | Match: AQRC 32 bytes, AQRP 64 bytes, HMAC over the same bytes                                                               | `apps/data_api/ble.py` against `aqua_mgmt.h`                                         |
| App to Receiver, signing key      | NOT verified. Server `BLE_APP_KEY_HEX` must equal the Receiver key. The key is not in either tree and is not recorded here. | Owner of the key must confirm (SERVER-5)                                             |
| App to Gateway, TX, FR2 Bluetooth | Not built in the app                                                                                                        | COMMAND_MATRIX rows G-1 to G-3                                                       |
| Wi-Fi (0x11) on Receiver          | Firmware only, not built. In scope for the app (product decision D1), waiting for FIRMWARE-3.                               | COMMAND_MATRIX row R-7                                                               |
| OTA (0x20) on Receiver            | Firmware only. Not decided: waiting for Q3 (FIRMWARE-3). Server refuses it by design.                                       | COMMAND_MATRIX row R-8                                                               |

## Older documents

These are superseded by this folder for status. They are kept for history; do not use them for open items.

- `docs/team/APP.md`, `docs/team/SERVER.md`: old open-item lists (statuses out of date).
- `docs/team/FIRMWARE_*.md`, `docs/team/FIRMWARE_REVIEW_29-12-2026.md`: firmware review, still valid for firmware detail.
- `docs/team/config-close-30-12-2026/`: configuration close, answers and questions. Status is as of PR #194. Its status line has not been updated since.
