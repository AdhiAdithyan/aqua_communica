# AQUA COMMUNICA: server and mobile app mismatch report

**Date:** 2026-12-23
**Server code:** `Backend.zip` (as received, unchanged since first review)
**Mobile app:** `aqua_communica`, branch `main` at `33796ea`
**Method:** Static comparison of the server's URL routes, views, serializers and models against the app's HTTP calls, JSON parsing, enums, role rules and UI. The live server was not called. The product specification (v1.1) was not in the zip, so spec-based items are marked as such.

---

## 1. Summary

| ID  | Title                                                                      | Owner            | Severity | Status                       |
| --- | -------------------------------------------------------------------------- | ---------------- | -------- | ---------------------------- |
| S-1 | Offline-alert delay is stored but never used                               | Server           | High     | Open                         |
| S-2 | Pump run limit is stored but never enforced                                | Server           | High     | Open                         |
| S-3 | Receiver, repeater and pump controller always show offline                 | Server           | Medium   | Open                         |
| S-4 | Pump phase and time left are never reported                                | Server           | Medium   | Open                         |
| S-5 | Pump controller device type is missing on the server                       | Server + product | Medium   | Decision needed              |
| S-6 | Repeater FR#1/FR#2 types are rejected outside assign and replace           | Server           | Low      | Open                         |
| S-7 | Some server routes are not used by the app                                 | Server           | Low      | Cleanup                      |
| M-1 | Settings screen shows offline delay and pump limit as live settings        | Mobile           | Medium   | Open, depends on S-1 and S-2 |
| M-2 | Repeater FR#1/FR#2 labels still listed in the mobile device type map       | Mobile           | Low      | Open, display only           |
| R-1 | Repeater FR#1/FR#2 sent as `repeater` to create, recreate and registration | Mobile           | -        | Resolved, PR #45             |
| R-2 | `pump_controller` removed from mobile device types                         | Mobile           | -        | Resolved, PR #45 and #46     |
| R-3 | Add-site omitted the tank (server requires it)                             | Mobile           | -        | Resolved, PR #45             |
| R-4 | Dead alert labels `DEVICE_OFFLINE` and `LOW_BATTERY` removed from the app  | Mobile           | -        | Resolved, PR #46             |
| R-5 | Docs still described pump controller and removed alert types               | Docs             | -        | Resolved, PR #47             |

---

## 2. Server issues

### S-1: Offline-alert delay is stored but never used (High)

- **Where:** `apps/data_api/customers.py:159` saves `offline_alert_min`. Nothing else reads it. `apps/data_api/services.py:11` and `:115` use the fixed `STALE_AFTER_S = 600`. The `COMM_LOSS` alert in `apps/data_api/alerts.py` uses the same fixed value.
- **Mismatch:** The app and `docs/STAFF_CUSTOMERS_API.md` say the server raises the device-offline alert after `offlineAlertMin` (10 to 120 minutes). The server always uses 10 minutes.
- **Expected fix:** Read the site's `offline_alert_min` in the alert evaluation (`alerts.py`) and in `device_json` / `level_json` where the stale check is made. Use `STALE_AFTER_S` only as the default. Add a test that changes the setting and checks the alert timing.

### S-2: Pump run limit is stored but never enforced (High)

- **Where:** `apps/data_api/customers.py:157` saves `pump_max_run_min`. Nothing reads it. The pump command takes no arguments (`apps/data_api/views.py:141-145`, `commands.py` `COMMANDS = ("PUMP_START", "PUMP_STOP")`).
- **Mismatch:** The app says "Longest pump run the server allows per start, 5–120 min" and the staff API says "the server stops the pump after this many minutes". The server does neither.
- **Expected fix:** Decide where the limit is enforced. Either the server sends it to the Receiver (BLE `CONFIG` or a pump command argument) or the server stops the pump from its own data. Then implement it and document it. If the Receiver enforces it, the setting must reach the device.

### S-3: Receiver, repeater and pump controller always show offline (Medium)

- **Where:** `apps/data_api/services.py` `device_json` (line 136 onward). Only gateways (`GatewayConnection`) and transmitters (`latest_record`) get `online` and `lastSeen`. All other classes return `online: false`, `lastSeen: null`.
- **Mismatch:** The app shows these devices as offline with no last-seen time, even when they are working.
- **Expected fix:** Store and report the last contact of Receivers and repeaters (the telemetry path must write it), or document clearly that the server cannot know. The app then shows "unknown", not "offline".

### S-4: Pump phase and time left are never reported (Medium)

- **Where:** `apps/data_api/services.py:110` returns `pump = {"phase": "UNKNOWN", "leftS": 0}` with the comment "no pump or Receiver data reaches the server yet".
- **Mismatch:** The app's pump card (tank detail, Receiver control) shows the phase and time left. Those values are never real on the internet path.
- **Expected fix:** Report pump state from the Receiver's uplink or from command results (`CommandView` already reports `DONE` with `leftS`). Until then, the app should show "unknown" when the phase is `UNKNOWN`.

### S-5: Pump controller device type is missing on the server (Medium, decision needed)

