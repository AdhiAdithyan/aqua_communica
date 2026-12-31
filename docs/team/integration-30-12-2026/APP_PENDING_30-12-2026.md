# App pending items (30-12-2026)

Checked: app `main` 5467f5c (PR #218 merged). Firmware: `Firmware codes.zip` (18:03, 30-12-2026). Server: GitHub `itsoftland/AquaCommunica` `master` HEAD `0939c56`.

Detail per item: [APP.md](APP.md). Server items: [SERVER_PENDING_REPORT.md](SERVER_PENDING_REPORT.md). Firmware items: [FIRMWARE.md](FIRMWARE.md), [QUESTIONS_FIRMWARE.md](QUESTIONS_FIRMWARE.md).

## Blocked by firmware

| #   | Item                                              | Blocker                                                                                            | Ref                |
| --- | ------------------------------------------------- | -------------------------------------------------------------------------------------------------- | ------------------ |
| 1   | Receiver clear when the check says blank (A4)     | FIRMWARE-1: factory-record bug in `aqua_config.c` (lines 310, 348, 429)                            | APP-2              |
| 2   | Wi-Fi write `0x11` (in scope, D1)                 | FIRMWARE-3: frame spec not received                                                                | APP-4              |
| 3   | TX, FR2, Gateway Bluetooth screens (in scope, D2) | FIRMWARE-6: frame lists not received                                                               | APP-5              |
| 4   | Restart `0x30` (AQRC 48)                          | Removed from 30-12 Receiver source. Decision: firmware restores it, or app uses server cmd 48 only | COMMAND_MATRIX R-4 |
| 5   | Identity write (`config_link.dart`)               | Config service `843c5052` / `843c3001` / `843c3002` missing from 30-12 Receiver source             | FIRMWARE           |

## Blocked by hardware or server

| #   | Item                                                                          | Blocker                                                                        | Ref    |
| --- | ----------------------------------------------------------------------------- | ------------------------------------------------------------------------------ | ------ |
| 6   | Bench checks (a Receiver 1.2.0 `AQRX-` unit is refused at set-up, not set up) | Receiver on the bench (APP-3)                                                  | APP-3  |
| 7   | Live pump test                                                                | Test server with a Receiver (SERVER-10)                                        | APP-6  |
| 8   | Live tests: replace, release, reset                                           | Same as 7                                                                      | APP-7  |
| 9   | Live tests: staff customer write calls                                        | Same as 7                                                                      | APP-8  |
| 10  | Customer write bodies field by field, live run                                | Same as 7                                                                      | APP-10 |
| 11  | Customer transfer code-entry: live test                                       | Server routes `transfer-ownership/request` and `/confirm` built; live run open | APP-11 |

## App work, no blocker

| #   | Item                                                                                                                                                                                                     | Ref           |
| --- | -------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- | ------------- |
| 12  | Mismatch branch cleanup (A10)                                                                                                                                                                            | APP-9         |
| 13  | Production response fields (`assigned`, `bt_address`, `can_*`, `cleared`, `configurable`, `configure_message`, `recreate_problem`, `tank_linked`, `unit_holds_number`): check against server serializers | Not in APP.md |
| 14  | Reset on a blank unit: confirm `$2,not_configured#` (29-12 firmware reply to clear) is handled as intended                                                                                               | Not in APP.md |

## Done this session (for reference)

- Error texts for every production and pump code: PR #199, #214, #216 (APP-1).
- Blank Receiver `AQRX-<uid>` scan: PR #215, reversed by PR #227 (`AQRX-` = Receiver 1.2.0, refused as old firmware).
- Gateway retry keeps the first try's set time; store_failed + mismatch is sent again with it once: PR #227 (A-12).
- Config reply parser covers every reply code in 29-12 `aqua_config.c`.
- Transfer code-entry step: PR #208 (APP-11, live test open).

## Product decisions

- P3, START 600 s age rule: **accepted 30-12-2026.** START is blocked on a level older than 600 s (`LevelView._tooOldToStart` in `lib/data/level_rules.dart`). "No data" display still uses the server state (D4). Branch `fix/start-age-rule-30-12-2026`.
- P4, assign-by-serial without Bluetooth check: **rejected 30-12-2026.** Patch 2 is not applied. The Bluetooth confirmation before assignment stays.
- Source patch folder `APP_PATCH_30-12-2026/` is not on the Desktop any more (checked 30-12-2026). The P3 change was taken from the scratch worktree.

## Repo state

- Open PRs: none. Local and remote branches: `main` only (before this doc branch).
- Working tree: clean before this doc.

## Code check: production reset and response fields (30-12-2026)

Checked against app `main` `eaee201` and server `master` `0939c56`. Static reads only; no live run.

**Reset, `$2,not_configured#`**
- Check step: `$0,not_configured#` makes `clearIdentity` return without a clear (`lib/ble/config_link.dart`, `clearIdentity`, case `not_configured`). Blank unit: no error.
- Clear step: `$2,not_configured#` is treated as success (same function, clear switch, case `not_configured`). Meaning: the device was configured at the check, so an earlier clear went through and its `cleared` reply was lost.
- `_clear` in `lib/features/devices/device_service_screen.dart` reads back to confirm the unit is blank. Logic is right on paper.
- Not verified on hardware: needs APP-3 bench run.

**Production response fields (`apk/device-details/`)**
- Server response = `device_data` + `bt_address` + `_device_state` (`apps/apk/views/apk/production/device.py`, `device_details` view).
- Every key the app reads exists in the response: `assigned`, `tank_linked`, `can_reset`, `can_recreate`, `recreate_problem`, `can_release`, `cleared`, `unit_holds_number`, `can_replace`, `configurable`, `configure_message`, `bt_address`.
- Not configurable: server sets `secret_code`, `enc_uid` and `proof` to null. App builds `CreatedDevice` only when `configurable` is true. Match.
- Create reply: app `CreatedDevice.fromJson` reads `id`, `device_type`, `sl_no`, `uid`, `secret_code`, `bt_name`, `validity_from`, `validity_to`, `licence_check_enable`, `lic_start`, `lic_end`, `enc_uid`, `proof`. All are in the server `device_data`. App reads `replaces` from the create reply; server create does not send it; app treats missing as null.

**Gaps**
1. `replace_problem` not read. App gates replace on `can_replace` only and shows a fixed transmitter text (`device_service_screen.dart`, `_runReplace`). Server's only current reason is `transmitter_needs_new_number`, so the text is right today. A new server reason would show the wrong text. Fix: read `replace_problem` and map each code to text.
2. `recreate_problem`: server sends only `device_assigned` and `device_on_tank`. App has text for both (`device_activation.dart`, `recreateRefusal`). Any other value falls to a generic message.
3. `configure_problem` (`needs_reissue`) not read. App uses `configurable` and `configure_message`, which cover it.

## Production comm comparison, refresh (30-12-2026)

Checked: app `main` `87ba2c8`; server GitHub `master` `0939c56`; firmware `Firmware codes.zip` (18:03, 30-12-2026). Regex and diff checks; verify before acting.

**Firmware: identity write (Give Life, Replace, Reset)**
1. Factory-record bug (FIRMWARE-1, critical): 29-12 `aqua_config.c` check returns `$0,not_configured#` when not configured (line 310); set returns `$1,already_configured#` when configured or factory record present (348); clear returns `$2,not_configured#` (429). Not fixed. 30-12 source has no `aqua_config.c`.
2. Config service `843c5052` / write `843c3001` / reply `843c3002`: in 29-12 build. Not in 30-12 Receiver source (0 hits). App identity path depends on it.
3. Restart `0x30` (AQRC 48): not in 30-12 source (`AM_CMD_RESTART`: 0 hits). App sends it (`rx_profile.dart`). Server `ble-command` accepts 48.
4. Receiver build to ship: unresolved. 29-12: config service, `SILRX` name, restart. 30-12: `AQRX-` name, no config service, no restart. 30-12 source partial (78 vs 193 files).
5. Key: 30-12 header says "key ships inside the app" (contradicts the rule). App uses server `secret_code` only (`config_frames.dart`).
6. Key fingerprint match (SERVER-5, Q1/Q7): not confirmed. Critical.
7. `enc_uid` byte order server → firmware → app: not verified end to end.
8. `$0,mismatch#` devices (Q8): open.

**App: reply handling**
9. Config reply parser covers every reply code in 29-12 `aqua_config.c`.
10. Reset: `$2,not_configured#` treated as success (`config_link.dart`, clear switch). `$0,not_configured#` at check skips the clear. Read-back in `device_service_screen.dart`. Hardware not run.
11. `AQRX-<uid>` (Receiver 1.2.0) refused at set-up with "This Receiver has old firmware. Update it first." (PR #227, replaces PR #215). Hardware not run.

**Server vs app: production endpoints**
12. Routes exist for all production endpoints; app uses the same paths.
13. `device-details`: every key the app reads is in the server response. Not configurable: server nulls `secret_code`, `enc_uid`, `proof`; app builds only when `configurable`.
14. Create reply: app `CreatedDevice.fromJson` keys all in server `device_data`.
15. `replace_problem` not read by app (0 hits). Replace gate uses `can_replace` and a fixed transmitter text. Only reason today: `transmitter_needs_new_number`. Fragile.
16. `recreate_problem`: server sends only `device_assigned` and `device_on_tank`. App has text for both; others fall to generic.
17. `configure_problem` not read. `configurable` and `configure_message` cover it.
18. Local `scratchpad/backend2/Backend` differs from GitHub `master` in 40 files. Deployed version unknown.

**Server: security and repo**
19. `itsoftland/AquaCommunica` PUBLIC (`gh`). Server team said private (SERVER-16).
20. Desktop `Backend.zip` still has `.env` and 4 `.dump` files. Rebuild without them.
21. Legacy `apk/transfer-ownership/<pk>/` and `/verify/` still routed; they delete holder login. App does not use them. Disable.

**Decisions needed**
- Which Receiver firmware ships (items 2, 3, 4).
- Restart: firmware restores `0x30`, or app uses server cmd 48 only.
- Key fingerprint and factory-record fix: firmware and server owners.
