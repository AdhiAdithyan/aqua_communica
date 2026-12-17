# Server API used by the app

Every server call the app makes, with request and response shapes as the app reads them. The code is in `lib/data/auth_repository.dart`, `lib/data/aqua_api.dart` and `lib/data/customers.dart`.

| Group | Base path | Status |
|---|---|---|
| Sign-in and devices | `/AQUACOMMUNICA/apk` | Live on the server |
| Token refresh | `/AQUACOMMUNICA/web/core/token/refresh/` | Live |
| Tanks, alerts, pump commands | `DATA_API_PATH` (default `/api/v1`) | Spec v1.1 section 12. Pending on the server; `FakeAquaApi` serves the same shapes, except `ble-command`, which it refuses (501): Bluetooth control needs the real server |
| Customers, sites, family | `DATA_API_PATH` | Pending; full contract in [STAFF_CUSTOMERS_API.md](STAFF_CUSTOMERS_API.md); `FakeStaffApi` serves it |

The server origin is `API_ORIGIN` (`--dart-define=API_ORIGIN=https://<server>`).

## Common rules

### Authentication
- After sign-in every request sends `Authorization: Bearer <access>`.
- On `401` the app refreshes the token once (one refresh at a time for all parallel requests) and repeats the request.
- Refresh: `POST /AQUACOMMUNICA/web/core/token/refresh/` with `{"refresh": "<token>"}` → `{"access": "...", "refresh": "..."}`. The server rotates refresh tokens, so the app always stores the new one.
- The refresh answer is handled by one rule:
  - **A token:** saved; the session goes on.
  - **The server refusing the token:** signed out at once and the tokens cleared. That is a `401` with a JSON body, or a `400` or `403` whose JSON names `token_not_valid` or the `refresh` field anywhere (SimpleJWT, or inside the server's `{success, message, …}` envelope).
  - **The refresh token's own expiry (`exp`) has passed:** signed out without asking the server, which would refuse it.
  - **Anything else:** the session is kept and the next request tries again. That covers no answer, a timeout, a bad certificate, an HTML page or redirect (a captive portal on hotel Wi-Fi), `404`, `407`, `408`, `429`, 5xx, a gateway's JSON block page, and JSON without a token. The refresh token's expiry bounds how long the app can stay on "No connection".

### Retries on a weak connection
- `GET` and `HEAD` requests, and any request with an `Idempotency-Key` header, are sent again after 1 s and then 3 s when there is no answer, a timeout, or `502`/`503`/`504`.
- Other `POST`, `PUT`, `PATCH` and `DELETE` requests are not repeated, because the server might have done them already.
- A cancelled request or a bad TLS certificate is not retried.
- A request whose token refresh got no answer is not resent: the refresh may have reached the server and rotated the token, so the next user action refreshes once more instead.

### Idempotency
- `POST /devices/{rx}/commands` and `POST /devices/{rx}/ble-command` carry `Idempotency-Key: <uuid>`. One key per button press; an HTTP retry reuses it, so the server runs the command once. For `ble-command`, the single re-sign after a moved challenge (result 4 or 5) is a new request with a new key.

### Errors
The app reads these error bodies and shows the message as it is:

```jsonc
{"success": false, "message": "…", "errors": {"field": ["…"]}, "code": "…"}   // APK API
{"error": {"code": "…", "message": "…"}}                                       // spec v1.1
{"detail": "…"}                                                                 // DRF
{"email": ["A user with this email already exists."]}                          // DRF field errors
```

### Lists
List endpoints may return a bare array or `{"items": [...]}`.

## Sign-in and devices (APK API)

### `POST /AQUACOMMUNICA/apk/create-parent-user/`
A new customer creates their own account. No token. Customer app only.

- **Body:** `first_name`, `last_name`, `email`, `state`, `district`, `phone_number`, `address`, `pincode`, `password` (min 6), `confirm_password`: all required. `gst_number` is optional in the app and left out when the customer has none. **Pending on the server:** it still requires `gst_number`, so until it makes the field optional, a registration without one is refused. `client_type` is `dealer` or `direct`; the app always sends `direct`.
- **201:** `{success, message, data: {user, profile}}`, without tokens. The app returns to sign-in with the email filled in; the customer signs in with the same password, then the OTP.
- **Errors:** field messages in `errors` or `data` show on the matching field. A repeated email is refused.

### `POST /AQUACOMMUNICA/apk/login/`
No token.

```jsonc
// request
{"email": "anil.k@example.in", "password": "…", "uid": "<install id>", "force": false}

// response, signed in (staff, when the server skips OTP)
{"success": true, "data": {"user": AppUser, "tokens": {"access": "…", "refresh": "…"}}}

// response, OTP sent (customers; today every role)
{"success": true, "message": "OTP sent", "data": {"role": "parent_user"}}   // role optional, also data.user.role
```

- `force: true` signs out the session on another phone; the app asks first when the server answers `409` or `code: "session_active"`.
- If the OTP-pending response names a role the flavor does not allow, the app turns the account away before the OTP step.

### `POST /AQUACOMMUNICA/apk/login/verify-otp/`
```jsonc
{"email": "…", "otp": "1234"}       // → {"data": {"user": AppUser, "tokens": {...}}}
```

### `POST /AQUACOMMUNICA/apk/logout/`
`{"refresh": "<token>"}`. Best effort: tokens are deleted on the phone whatever the answer.

### `POST /AQUACOMMUNICA/apk/check-device-serial/`
First step of mapping a device (Assign and Replace). Bearer token.

- **Body:** `serial_number`.
- **200:** `data: {serial_number, device_type, encrypted_uuid}`: the device is free. The app passes `encrypted_uuid` to the device unread.
- **409** already mapped, **404** not registered.

### `GET /AQUACOMMUNICA/apk/device-types/`
The types for "Give Life To Device". Bearer token, no parameters. `200` `data`: list of `{device_type, label, default_bt_name}`. `default_bt_name` is a prefix (`SILBTTX`) and filters the Bluetooth scan; `create-device` makes the numbered name. Both repeater types share `SILBTRP`, so the app asks the user to check the device. Items without a name are left out. `403` inactive or expired licence profile.

### `POST /AQUACOMMUNICA/apk/create-device/` (production)
"Give Life To Device". Body: `device_type` (transmitter, repeater_l1, repeater_l2, gateway, receiver), `date_time` (ISO 8601, sent in UTC). `201` `data`: `id, device_type, sl_no, uid, secret_code, bt_name, validity_from, validity_to, licence_check_enable`. `400` field errors in `data`; `403` not production; `409` no UID left, or number clash. Every success uses up a number, so the app never repeats this call by itself.

**Pending:** the firmware's Bluetooth commands that read, store and clear the identity. Until they exist, the real server's types are listed but the app stops at the scan, before a number is used up; Give Life, Reset and Replace work with demo data only.

### Pending on the server: change, reset and replace a device (production)
Proposed by the app, not agreed with the server team yet. Bearer token, the usual `{success, message, data}` envelope, `403` when the role is not production. A **device** below is the `data` of `create-device/`.

| Call | Body | Answer |
|---|---|---|
| `POST /AQUACOMMUNICA/apk/device-details/` | `sl_no` | `200` `data`: device, plus `bt_address`: the address last sent to `replace-device/`, `null` if never replaced. `404` not registered |
| `POST /AQUACOMMUNICA/apk/recreate-device/` | `device_type`, `date_time`, `previous`: the device as read over Bluetooth | `201` `data`: the new device. In one transaction the server deletes `previous` and creates the new identity |
| `POST /AQUACOMMUNICA/apk/reset-device/` | `date_time`, `device`: the device as read before it was cleared | `200`. The server removes the device from its mapping and marks it unregistered (dead) |
| `POST /AQUACOMMUNICA/apk/replace-device/` | `date_time`, `device`, `bt_address`: Bluetooth address of the device that now holds these details | `200`. The server stores `bt_address` for this serial number. The mapping stays as it is |

- `recreate-device/`: if the answer is lost, the user may send the same `previous` again. It is deleted by then, and that must not be an error.
- `reset-device/` and `replace-device/` must be safe to repeat: the app calls them again when the answer was lost.
- After a replacement the old and the new device hold the same identity; only the Bluetooth address tells them apart. Reset Device compares it with `bt_address`: any other device is the old one, is only cleared, and `reset-device/` is not called. Resetting the current device first clears the old ones nearby, then calls `reset-device/` once.
- iOS does not give apps the real Bluetooth address, so this comparison works on Android only. The firmware's read command should return a hardware id to use instead.
- Before `recreate-device/` the app calls `device-details/` and refuses a device that was replaced, because its number belongs to the new device. `404` means the number is free, and the app goes on; so `recreate-device/` must accept a `previous` that is not registered. Any other error stops the change.

### AppUser
```jsonc
{"id": 7, "email": "anil.k@example.in", "first_name": "Anil", "last_name": "Kumar", "role": "parent_user"}
```
`role`: `superadmin` (cannot use the app), `executive`, `dealer`, `dealer_executive` (same rights as a dealer, see SRS 3.9), `production`, `parent_user`, `child_user`, `technician` (cannot use the app: the server gives this role no customer data).

## Tanks and alerts (spec v1.1 section 12)

| Method and path | Used by | Response |
|---|---|---|
| `GET /sites` | Tanks tab | `[Site]` |
| `GET /sites/{siteId}/level` | Tanks card, live tank (every 30 s) | `TankLevel` |
| `GET /devices/{uid}` | Live tank, device strip | `DeviceInfo` |
| `GET /devices/{txUid}/levels?from=&to=&bucket=` | History | `[LevelPoint]` |
| `GET /alerts` | Alerts tab (every 30 s) | `[Alert]` |
| `POST /alerts/{id}/ack` | Alerts, Ack | `{"note": "…"}` optional |

Customers see only their own account's sites and alerts; staff see their allocated customers'.

```jsonc
// Site
{"siteId": "S1", "name": "Home – overhead tank", "location": "Thrissur",
 "devices": [{"uid": "10000001", "cls": "TX", "type": "transmitter", "name": "SN-TX-1001"}],
 "tank": {"type": "overhead", "typeName": null, "heightCm": 150, "capacityL": 1000, "sensorCount": 4}}   // shown in the tank list; may be missing on older sites

// TankLevel
{"tx": "10000001", "lvl": 50, "flow": false, "patFault": false, "lowAlarm": false,
 "batt": 80, "battMv": 3050, "at": "2026-12-14T08:00:00Z", "ageS": 30,
 "state": "OK",                                   // COMM_LOSS and WAIT_FRESH mean no data; SENSOR_FAULT
 "pump": {"phase": "IDLE", "leftS": 0}}           // IDLE, RUNNING, STOPPING

// DeviceInfo
{"uid": "50000001", "cls": "RX", "fw": "1.2.0", "online": true, "lastSeen": "2026-12-14T08:00:00Z"}

// LevelPoint; from and to are UTC ISO 8601; bucket is "5m" (24 h) or "1h" (7 days)
{"t": "2026-12-14T08:00:00Z", "lvl": 50, "flow": false}

// Alert
{"id": "A1", "type": "LOW_WATER", "severity": "warning",   // info, warning, critical
 "siteId": "S1", "uid": "10000001", "detail": "Level 25 %", "state": "ACTIVE",
 "raisedAt": "…", "clearedAt": null, "ackAt": null, "ackBy": null, "note": null}
```

Level freshness: the app shows a level only when `ageS` ≤ 600 and `state` is not a no-data state (spec section 15, `lib/data/level_rules.dart`).

## Pump commands over the internet

### `POST /devices/{rxUid}/commands`
Header `Idempotency-Key: <uuid>`.
```jsonc
{"cmd": "PUMP_START", "args": {}}      // or PUMP_STOP  → 202 {"cmdId": "c-123"}
```

### `GET /commands/{cmdId}`
Polled every 2 s until the result or a 70 s deadline.
```jsonc
{"cmdId": "c-123", "state": "SENT", "res": null, "leftS": null}   // SENT, DONE, EXPIRED
{"cmdId": "c-123", "state": "DONE", "res": 0, "code": "OK", "leftS": 600}   // code: optional result name
```
- No answer, or `502`/`503`/`504`, while polling does not fail the command: the app keeps asking until the deadline.
- `EXPIRED` shows result 11.

### Result codes
Shared with the Bluetooth AQRA frame (`lib/core/result_texts.dart`):

| Code | Text |
|---|---|
| 0 | OK |
| 1 | No fresh level data |
| 2 | Tank is full |
| 3 | Pump is in stop hold, try later |
| 4, 5 | Security check failed, try again |
| 6 | Pump is not running |
| 7 | Command was not understood |
| 8 | Wrong receiver |
| 9 | Invalid settings |
| 10 | Could not save |
| 11 | Command expired |

## Bluetooth frame signing

### `POST /devices/{rxUid}/ble-command`
The phone holds no key. For every Bluetooth command it asks the server to sign a frame for the Receiver's current challenge. Header `Idempotency-Key: <uuid>`.
```jsonc
// request; challenge is the 8 bytes from AQRS [24–31], hex
{"cmd": 1, "arg1": 0, "arg2": 0, "challenge": "0011223344556677"}
// response: the 32-byte AQRC frame, 64 hex characters
{"frame": "4151524301…"}
```
`cmd`: `1` pump start, `2` pump stop, `3` CONFIG (arg1 = mode bits, arg2 = starter pulse 1–10 s).

Who may ask: staff for allocated customers' Receivers; parent_user for their own Receivers (all commands); child_user START and STOP only; production none. The app does not let production open a Receiver from Nearby, but the server must still refuse whatever a role may not do. See [STAFF_CUSTOMERS_API.md](STAFF_CUSTOMERS_API.md#customer-access).

## Customers, sites and family

Summary; shapes and rules are in [STAFF_CUSTOMERS_API.md](STAFF_CUSTOMERS_API.md).

| Method and path | App action | Allowed |
|---|---|---|
| `GET /customers` | Staff customer list | dealer, executive, dealer_executive |
| `GET /customers/{id}` | Customer page | staff (allocated), the account's own users |
| `GET /customers/me` | Home tab | parent_user, child_user |
| `POST /customers/{id}/sites` | Add site | staff, parent_user |
| `PATCH /sites/{siteId}` | Rename site | staff, parent_user |
| `POST /sites/{siteId}/devices` | Assign device by serial | staff, parent_user |
| `PUT /sites/{siteId}/devices/{uid}` | Replace device with a new one, by serial | staff, parent_user |
| `DELETE /sites/{siteId}/devices/{uid}` | Remove device | staff, parent_user |
| `PUT /sites/{siteId}/settings` | Pump and alarm settings | staff, parent_user |
| `POST /customers/{id}/users` | Add family member | staff, parent_user |
| `DELETE /customers/{id}/users/{userId}` | Remove family member | staff, parent_user |

child_user must get `403` on every write. The app hides the controls, but the server must enforce the rule.

## Softland license server (staff app)
Client: `packages/sil_license`, copied from the SIL WhatsApp app. Separate from the AQUA server: no AQUA password or token is sent there, and the `BaseUrl` it returns is not used. Base: QA `https://202.88.237.210:8093/LicenceMgmt/public/api/`, LIVE `https://licencemanagement.softlandindia.net/public/api/`. HTTPS is tried first, then HTTP, also when the certificate is not valid; on an untrusted network the license answer can therefore be read or changed.

| Call | Use |
|---|---|
| `POST ProductRegistration` | Register a company, returns `CustomerId` |
| `POST ProductAuthentication` | Customer ID approved? |
| `POST DeviceRegistration` | Bind this phone (`DeviceType` 3) |
| `POST CheckDeviceStatus` | Status 1 or 3 valid, 7 expired; `LicenceActiveTo` |
