# AQUA COMMUNICA: server and mobile mismatch report

**Date:** 2026-12-23 (update 3; basis checked 2026-12-24)
**Server code:** `Backend.zip` (file time 2026-12-23 11:01)
**Mobile app:** `aqua_communica`, branch `main` at `35a7eaf`
**Method:** Static comparison of server routes, views, serializers and models with the app's HTTP calls, JSON parsing, enums, role rules and UI. The live server was not called. Product specification v1.1 was not in the zip; spec-dependent items are marked.

---

## 1. Summary

| ID  | Title                                                             | Owner   | Severity | Status                            |
| --- | ----------------------------------------------------------------- | ------- | -------- | --------------------------------- |
| S-1 | Offline-alert delay now drives COMM_LOSS                          | Server  | High     | Resolved (verify, see S-1)        |
| S-2 | Pump run limit stored but not enforced                            | Server  | High     | Server done, waiting for firmware |
| S-3 | Receiver always reports offline                                   | Server  | Medium   | Server done, waiting for firmware |
| S-4 | Pump phase and time left never reported                           | Server  | Medium   | Server done, waiting for firmware |
| S-5 | Pump controller device type                                       | Product | Medium   | Decided: not a product (confirm)  |
| S-6 | Repeater FR#1/FR#2 names rejected outside assign and replace      | Server  | Low      | Resolved                          |
| S-7 | Unused server routes                                              | Server  | Low      | Partly resolved                   |
| M-1 | Offline-delay help text says "not yet used"                       | Mobile  | Low      | Resolved, PR #50                  |
| M-2 | Repeater FR#1/FR#2 labels in mobile device type map               | Mobile  | Low      | Resolved, PR #50                  |
| M-3 | Receiver shown as "Offline" instead of "not reported"             | Mobile  | Medium   | Resolved, PR #50                  |
| R-1 | Repeater FR#1/FR#2 sent as `repeater` by app                      | Mobile  | -        | Resolved, PR #45                  |
| R-2 | `pump_controller` removed from app                                | Mobile  | -        | Resolved, PR #45, #46             |
| R-3 | Add-site omitted tank (server requires it)                        | Mobile  | -        | Resolved, PR #45                  |
| R-4 | `DEVICE_OFFLINE` and `LOW_BATTERY` labels removed from app        | Mobile  | -        | Resolved, PR #46                  |
| R-5 | Docs described pump controller and removed alert types            | Docs    | -        | Resolved, PR #47                  |
| R-6 | Offline-delay help text said the server did not use it            | Mobile  | -        | Resolved, PR #50                  |
| R-7 | Repeater FR#1/FR#2 labels presented as server types               | Mobile  | -        | Resolved, PR #50                  |
| R-8 | Receiver shown as "Offline" although server does not get its data | Mobile  | -        | Resolved, PR #50                  |

---

## 2. Server issues

### S-1: Offline-alert delay drives COMM_LOSS (resolved; verify)

- **Server change:** `apps/data_api/alerts.py` raises COMM_LOSS only when the newest reading is older than `max(offlineAlertMin, STALE_AFTER_S)`. The `offlineAlertMin` value is now used.
- **Remaining design point:** The level is shown as "No data" after 10 minutes (spec 15). Between 10 minutes and the configured delay, the app shows "No data" with no alert. Confirm this matches spec 15.
- **Verify:** Run the server test that changes `offlineAlertMin` and checks alert timing (`apps/data_api/test_alerts_commands.py`).

### S-2: Pump run limit stored but not enforced (server done, waiting for firmware, high)

- **Where:** `apps/core/models/tank.py` (`pump_max_run_min`, help text now says "Stored only: NOT enforced yet"). Migration `0052_pump_limit_help_text.py` is help text only. `apps/data_api/views.py` pump command takes no arguments.
- **Status:** Server done, waiting for firmware. The server signs the site's run limit into the Receiver profile (`devices/{uid}/ble-profile`, `restartRequired: true`). The app writes it over Bluetooth and asks for a restart (PRs #74, #76). The Receiver applies it after a restart, which needs the Receiver connected and the firmware to act on the profile.
- **Expected fix:** None on the server or app side. Verify on hardware: the limit is active after a restart.

### S-3: Receiver always reports offline (server done, waiting for firmware, medium)

- **Server change:** `device_json` now returns `reporting` (false for Receiver, true for others). Repeaters are seen when a `GatewayRecord` names them as `source_uid`, so they now get `lastSeen` and `online`.
- **Status:** Server done, waiting for firmware. Receivers send nothing the server stores until the Receiver connects to the server, so `online` stays `false` and `lastSeen` stays `null` until then. The app reads `reporting` (`DeviceInfo.reporting`) and shows "Not reported" for a Receiver, not "Offline".

### S-4: Pump phase and time left never reported (server done, waiting for firmware, medium)

- **Where:** `apps/data_api/services.py` `level_json` returns `pump = {"phase": "UNKNOWN", "leftS": 0}`.
- **Status:** Server done, waiting for firmware. The pump phase comes from the Receiver's uplink once the Receiver connects. Until then the server reports `UNKNOWN`, and the app shows "—" for it (`tank_detail_screen.dart:405,473`).
- **Expected fix:** None on the server or app side. Confirm the phase on hardware.

### S-5: Pump controller device type (decided, confirm with product, medium)

