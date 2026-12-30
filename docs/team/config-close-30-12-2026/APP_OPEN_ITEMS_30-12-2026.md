# App open items: configuration close, 30-12-2026

Checked against app `main` 98da793 (30-12-2026). Items closed since: AQRX- receiver name (PR #215), error texts (PRs #214, #216).

## Done since the first check (30-12-2026)
- Replace asks about the old unit before the number is written, sends `old_unit`, and reads `can_replace` and `replace_problem` first (PR #192; `device_service_screen.dart:565-593`).
- Release and reset send `cleared: true` (PR #192; `auth_repository.dart:503`, `device_service_screen.dart:467`).
- "No data" comes from the server's `state` (`COMM_LOSS`, `WAIT_FRESH`), not a fixed 600 s age (PR #193; `level_rules.dart`).
- Server answers: `SERVER_TEAM_ANSWERS_30-12-2026.md`.

## A4 full fix: record the check reads blank
- Problem: the Receiver answers `$1,already_configured#`, then the check says `$0,not_configured#`. The app cannot clear the record.
- Example: Receiver answers `$1,already_configured#`, then check says `$0,not_configured#`.
- Option: send `$2` clear without the check gate.
- Pro: frees a stuck record.
- Con: clear sent for a record the app cannot read; wrong-record risk.
- Needs: firmware answer (see firmware items) and your go-ahead.

## A7: replace proof source
- Rule: proof must come from `device-details`, not the replace answer. The code does this (`auth_repository.dart`: `deviceReplaced` sends no proof).
- Pro: matches firmware.
- Con: not yet proven on the bench.
- Needs: bench test.

## A8: Gateway reply length
- Status: `configReplyMtu = 162` (`config_link.dart:14`), 159 bytes of payload. Receiver reply is 159 bytes.
- Gateway reply length not measured.
- Example: Gateway reply of 160 bytes. Each BLE notification is a separate string; the app does not reassemble. The first chunk fails the `#` parse, and the app shows "The device sent an answer that is not understood." (`config_link.dart`, about lines 401-403). It retries once, then stops.
- Fix: raise `configReplyMtu` if the Gateway reply is over 159 bytes.
- Needs: bench test.

## A9 / D1: release sends `cleared: true` (done, PR #192)
- Was: `device_service_screen.dart:456` always sent `releaseDevice(_cleared!, cleared: true)`.
- Now: server answer 3 (option B): release is sent only after the clear reply; dead or lost units send `old_unit: "released"`.
- Pro of keeping: one fewer wait. No need to wait for the device's `$2,cleared` reply to be stored.
- Con: a number is freed while the unit may still hold it.
- Pro of option B (release only after `$2,cleared` is stored on the server): safe.
- Con of option B: a lost clear reply blocks release until retried.
- Note: release is a server call. There is no offline path.
- Needs: server decision on D1.

## D8: secret codes kept on phone
- Code: `given_devices.dart` stores the identity, including the secret, in secure storage.
- Pro: reprint and replace read the stored record locally, without a server call.
- Con: secret stays on the phone after set.
- Con: the label prints the secret when its flag is set (`label_printer.dart:173`), so the secret also leaves the phone on paper.
- Needs: your decision (D8).

## APK doc §3: repeated-set wording
- Option A: restore the "Clear first" text from the APK doc.
  - Pro: clear-first order is clear for the technician.
  - Con: the Reset step cannot clear a record the check reads blank (dead end).
- Option B: keep the PR #187 text ("Do not send the details again. Tell the support team.").
  - Pro: no dead end.
  - Con: no clear step is offered.
- Needs: your decision.

## Error mappings
- `secret_unreadable` and `old_unit_not_cleared` have no messages in `lib/core/api_error.dart` yet.
- Needs: server to add the codes first.

## Bench tests
- APK doc tests 1a, 1b, 2, 2b, 3, 4, 4b not run.
- Unit tests: `flutter test` passes (498 pass, 8 skipped).

## Process
- PRs #187 and #188 merged with no CI checks and no review.
