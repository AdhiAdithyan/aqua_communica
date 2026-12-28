# Backend zip vs mobile app vs firmware: findings (28-12-2026)

Compared: `Backend.zip` (server, 24-12-2026, truncated: no end-of-central-directory record; 436 non-venv files recovered), the app in this repo (`main` at 886429c), and the firmware request document `FIRMWARE_REQUEST_PUMP_LIMIT_AND_STATE.md` (23-12-2026, with 24-12 corrections). No firmware C source is in the zip or the repo, so firmware findings come from that document only.

Status key: **Open**, **Fixed** (merged to `main`), **Doc** (documentation only).

## High

| ID  | Side                   | Finding                                                                                                          | Evidence (A)                                                           | Evidence (B)                                                                                                | Status                     |
| --- | ---------------------- | ---------------------------------------------------------------------------------------------------------------- | ---------------------------------------------------------------------- | ----------------------------------------------------------------------------------------------------------- | -------------------------- |
| H-1 | App vs server          | Reset-device body had no `device.sl_no`; server returns 400                                                      | App: `lib/data/auth_repository.dart` `resetDevice`                     | Server: `apps/apk/views/apk/production/device.py:544-564`                                                   | Fixed, PR #121             |
| H-2 | App vs server          | Replace-device body had no `device.sl_no`; server returns 400                                                    | App: `lib/data/auth_repository.dart` `deviceReplaced`                  | Server: `device.py:594-616`                                                                                 | Fixed, PR #121             |
| H-3 | Server config vs app   | Internet pump start/stop returns 503 `pump_control_disabled` while the flag is off                               | App: `lib/data/aqua_api.dart:148-165`                                  | Server: `backend/settings.py:109` (`PUMP_COMMANDS_ENABLED` default False), `apps/data_api/views.py:155-157` | Open: check production env |
| H-4 | Firmware doc vs server | Receiver must refuse commands with no `exp`, no clock, or `exp` > 60 s after `t` before internet pump is enabled | Doc: `FIRMWARE_REQUEST_PUMP_LIMIT_AND_STATE.md` §4.1 item 2, §8 item 2 | Server: `apps/data_api/commands.py:86-92` (exp = created_at + 60 s), gate at `commands.py:155`              | Open: Receiver team        |
| H-5 | Firmware doc vs server | Receiver server connection blocked: no `srv_ca.h`, password loading undecided                                    | Doc: §4.1 item 1, §9 M5                                                | Server: nothing more needed (doc says so)                                                                   | Open: Receiver team and IT |

## Medium

| ID  | Side                   | Finding                                                                                                                                                                                                 | Evidence (A)                                                                                                | Evidence (B)            | Status                                               |
| --- | ---------------------- | ------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- | ----------------------------------------------------------------------------------------------------------- | ----------------------- | ---------------------------------------------------- |
| M-1 | Server vs firmware doc | Gateway commands ADD_SOURCE, REMOVE_SOURCE, FW_UPDATE, RESEND, REBOOT, STATUS_NOW are built and published; doc says ADD/REMOVE/FW_UPDATE are not built. Gateway answers `12 UNKNOWN_CMD` for ADD/REMOVE | Server: `apps/mqtt/services/commands.py:23-33, 73-94`; `apps/apk/views/apk/customer/gateway_command.py:117` | Doc: §4.3 O-4, §10 G2-5 | Open. Role gate on `gateway_command.py` not verified |
| M-2 | Firmware doc vs server | Levels sent to every Receiver of a tank with no path check                                                                                                                                              | Server: `apps/mqtt/services/ingest.py:437-446`; flag `settings.py:113` off                                  | Doc: §9 M7              | Open: Receiver team decides                          |

## Low

| ID  | Side                   | Finding                                                                                                        | Evidence (A)                                                               | Evidence (B)                                                      | Status                         |
| --- | ---------------------- | -------------------------------------------------------------------------------------------------------------- | -------------------------------------------------------------------------- | ----------------------------------------------------------------- | ------------------------------ |
| L-1 | Server vs app          | Battery low alert off by one: server raises at `batt <= 20`, app warns at `< 20` and only from mV when present | Server: `apps/data_api/alerts.py:48`                                       | App: `lib/data/level_rules.dart:47-53`                            | Open                           |
| L-2 | App vs server          | Retry after 503 reuses Idempotency-Key; user sees "expired" instead of "could not be sent"                     | App: `lib/data/pump_controller.dart:66`                                    | Server: `apps/data_api/views.py:166-172`, `commands.py:54-69`     | Open                           |
| L-3 | Server vs app          | Server does not repair the profile CRC; "set by the app" audit entry is never written                          | Server: `apps/data_api/ble.py:109-110`, `views.py:270, 299-305`            | App: `lib/ble/rx_profile.dart:43-53` recomputes CRC               | Open: audit gap                |
| L-4 | App comment vs server  | Comment says dealerExecutive is view-only; server allows writes                                                | App: `lib/data/models.dart` ~24-25                                         | Server: `apps/data_api/access.py:76`                              | Open: comment only             |
| L-5 | App vs firmware doc    | Restart is a manual tap, not automatic                                                                         | App: `lib/features/customers/receiver_config_screen.dart:226-245, 257-300` | Doc: §8 item 9                                                    | Open: design decision          |
| L-6 | Firmware doc vs server | Doc omits the <5 site refusal (409 `pump_limit_out_of_range`)                                                  | Doc: §2                                                                    | Server: `apps/data_api/views.py:287-291`                          | Doc: open (doc in backend zip) |
| L-7 | Firmware doc vs app    | Doc says app has no restart step and compares read-back; neither is true now                                   | Doc: §9 M1, M9                                                             | App: `receiver_config_screen.dart:257`, `lib/ble/rx_profile.dart` | Doc: open (doc in backend zip) |
| L-8 | Firmware doc           | Cites missing file `APP DEVELOPER TASKS 23-12-2026.md`                                                         | Doc: §8 item 9                                                             | Not in app `docs/` or `docs/audits/`                              | Doc: open                      |
| L-9 | Firmware doc           | Header dated 23-12; corrections dated 24-12                                                                    | Doc: §4.1 item 5, §4.3 O-4, §8 item 8                                      | n/a                                                               | Doc: open                      |

## Fixed and merged (for the record)

| ID  | Finding                                                                            | PR   |
| --- | ---------------------------------------------------------------------------------- | ---- |
| F-1 | Reset/replace `device.sl_no` (H-1, H-2)                                            | #121 |
| F-2 | Run-limit range in mismatch report (site 5–60; 1–60 is the Receiver profile check) | #122 |
| F-3 | Reset/replace docs (A-3) and `offlineAlertMin` text in `STAFF_CUSTOMERS_API.md`    | #123 |

## Not reproduced

- `STAFF_CUSTOMERS_API.md` says customer endpoints do not exist. Not in the current file; server implements them (`apps/data_api/urls.py:21-35`).

## Caveats

- The auth comparison agent said `apps/data_api` and `apps/frontend` were missing from the zip. They are present; that finding was wrong.
- Firmware findings come from the 23-12 document only.
- The zip is truncated. Items marked "not verified" may change once the full archive is available.