- **Server doc:** `APK_API_REFERENCE.md` says "Pump controller: not a product: there is no such device type."
- **App:** No pump controller (PR #45, #46). Docs updated (PR #47).
- **Confirm:** Product owner to confirm the spec v1.1 wording matches this decision. Remove the server comment at `customer_views.py` if the decision stands.

### S-6: Repeater FR#1/FR#2 names (resolved)

- **Server change:** `apps/core/models/device.py` defines `DEVICE_TYPE_ALIASES`. `production/device.py` `CreateDeviceSerializer`, `RecreateDeviceSerializer` and `DeviceRegistrationSerializer` now accept them and map them to `repeater`.

### S-7: Unused server routes (partly resolved, low)

- **Resolved:** `AQUACOMMUNICA/license-server/` and `AQUACOMMUNICA/mqtt/` include and their URL modules were removed (`backend/urls.py`, `middleware.py`, `apps/core/license_urls.py`, `apps/mqtt/urls.py`).
- **Still open:** `apps/apk/urls.py` still has `dashboard/`, `create-child-user/`, `create-tank/`, `tank/<pk>/gateway-command/`, `tank-device-config/*`, `transfer-ownership/<pk>/` (OTP), `device-config-details/`, `map-device/`, `tank-free-receivers/<pk>/`, `device-delete/`. The app does not call them. Confirm whether the web portal or other clients need them.

---

## 3. Mobile app issues

### M-1: Offline-delay help text is stale (low, resolved PR #50)

- **Where:** `lib/data/customers.dart` line 27 says "Saved on the server; not yet used there (the server uses a fixed 10 min)."
- **Mismatch:** The server now uses `offlineAlertMin` for the COMM_LOSS alert (S-1).
- **Expected fix:** Replace the comment with "Delay before the no-data alert, 10–120 min." Pump run limit text (line 21) is unchanged: S-2 is server done.

### M-2: Repeater FR#1/FR#2 labels (low, resolved PR #50)

- **Where:** `lib/data/auth_repository.dart` lines 151–158 (`deviceTypes`).
- **Mismatch:** The server never returns these names. They are display labels only; the app sends `repeater` (R-1).
- **Expected fix:** Keep labels and add a comment that the server type is `repeater`, or remove them if no screen needs them.

### M-3: Receiver shown as "Offline" (medium, resolved PR #50)

- **Where:** `lib/features/tank/tank_detail_screen.dart` lines 335–339 show "Online" or "Offline" from `d.online`. `lib/data/models.dart` `DeviceInfo.fromJson` does not read `reporting`.
- **Mismatch:** For a Receiver the server now sends `reporting: false`. The app still shows "Offline" as if the device had failed.
- **Expected fix:** Parse `reporting` in `DeviceInfo`. When `reporting` is `false`, show "Not reported" with no offline icon, not "Offline".

---

## 4. Resolved (for the record)

| ID  | Issue                                                                       | Fix                                                         |
| --- | --------------------------------------------------------------------------- | ----------------------------------------------------------- |
| R-1 | App sent `repeater_l1`/`repeater_l2` to create, recreate and registration   | App sends `repeater` (PR #45); server accepts aliases (S-6) |
| R-2 | App listed `pump_controller`, which the server does not have                | Removed from app (PR #45, #46)                              |
| R-3 | App omitted `tank` on add-site; server requires it                          | App always sends `tank` (PR #45)                            |
| R-4 | App showed `DEVICE_OFFLINE` and `LOW_BATTERY` labels the server never sends | Removed (PR #46)                                            |
| R-5 | Docs described pump controller and removed alert types                      | Updated (PR #47)                                            |
| R-6 | Offline-delay help text said the server did not use it                      | Resolved in app (PR #50)                                    |
| R-7 | Repeater FR#1/FR#2 labels presented as server types                         | Labelled as display names (PR #50)                          |
| R-8 | Receiver shown as "Offline" although server does not get its data           | Shows "Not reported" when `reporting` is false (PR #50)     |

---

## 5. Checked and consistent

- Response envelopes (`success`, `message`, `data`, `errors`, `code`) and error parsing.
- Roles and which roles the customer and staff apps accept.
- Writer roles (`WRITER_ROLES`) against app edit rights; family management; transfer ownership (parent_user only).
- Child user may start and stop the pump and acknowledge alerts, on both sides.
- Login, OTP verify, logout, refresh body and refresh-token rotation, `force` and `session_active`.
- Create, recreate, details, replace, reset and registration request bodies and `CreatedDevice` keys.
- `check-device-serial` roles (parent_user, dealer, executive, dealer_executive).
- Customers, sites, devices, settings, family and transfer-ownership request bodies, paths and `Idempotency-Key` use.
- Level, level history, alert, command and BLE command response shapes and enums.
- Tank type, material and shape values; height, width, capacity and sensor count ranges.
- BLE CONFIG mode (0 to 3) and pulse (1 to 10 s) ranges.
- History buckets `5m` and `1h`. The app splits 30-day history into 7-day requests, under the server's 8-day `MAX_RANGE`.

---

## 6. Limits of this review

- Static review only. No requests were sent to a live server. Run `test/live_server_test.dart` against the server to confirm read paths.
- Product specification v1.1 was not available. S-1 (alert timing), S-2, S-4, S-5 depend on it.
- The Flutter suite passes on `main`, but it uses the fake API and does not test the server.
- Server code is taken from the zip at 11:01. Server tests were not run.
