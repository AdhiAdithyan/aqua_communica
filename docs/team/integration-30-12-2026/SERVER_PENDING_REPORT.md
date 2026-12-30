# Server team: what is pending for the app (30-12-2026)

For: the server team and the project owner.
Source: `SERVER.md`, `QUESTIONS_SERVER.md`, `APP.md`, server answers `SERVER_ANSWERS_INTEGRATION_30-12-2026.md`, `Backend.zip` (12:18, 30-12-2026, checked against main `db2998b`).

The app cannot be finished until items 1 to 5 are done. Items 6 to 9 are needed for a full release but do not block the rest of the work.

## Summary table

| #   | Item                                                                           | Ref            | Priority              | Blocks                                      |
| --- | ------------------------------------------------------------------------------ | -------------- | --------------------- | ------------------------------------------- |
| 1   | Customer transfer OTP routes: built in zip; app done (PR #208); live test open | SERVER-17      | Done (live test open) | Transfer live test                          |
| 2   | BLE key fingerprint match                                                      | Q1, SERVER-5   | Critical              | Bluetooth commands in production            |
| 3   | Repo visibility and history check                                              | Q13, SERVER-16 | High (security)       | Nothing in the app; must be done now        |
| 4   | Commit the server tree                                                         | Q13, SERVER-6  | High                  | Re-check of app against current server      |
| 5   | Test Receiver on the bench                                                     | Q12, SERVER-10 | High                  | Live pump test (APP-6), live writes (APP-8) |
| 6   | Wording for I13, I14, I19                                                      | Q3, SERVER-4   | Medium                | Config rule texts in the app                |
| 7   | Release test with `cleared`                                                    | Q7, SERVER-12  | Medium                | Release path confidence                     |
| 8   | Document `device-delete/`                                                      | Q10, SERVER-7  | Low                   | Docs only                                   |
| 9   | Rebuild source zip without secrets                                             | SERVER-3       | Medium                | Future zips                                 |

## 1. Customer transfer OTP routes (SERVER-17, critical)

**Status (30-12-2026): done in code.** Server routes are in `Backend.zip` (12:18). App transfer fix merged in PR #208. Live test still open.

**What.** Product decided every customer transfer needs an OTP to the account holder. Today the one-call route `POST /api/v1/customers/{id}/transfer-ownership` completes with no code.

**Why.** A parent_user session alone can move all sites, devices and family. That is a security gap.

**Options.**

| Option                                                                                          | Pros                                                             | Cons                                                             |
| ----------------------------------------------------------------------------------------------- | ---------------------------------------------------------------- | ---------------------------------------------------------------- |
| A. Two new routes (`request`, `confirm`) with the one-call semantics; remove the one-call route | One contract for the app; keeps holder's login; matches decision | Server work; app code-entry step needed                          |
| B. Use the existing apk OTP routes (`apk/transfer-ownership/{pk}/`, `.../verify/`)              | Already built and tested on the server                           | Deletes the holder's login and family; not the decided semantics |
| C. Add `otp` to the one-call body in two calls on the same route                                | No new URL                                                       | Unclear contract; easy to misuse                                 |

**Recommendation.** A. B is not acceptable as it stands, because the holder would lose their login. C is harder to test and to document.

**Needed from server.** The routes and the answer to the question: keep or change the apk and web OTP routes (they delete the holder's login).

**Done when.** The one-call route returns 404 or 405. A transfer needs a valid code. Wrong, expired and reused codes are refused. Holder keeps login after a completed transfer.

## 2. BLE key fingerprint match (Q1, SERVER-5, critical)

**What.** The server signs Receiver commands with `BLE_APP_KEY_HEX`. The Receiver firmware holds the same 32-byte key. Q1 says the key is not set on the test server, so the match is not confirmed.

**Why.** If the keys differ, every Bluetooth command is refused by the Receiver. Production would break after release.

**Options.**

| Option                                                                                       | Pros                                      | Cons                                                                        |
| -------------------------------------------------------------------------------------------- | ----------------------------------------- | --------------------------------------------------------------------------- |
| A. Compare fingerprints: `ble_key_fingerprint` on the server, the same check on the firmware | No key value leaves the team; quick; safe | Needs both sides to run the check                                           |
| B. Replace the key on both sides                                                             | Certain match                             | Receiver firmware must be re-flashed; old Receivers stop working; more risk |
| C. Assume match and test on bench only                                                       | No server work                            | Not proven; mismatch found late                                             |

**Recommendation.** A now. Do not rotate the key alone (B needs a firmware change and a plan).

**Warning.** Do not write the key or any part of it in a doc, chat or ticket. Fingerprint only.

**Needed from server.** The fingerprint from `ble_key_fingerprint` on the production server. From firmware: the same fingerprint from the Receiver build.

**Done when.** Fingerprints match and the result is written in the close document.

## 3. Repo visibility and history check (Q13, SERVER-16, high, security)

**What.** Server answer says the repo is private. `gh repo view itsoftland/AquaCommunica` reports PUBLIC on 30-12-2026. The zip holds `.env` and database dumps.

**Why.** If `.env`, `backups/` or `*.dump` were ever committed and the repo is public, anyone can read them.

**Options.**

| Option                                                                                       | Pros                          | Cons                                                      |
| -------------------------------------------------------------------------------------------- | ----------------------------- | --------------------------------------------------------- |
| A. Check visibility, search history for `.env`, `backups/`, `*.dump`; make private if public | Closes the risk; clear answer | Needs the owner of the repo                               |
| B. Only confirm the answer from the server team                                              | No change                     | Does not match `gh`; risk stays                           |
| C. Rotate all secrets now                                                                    | Covers the worst case         | Heavy; Receiver key rotation breaks firmware (see item 2) |

**Recommendation.** A, first. Rotate only if history shows secrets were committed.

**Warning.** Do not rotate secrets before the history check. Do not put secret values in any doc.

**Needed from server.** Visibility answer in writing; history check result.

**Done when.** Visibility confirmed; history check recorded (no values).

## 4. Commit the server tree (Q13, SERVER-6, high)

**What.** Last commit is `bcb4ddf`. The server team has newer changes not committed. The zip (12:18) does not include them.

**Why.** The app is checked against the zip, not the current code. A later change can break the app without anyone noticing.

**Options.**

| Option                                                | Pros                               | Cons                                      |
| ----------------------------------------------------- | ---------------------------------- | ----------------------------------------- |
| A. Commit the tree on a branch and send the commit id | App team can check the real source | Needs the server team's time              |
| B. Send a new zip                                     | Fast                               | Zip is not history; secrets risk (item 9) |
| C. Keep checking the old zip                          | No work                            | Drift grows                               |

**Recommendation.** A. Include the commit id in the next answer.

**Done when.** Commit id received; app check repeated against it.

## 5. Test Receiver on the bench (Q12, SERVER-10, high)

**What.** Live pump tests need a Receiver on the test server with MQTT reachable and `PUMP_COMMANDS_ENABLED` on. Not available yet.

**Why.** Without it, APP-6 (live pump) and APP-8 (live writes that need a device) cannot run.

**Options.**

| Option                                         | Pros                 | Cons                              |
| ---------------------------------------------- | -------------------- | --------------------------------- |
| A. Bench Receiver connected to the test server | Real end-to-end test | Hardware and network setup        |
| B. Simulated Receiver on MQTT                  | No hardware          | Does not prove firmware behaviour |
| C. Wait for production                         | No setup             | Bugs found late                   |

**Recommendation.** A, with B for early checks.

**Done when.** A pump start and stop from the app reaches the Receiver and returns a result.

## 6. Wording for I13, I14, I19 (Q3, SERVER-4, medium)

**What.** Config rules I13, I14, I19 are not written in any document the team has.

**Options.** A. Server team provides the wording. B. Product owner provides it. C. Leave the app texts out.

**Pros and cons.** A and B give the correct texts (quick if available). C is quick but the app shows no text for these rules.

**Recommendation.** A or B. Ask both.

**Done when.** Texts recorded in the docs and the app shows them.

## 7. Release test with `cleared` (Q7, SERVER-12, medium)

**What.** Server accepts `release-device/` with `cleared: true` only when a clear is stored. Code is in place; no live test yet.

**Options.** A. Run the live test on the test server. B. Accept on code review only.

**Pros and cons.** A proves the path; takes a live server and a device. B is fast but leaves the refusal path untested.

**Recommendation.** A when item 5 is ready.

## 8. Document `device-delete/` (Q10, SERVER-7, low)

**What.** Server keeps `device-delete/` (product decision). `docs/API.md` does not describe it.

**Options.** A. Server team adds the entry. B. App team adds it from the server code.

**Pros and cons.** A is accurate; needs server time. B is quick; may drift from the server.

**Recommendation.** A.

## 9. Rebuild source zip without secrets (SERVER-3, medium)

**What.** The zip holds `.env` and dumps. Product answer: it did not leave the company, so no rotation. The zip must still be cleaned before any further sharing.

**Options.** A. Rebuild with `deploy/make_source_zip.sh`. B. Keep sharing as is.

**Pros and cons.** A removes secret files from future zips; one step. B has no work but repeats the risk.

**Recommendation.** A.

**Warning.** Check the new zip contains no `.env`, `backups/` or `*.dump` before sharing.

## App work waiting on the server

- APP-6 live pump: needs item 5.
- APP-8 live writes: needs item 5 and staff test account.
- APP-10 customer write bodies: field check done; live run needs items 4 and 5.
- APP-11 transfer code-entry step: done in PR #208. Live test open.
