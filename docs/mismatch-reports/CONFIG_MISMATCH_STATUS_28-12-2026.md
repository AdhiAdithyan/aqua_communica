# Configuration mismatches: app status against source, 28-12-2026

Compared: `APP MISMATCHES - CONFIGURATION - COMPLETE 28-12-2026.md` (Desktop) with the app at `main` (886429c, clean tree) and `Backend.zip` (truncated; 455 files recovered, backend paths below are relative to `apps/apk/views/apk/production/device.py`). Read-only review, plus the A-16 fix below. Line refs are current and differ from the source document.

## Done in this pass

- **A-16 (MUST, security): fixed.** `lib/data/auth_repository.dart` `createDevice` now sends `previous` as `{'sl_no': ...}` only. `test/http_contract_test.dart` asserts that exact body. Related tests pass: `http_contract_test`, `give_life_test`, `ble_config_test`.

## Status

| ID | Pri | Status | App evidence | Backend |
|---|---|---|---|---|
| A-1 Next device resends old serial | MUST | OPEN | `give_life_screen.dart:218-220` falls back to `widget.previousSerial`; "Next device" (`:699`) clears only `_previous` | 482-488 returns the same new device for an already re-issued old serial |
| A-2 Reset cannot find blank unit | MUST | OPEN | Blank names listed (`device_service_screen.dart:209-211`); refused at `:323-328` | n/a |
| A-3 Restart wait after save/clear | MUST, board | OPEN | `config_link.dart:50` settle 2 s, not measured | n/a |
| A-4 Half-finished set wording | MUST | MOSTLY DONE | Resent identical set counts as saved (`config_link.dart:151`, `:160-161`); mismatch text `:171-173` differs from the fix wording | n/a |
| A-5 Replace checks wrong unit | MUST | OPEN | `device_activation.dart:290-299` takes first exact name, ignores address | n/a |
| A-6 Second reset, same Gateway | MUST | OPEN | `device_service_screen.dart:342,356`: no re-read after reset | n/a |
| A-7 Two numbers text | MUST | OPEN | `device_mapping.dart:52-53` still "Tell the support team" only | n/a |
| A-8 Factory block burns number | MUST, blocked F-1 | OPEN | Number made before set (`give_life_screen.dart:169-199`); `config_link.dart:164-169` fails after | 296-299 fail deletes number |
| A-9 Change details on factory block | MUST | OPEN | Clears with no warning (`give_life_screen.dart:203-207`) | n/a |
| A-16 Send only serial as previous | MUST, security | **DONE** | `auth_repository.dart` (createDevice) sends `{'sl_no': ...}` | 440-442 reads only `sl_no` |
| A-26 Old 11-field sets | MUST | OPEN | `test/ble_config_test.dart:174-177` asserts 11-field frame; `docs/API.md` has no proof text | n/a |
| A-30 Restart timing check | MUST | Follows A-3 | | |
| A-31 Second Reset path | MUST | Follows A-6 | | |
| A-10 404 report kept forever | SHOULD | OPEN | `give_life_screen.dart:337-349` resends and keeps on any error | 218-224 returns 404 `device_reset` |
| A-11 Interrupted reset | SHOULD | OPEN | `device_service_screen.dart:309-357`: state only | n/a |
| A-12 Report saved only after send | SHOULD | OPEN | Pending report saved only on failure (`give_life_screen.dart:362`, `:397`) | 229-268 registers only on report |
| A-13 Number stranded | SHOULD | OPEN | Held in state only (`give_life_screen.dart:208-238`) | 296-299: stays STOCK until fail |
| A-14 Reset number stuck | SHOULD | PARTLY | Message differs (`auth_repository.dart` deviceDetails); flow still stops (`give_life_screen.dart:437-455`) | 162-164: 404 `device_reset` |
| A-15 Reset on site or dealer | SHOULD | OPEN | No next step (`device_service_screen.dart:159-164`) | tank: 574-578 "Remove it from the tank first"; user/dealer: 569-573, no step |
| A-17 Serial format check | SHOULD | OPEN | No check before lookup (`device_service_screen.dart:140-149`) | n/a |
| A-19 Licence fields fall back | SHOULD | OPEN | `config_link.dart:454-455, 484-497` fall back to dates; `device_activation.dart:110` flag `?? 0` | always sends seconds and flag (47-51) |
| A-20 Date compare, not seconds | SHOULD | OPEN | `device_activation.dart:122-129` compares date strings | n/a |
| A-21 Flag as JSON boolean | SHOULD | OPEN | `device_activation.dart:110` `as num?` throws on bool | sends int: latent |
| A-18 Read-back loses UUID | LATER | OPEN | `config_link.dart:548-558` drops `id`, `uuid`, `enc_uid` | `device_data` has no `uuid` key (31-52) |
| A-22 Wait after not configured | LATER | APPEARS DONE | `config_link.dart:209-210` no wait; verify on board | n/a |
| A-23 Lost saved reply, retry | LATER | PARTLY | Reads first (`give_life_screen.dart:170`); restart race unhandled | n/a |
| A-24 Vague messages | LATER | OPEN | `config_link.dart:132-134, 179-183` | n/a |
| A-25 iOS address per phone | LATER, iOS | OPEN | `device_activation.dart:203-205` compares addresses | n/a |
| A-27 Demo formats | LATER | OPEN | `auth_repository.dart` demo: serial `$code+date+n`, uid `'1000$n'` | n/a |
| A-28 Demo refusals | LATER | OPEN | demo `resetDevice` frees number; no 404/409 | n/a |
| A-29 Factory wording | LATER, after board | Pending | | |

## Notes

- Source doc cites "server item S-2" (A-31); it is not in that document.
- Backend `recreate` (482-488) lets a repeated old serial from a different unit return the same new device, which is how A-1 duplicates a UID. The app fix is the main one; the server could also refuse it.
