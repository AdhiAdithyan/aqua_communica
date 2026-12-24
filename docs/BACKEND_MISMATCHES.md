# Backend and app mismatches

Compares the Django web server source (`Backend.zip`, the version supplied on 2026-12-23) with this app on `main`. Scope: `apps/apk`, `apps/core`, `apps/data_api`. `apps/frontend` (the web dashboard) is not used by the app. `apps/mqtt` was not reviewed.

**Re-checked 2026-12-24** against `Backend.zip` (24-12-2026): the routes and the checked request and response keys match the app. The route `apk/create-child-user/` has been removed (M-07 closed). The table below is the 23-12 record.

Method: every app HTTP call (method and path) matched to the server URLconf and view class; request keys matched to the server serializers; response keys matched to the server builders.

Status of each item is as of this document. Fixed items keep their row so the history stays visible.

## 1. Summary

| Severity     | Count | Meaning                                                    |
| ------------ | ----- | ---------------------------------------------------------- |
| High         | 1     | A value the app accepts is refused by the server (fixed)   |
| Medium       | 0     | Behaviour or contract gap that changes what the user sees  |
| Low          | 0     | Dead code path or documentation drift                      |
| Info         | 1     | Design difference, no break today                          |
| Not verified | 4     | Checked by name only; payload or response not yet compared |

## 2. Mismatches

| ID   | Severity | Area                                                      | Mobile app                                                                               | Server                                                                                                                     | Effect                                                                           | Status / fix                                                          |
| ---- | -------- | --------------------------------------------------------- | ---------------------------------------------------------------------------------------- | -------------------------------------------------------------------------------------------------------------------------- | -------------------------------------------------------------------------------- | --------------------------------------------------------------------- |
| M-01 | High     | Site settings: pump run limit                             | `SiteSettings.validate()`: 5–60 min (was 5–120)                                          | `SettingsInput.pumpMaxRunMin`: 5–60                                                                                        | Values 61–120 got a 400 `Validation failed.`                                     | Fixed in PR #70                                                       |
| M-03 | Closed   | Tank form limits                                          | Height, width and capacity limits, sensor count, type, material and shape keys           | `TankInput`: `heightCm` 10–3000, `widthCm` 10–3000, `capacityL` 1–1000000, `sensorCount` 1–4                               | None: the app limits and enum keys are the same as the server's                  | Checked; no change needed                                             |
| M-04 | Closed   | Ownership transfer                                        | `POST customers/{id}/transfer-ownership`: one step, immediate, `Idempotency-Key`         | Data API: one step (`transfer_now`). apk `transfer-ownership/{pk}/` and `verify/`: two steps with OTP, not used by the app | None against the SRS: F-SITE-9 sets one step, no OTP, with a confirmation prompt | Checked against F-SITE-9; app already matches. No change needed       |
| M-05 | Closed   | Route `devices/{uid}/ble-profile` (run limit to Receiver) | Not called before; now called by the Receiver settings screen (`runRxProfile`)           | `BleProfileView` POST: signs the site's run limit into the Receiver profile (not unused)                                   | The saved run limit never reached the Receiver; now it does                      | Fixed in branch `feat/receiver-run-limit`: route kept, app side built |
| M-06 | Closed   | Docs drift: device routes                                 | `docs/API.md` marked reset, replace, recreate and device-registration-status as verified | Routes exist; app not verified against them (N-03)                                                                         | Docs overstated what the app is verified against                                 | Fixed: those routes now carry *not yet verified against the app*      |
| M-07 | Info     | Family member add                                         | `POST customers/{id}/users` (data API)                                                   | Data API `CustomerUsersView` and apk `create-child-user/` both create a child_user                                         | Two creation paths with different validation; both return child_user             | Open. Keep the data API path; retire or document the apk one          |

## 3. Not verified

| ID   | Item                                                                                                   | Why not verified                                     |
| ---- | ------------------------------------------------------------------------------------------------------ | ---------------------------------------------------- |
| N-01 | App tank numeric limits and enum keys (N-01 done with M-03)                                            | Checked against `TankInput` in this pass; they match |
| N-02 | App `cmd` values and `arg1`/`arg2` rules for `ble-command`                                             | Call site read; the caller that sets `cmd` not read  |
| N-03 | Production `reset-device`, `replace-device`, `device-registration-status` bodies                       | Built by a shared helper with a variable path        |
| N-04 | App level state mapping (`WAIT_FRESH`, `COMM_LOSS`, `SENSOR_FAULT`, `OK`); `lvl` null on pattern fault | Mapping code not read                                |
| N-05 | Alert severity values the server sends                                                                 | `alert_json` read; severity choices not              |

## 4. Matches

No mismatch found in these:

- Every app method and path pair exists on the server.
- The error envelope (`success`, `message`, `errors`, `code`) is read correctly by the app.
- Pump command names (`PUMP_START`, `PUMP_STOP`) and the Bluetooth `ble-command` body keys (`cmd`, `arg1`, `arg2`, `challenge`) match.
- Customer response keys (`id`, `name`, `email`, `phone`, `address`, `sites`, `users`) match.
- Token refresh path (`web/core/token/refresh/`) matches.

## 5. Related

- `docs/SRS.md` F-SITE-5 still says the pump run limit is 5–120 min. It is the spec, so it was not changed. Decide whether the spec or the server is right.
- `docs/MISMATCH_REPORT.md` is an earlier report on other items.
