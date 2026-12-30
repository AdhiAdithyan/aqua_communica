# Server developers: mismatches, issues and tasks (30-12-2026)

Repo: `Backend` (the zip as received 30-12-2026; not in git, see SERVER-6). Paths are inside `Backend/`.
Each item: what is wrong, where, an example, options with pros and cons, the recommendation, what is needed, and when it is done.
Decision IDs CD1 to CD6 are in `docs/team/config-close-30-12-2026/APP_AND_SERVER_CONFIGURATION_CLOSE_29-12-2026.md`.

## Current test results

- `manage.py test apps` on PostgreSQL 16: 636 tests, 0 failures, 0 errors.
- `manage.py test apps --settings=backend.test_settings` (SQLite): fails at migration `0050_issued_name_unique` (see SERVER-1).

## Status of the configuration items

Updated 30-12-2026 from `SERVER_ANSWERS_INTEGRATION_30-12-2026.md`, checked against `Backend.zip`.

| Item                                | Status now                                           | Detail                                                            |
| ----------------------------------- | ---------------------------------------------------- | ----------------------------------------------------------------- |
| S1 replace checks old unit          | Done                                                 | `production/device.py` replace returns 409 `old_unit_not_cleared` |
| S2 release trusts `cleared`         | Answered (Q7): accepted, stored with user and time   | SERVER-12                                                         |
| S3 reset on never-cleared unit      | Answered (Q6): refused, done 30-12-2026              | SERVER-11                                                         |
| S4 unreadable secret                | Done                                                 | `_unreadable()` returns 409 `secret_unreadable`                   |
| S5 wrong `enc_uid`                  | Answered (Q8): `enc_uid` not stored, made per answer | SERVER-13                                                         |
| S6 name reuse after 9999            | Answered (Q5): never reused, series stops            | SERVER-9                                                          |
| S7 secret in responses              | Answered (Q11): three production calls only          | SERVER-15                                                         |
| S10 registration, recreate, replace | Reviewed (Q9); replace `old_unit` mismatch fixed     | SERVER-14                                                         |
| S11 I13, I14, I19                   | Open: wording not available (Q3)                     | SERVER-4                                                          |

---

## SERVER-1. Test settings do not run without PostgreSQL (fix)

**Status (30-12-2026): done.** Server answers: `backend.test_settings` now runs on PostgreSQL; SQLite not supported.

**What.** `backend/test_settings.py` says it runs "without PostgreSQL". It does not: migrations `apps/core/migrations/0050_issued_name_unique.py` and `0057_device_name_unique.py` run `DO $$` blocks.

**Example.** `manage.py test apps --settings=backend.test_settings` fails with `django.db.utils.OperationalError: near "DO": syntax error`.

**Options.**
- A. Skip the SQL on non-PostgreSQL engines in those two migrations. Pros: SQLite tests work. Cons: the SQLite schema lacks the unique indexes; tests may pass that PostgreSQL would fail.
- B. Correct the docstring and `docs/TESTING.md`: PostgreSQL is required. Pros: honest, no risk. Cons: no fast test run.

**Recommendation.** B now. A only if a fast test run is wanted, and then add a PostgreSQL run in CI.

**Done when.** The docstring and `docs/TESTING.md` match what runs.

---

## SERVER-2. Stale comment on reset (fix)

**Status (30-12-2026): done.** Comment and tests match what the app sends.

**What.** `apps/apk/views/apk/production/device.py`, `ResetDeviceView` docstring (around lines 704 to 709), says the app sends neither `cleared` nor `old_unit`. Since PR #192 the app sends `cleared: true` after a clear reply.

**Example.** A developer reads the docstring, decides the app never sends `cleared`, and removes the `cleared` check. Release and reset then accept units that were never cleared.

**Options.** Update the comment only. Pros: one line. Cons: none.

**Done when.** The comment says what the app sends now, and the test for reset with `cleared` is named after it.

---

## SERVER-3. Secrets in `Backend.zip` (security, now)

**Status (30-12-2026): no rotation.** Product owner: the zip did not leave the company (Q2). Zip hygiene still applies: rebuild with `deploy/make_source_zip.sh`.

**What.** `Backend.zip` contains `.env`, `DEVICE_SECRET_KEY.md`, and two database dumps in `backups/` (`aqua_20261222_121930.dump`, `aqua_20261223_034227.dump`). The file contents were not read for this document. Do not paste them anywhere.