- **Where:** `apps/core/models/device.py` `DeviceType` has `repeater`, `transmitter`, `receiver`, `gateway`. `apps/apk/services/device_provisioning.py` `SPECS` has the same four. `apps/data_api/customer_views.py:63` says "the docs name ... the pump controller separately".
- **Mismatch:** The product spec names a pump controller. The server has no such type. The app now has none either (PR #45, #46), and the docs were updated (PR #47).
- **Decision needed:** Is the pump controller a real product? If yes, the server needs a `DeviceType`, provisioning spec, Bluetooth name and `cls` (`PC`), and the app must be restored (see git history before `d6b241e`). If no, the server comment at `customer_views.py:63` should be removed.

### S-6: Repeater FR#1/FR#2 types rejected outside assign and replace (Low)

- **Where:** `customer_views.py:64` `DEVICE_TYPE_ALIASES` maps `repeater_l1` and `repeater_l2` to `repeater`, but only `DeviceInput` (assign and replace) uses it. `production/device.py:56` and `:414` (`CreateDeviceSerializer`, `RecreateDeviceSerializer`) and `:171` (`DeviceRegistrationSerializer`) accept only `DeviceType.values` or `SPECS`.
- **Mismatch:** The product docs say the repeater has two levels. The server accepts them only in some endpoints. The app now sends `repeater` everywhere (R-1), so this is latent.
- **Expected fix:** Either accept the aliases in the production endpoints too, or confirm the server will only ever see `repeater`, and say so in the API docs.

### S-7: Server routes not used by the app (Low, cleanup)

- **Where:** `apps/apk/urls.py`: `dashboard/`, `create-child-user/`, `create-tank/`, `tank/<pk>/gateway-command/`, `tank-device-config/<pk>/`, `tank-device-config/<pk>/update/`, `transfer-ownership/<pk>/`, `transfer-ownership/<pk>/verify/`, `device-config-details/`, `map-device/`, `tank-free-receivers/<pk>/`, `device-delete/`.
- **Also:** `backend/urls.py` mounts `AQUACOMMUNICA/license-server/` and `AQUACOMMUNICA/mqtt/`, but both URL modules (`apps/core/license_urls.py`, `apps/mqtt/urls.py`) have empty `urlpatterns`.
- **Expected fix:** Confirm which routes are still needed by the web portal or other clients. Remove the rest, or document them. Remove the empty includes or add their routes.

---

## 3. Mobile app issues

### M-1: Settings screen presents server-unenforced settings as live (Medium)

- **Where:** `lib/features/customers/site_config_screen.dart` around line 915 (pump run limit) and 955 to 967 (offline delay slider). Help text in `lib/data/customers.dart` lines 21 and 27.
- **Mismatch:** The screen lets staff and customers change both values. The server stores them and nothing uses them (S-1, S-2).
- **Expected fix:** Once S-1 and S-2 are done, remove the "not yet enforced" wording from the help text. Until then, either hide the two controls for production use or keep the current wording. Product must decide.

### M-2: Repeater FR#1/FR#2 labels in the device type map (Low)

- **Where:** `lib/data/auth_repository.dart` lines 151 to 158 (`deviceTypes` includes `repeater_l1` and `repeater_l2`).
- **Mismatch:** The server never returns these types. They are only used for display labels, and the app now sends `repeater` (R-1). The labels are still correct for the UI, but the map is not a server type list.
- **Expected fix:** Keep the labels if the UI shows them, and add a comment that the server type is `repeater`. Or remove the entries if no screen needs them.

---

## 4. Resolved (for the record)

| ID  | Issue                                                                                                                      | Fix                                                                          |
| --- | -------------------------------------------------------------------------------------------------------------------------- | ---------------------------------------------------------------------------- |
| R-1 | App sent `repeater_l1`/`repeater_l2` to `create-device`, `recreate-device`, `device-registration-status`, which return 400 | `serverDeviceType()` maps them to `repeater` (PR #45)                        |
| R-2 | App listed `pump_controller`, which the server does not have                                                               | Removed from `deviceTypes`, cls mapping and fake data (PR #45, #46)          |
| R-3 | App omitted `tank` on add-site; server requires it (`customer_views.py:27-30`)                                             | Always sends `tank` (PR #45)                                                 |
| R-4 | App showed `DEVICE_OFFLINE` and `LOW_BATTERY` labels that the server never sends                                           | Removed (PR #46); fake and test data use `COMM_LOSS` and `BATTERY_LOW`       |
| R-5 | Docs described pump controller and removed alert types                                                                     | Updated in API, SRS, staff API, testing, user guides and wireframes (PR #47) |

---

## 5. Checked and consistent

These areas match between the server and the app. Re-check them if either side changes.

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
- History buckets `5m` and `1h`. The app splits a 30-day history into 7-day requests, under the server's 8-day `MAX_RANGE`.

---

## 6. Limits of this review

- Static review only. No requests were sent to a live server. The app's `test/live_server_test.dart` should be run against the server to confirm the read paths.
- The product specification v1.1 was not available. Items that depend on it (S-5, and the intended behaviour behind S-1 to S-4) need checking against it.
- The Flutter test suite passes on `main` (272 tests). It uses the fake API, so it does not test the server.