**Example.** The zip goes to an outside developer. The developer has the server secrets and the customer data in the dumps.

**Options.**
- A. Rebuild the zip with `deploy/make_source_zip.sh`, which refuses `.env`, `backups/` and dumps. Pros: already in the repo. Cons: the old zip is still out there.
- B. Also rotate the secrets in `.env` if the zip has left the team. Pros: stops the old copy from working. Cons: the rotation has side effects (see warning).

**Warning.** Do not rotate `BLE_APP_KEY_HEX` alone. Every Receiver holds the same key, so a new key needs a firmware update on every Receiver first (SERVER-5).

**Done when.** `unzip -l` on the new zip shows no `.env`, no `backups/` and no dumps. The rotation decision is written down.

---

## SERVER-4. Open configuration rules I13, I14, I19 (answer 9)

**Status (30-12-2026): open.** Server has no wording for I13, I14, I19. Needs the text from product or the app team (Q3).

**What.** The server-only identity rules are not yet written in the server text or docs. Answer 9 in `SERVER_TEAM_ANSWERS_30-12-2026.md` is partly done.

**Example.** The app shows a rule message the server does not document. Nobody can tell whether the message or the rule is wrong.

**Done when.** Each of I13, I14, I19 is written in the server docs with the text the app shows, and answer 9 is marked done.

---

## SERVER-5. The Receiver app key must match (critical)

**Status (30-12-2026): open, critical.** Not confirmed. Fingerprint steps in Q1: `ble_key_fingerprint` exists in the zip. Waiting for key owner and firmware fingerprint.

**What.** The server signs Bluetooth frames with `BLE_APP_KEY_HEX` (32 bytes, `apps/data_api/ble.py`). The Receiver checks them with its own 32-byte key (`AM_KEY_LEN` 32). If the two differ, every signed command is refused with `BAD_AUTH`.

**Example.** The server signs a start frame. The Receiver answers AQRA result 4 (`BAD_AUTH`). The app retries once, gets 4 again, and shows an error. The pump does not start.

**Options.**
- A. Key owner confirms in writing that the values are equal, per production batch. Pros: no change. Cons: relies on a person.
- B. Store the key in a way both sides can check, for example a key fingerprint compared at setup. Pros: automatic check. Cons: firmware and server change.

**Recommendation.** A now, B later.

**Warning.** The key value must not be written in any doc, chat or ticket.

**Done when.** The key owner confirms in writing. The fingerprint or confirmation is in the close document.

---

## SERVER-6. Commit the server tree (answer 13)

**Status (30-12-2026): conflict to resolve.** Server answer: in git, newer changes not committed since `bcb4ddf`, repo private. `gh` reports the repo as PUBLIC. See SERVER-16.

**What.** The server tree is not in git. Changes cannot be reviewed or reverted, and the repo does not show the server state.

**Example.** A bug is found in a server view. No commit shows when it was added or who changed it.

**Options.** Commit the full tree to a server repo, excluding `.env`, `backups/` and dumps (add to `.gitignore`). Pros: history and review. Cons: needs a repo and a clean-up first.

**Done when.** The server tree is in git, and `git ls-files` shows no `.env`, `backups/` or `*.dump`.

---

## SERVER-7. `device-delete/` route not used by the app (decided: keep)

**Status (30-12-2026): keep (product, Q10).** Server answer: kept and documented. `docs/API.md` update still to do.

**What.** `apps/apk/urls.py` has `device-delete/`. The app does not call it. `docs/API.md` does not describe it.

**Example.** A route exists that can remove a device record, with no client and no documentation. Someone may call it by mistake.

**Options.**
- A. Remove the route. Pros: smaller attack surface. Cons: any future client must add it back.
- B. Keep and document it in `docs/API.md`, with who may call it. Pros: no loss. Cons: an undocumented-until-now action stays available.

**Recommendation.** B if the operations team uses it; A otherwise.

**Done when.** The decision is written and the route is either removed or documented.

---

## SERVER-8. Freshness states for "No data" (confirm)

**Status (30-12-2026): answered (Q4).** Limit: 600 s or announced next report + 120 s, whichever is longer. Product accepted this rule (D4).

**What.** The app shows "No data" only when the server state is `COMM_LOSS` or `WAIT_FRESH` (PR #193). The app no longer checks data age, so if the server keeps `OK` while data is old, the app shows a stale level as live.

**Example.** A transmitter stops reporting. The server keeps state `OK` and the last level. The app shows the level and a running pump as live.

**Options.** Server sets `COMM_LOSS` or `WAIT_FRESH` after a set time without data. Pros: app is correct without a 600 s rule. Cons: server needs a clear rule for the time.

**Needed.** The time rule and the state logic, in writing.

**Done when.** A test shows the state changes after the transmitter stops, and the team accepts the time rule.

---

## SERVER-9. Bluetooth name reuse after 9999 (confirm, S6)

**Status (30-12-2026): answered (Q5).** Names are never reused; series stops at 9999 with `bluetooth_names_used_up`.

**What.** Bluetooth names are `SILTX` or `SILRX` plus four digits. Migrations `0050_issued_name_unique` and `0057_device_name_unique` add uniqueness. Confirm what happens after 9999.

**Example.** The 9999th Receiver is set up. A new allocation wraps to `SILRX0000`. The app finds the old unit in a scan and reads the wrong one.

**Options.** Never reuse a name; open a new series after 9999 (CD5 option A). Pros: no wrong unit found. Cons: name format changes.

**Done when.** A test shows the 10000th allocation does not reuse an existing name, or the team writes down the chosen rule.

---

## SERVER-10. Test Receiver for live pump tests (support)

**Status (30-12-2026): open.** Not available yet (Q12): needs a Receiver on the bench, MQTT reachable, `PUMP_COMMANDS_ENABLED` on.

**What.** The live pump test needs a Receiver online on the test server. Without one, the command gets `409 receiver_offline`.

**Example.** `POST /api/v1/devices/{uid}/commands` returns `409 receiver_offline`, message "Use Bluetooth next to the Receiver."

**Options.** A test server with a Receiver on the bench. Pros: real end-to-end. Cons: needs hardware and an operator.

**Done when.** A test server with a Receiver is available, and APP-6 runs there.

---

## SERVER-11. Reset of a never-cleared unit (S3, decision)

**Status (30-12-2026): done (Q6).** Reset without a clear is refused with 409 `device_not_cleared`.

**What.** `ResetDeviceView` (around lines 742 to 744): when the app sends neither `cleared` nor `old_unit`, the server records `cleared (not stated by the app)` and resets. A unit that was never cleared can be reset.

**Example.** Unit `SILRX0004` was never cleared and keeps advertising. A technician resets. The server marks `0004` dead. The unit still advertises it, and the number cannot be used again.

**Options.**
- A. Keep. Pros: no blocked technicians. Cons: a unit that still advertises can be reset.
- B. Refuse reset unless the unit was cleared, or the technician confirms it is dead and gone (`old_unit: "released"`). Pros: prevents the orphan. Cons: technicians need the confirmation step.

**Recommendation.** B. The app already has the `released` path for dead units.

**Needed.** Owner decision (CD2).

**Done when.** Reset of an uncleared unit is refused without the confirmation, with a test.

---

## SERVER-12. Release trusts `cleared` (S2, answered, test needed)

**Status (30-12-2026): answered (Q7).** Accepted when the clear is stored; refused otherwise. Differs from the proposal. Test still to run.

**What.** Answer 3 chose option B: release accepts `cleared` only after the clear reply is stored. The code path is in `ReleaseDeviceView` (around line 891, `device_not_cleared`). No test was run for the case `cleared: true` with no stored clear.

**Example.** The app sends `cleared: true` after a lost clear reply. Without the check, the server returns the number to stock while the unit still holds it.

**Done when.** A test shows release with `cleared: true` and no stored clear returns `409 device_not_cleared`.

---

## SERVER-13. Wrong `enc_uid` answer (S5, confirm)

**Status (30-12-2026): answered (Q8).** `enc_uid` is made per answer. If the secret cannot be read: 409 `secret_unreadable`.

**What.** After a key change, the server may create details with a wrong `enc_uid`. The Receiver refuses them with `$1,format_error#`, and the app shows "the device did not accept the details" with no reason.

**Options.** Add a server check that `enc_uid` matches the current key before the details are returned. Pros: the error shows at the server. Cons: the server must hold the same key rules as the Receiver.

**Done when.** A reissue after a key change produces details the Receiver accepts, or the server refuses with a clear code.

---

## SERVER-14. Registration, recreate and replace flow not reviewed (S10)

**Status (30-12-2026): reviewed (Q9).** One mismatch found (replace did not send `old_unit`), fixed in the new app.

**What.** The flow in `production/device.py` (registration around lines 203 to 327, recreate around 508 to 606, replace around 662 to 704) was not reviewed against the firmware replies `already_configured` and `busy`.

**Example.** A unit is recreated after a failed registration. The firmware answers `already_configured`; the server may not handle it the same way.

**Done when.** Each flow is compared with the firmware replies in COMMAND_MATRIX C-4, and any mismatch is logged as a new task.

---

## SERVER-15. Secret in device responses (S7, confirm)

**Status (30-12-2026): answered (Q11).** `secret_code`, `enc_uid`, `proof` only from `create-device/`, `recreate-device/`, `device-details/`.

**What.** `device_data` returns `secret_code` and `proof` to the app (`production/device.py`, `device_data`). The app needs them to configure a device by design. Confirm no other endpoint returns them.

**Options.** Keep by design and document it in `docs/API.md`. Pros: the app works. Cons: any client with the token sees the secret.

**Done when.** The secret-returning endpoints are listed in `docs/API.md`, and no other endpoint returns them.

---

## SERVER-16. Server repo visibility and history (security, high)

**What.** The server answer (Q13) says the repo is private. `gh repo view itsoftland/AquaCommunica` reports PUBLIC (30-12-2026).

**Why it matters.** The zip holds `.env` and database dumps. If any were ever committed, anyone can read them.

**Do now.** Confirm the visibility. Check git history for `.env`, `backups/` and `*.dump`. Make the repo private if it is public and should not be.

**Warning.** Do not rotate secrets before the history check. Do not put secret values in any doc.

**Done when.** Visibility is confirmed in writing, and the history check result is recorded.

---

## SERVER-17. Customer transfer needs an OTP step (decided 30-12-2026, critical)

**Status (30-12-2026): server routes built; app done (PR #208).** `Backend.zip` (12:18) has `transfer-ownership/request` and `/confirm` (`TransferConfirmView`: holder keeps login and session; `confirm_transfer_keeping_holder`). One-call route is gone from `data_api/urls.py`. Not live-tested. Open: live check of 404/405 on the one-call route; server team answer on keeping the apk and web OTP routes.

**What.** Product decision: every customer account transfer needs an OTP sent to the account holder. Today the one-call route `POST /api/v1/customers/{id}/transfer-ownership` (`customer_views.py`, `ownership.transfer_now`) completes with no code. A parent_user session alone is enough.

**Why it matters.** Anyone who holds a session can move all sites, devices and family away without a second check. The OTP flow on the apk and web routes exists, but it deletes the holder's login, which the one-call semantics must not do.

**Request.** Replace the one-call route with two steps. Keep the one-call semantics of `transfer_now`: holder keeps login, every site and device with settings, history and alerts moves to the new owner, family (child users) removed, new owner emailed the sign-in.

1. `POST /api/v1/customers/{id}/transfer-ownership/request` with the new owner body (same fields as `NewOwnerSerializer`, no password). Send a 6-digit code to the holder's email. Reply 202: `transfer_id`, `otp_expires_at`, `expires_in_seconds`, `otp_sent_to` (masked). Same rules as the apk flow: 5 minutes, 5 wrong codes cancel, 5 requests per hour.
2. `POST /api/v1/customers/{id}/transfer-ownership/confirm` with `{transfer_id, otp}`. A right code runs the `transfer_now` steps in one transaction. Reply 200 with the same fields as the apk verify reply (`transfer_id`, `status`, `completed_at`, `new_owner`, `removed_users`).
3. Both steps accept `Idempotency-Key`. Same key again changes nothing.
4. Remove the one-call `POST` route after the new steps are live. Do not leave it callable without a code.
5. Holder's own session is not ended by the confirm step.

**Questions for the server team.**
- Keep or change the apk and web OTP routes? They delete the holder's login. Product has not decided those for the web.
- Reuse `request_transfer` for step 1 and split `transfer_now` for step 2, or write new code?

**Options.**
- A. Two new routes as above, one-call route removed. Pros: one contract for the app. Cons: server work and app code-entry step.
- B. Add `otp` to the existing one-call body in two calls on the same route. Pros: no new URL. Cons: unclear contract; easy to misuse.

**Recommendation.** A.

**Needed.** Server team builds the routes. App team adds the code-entry step after the contract exists (APP-11).

**Done when.** The one-call POST returns 404 or 405. A transfer needs a valid code. Wrong, expired and reused codes are refused. Holder keeps login after a completed transfer. Tests cover each refusal and idempotent retry.
