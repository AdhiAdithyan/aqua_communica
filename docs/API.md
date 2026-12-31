# Server API reference

Every server call the AQUA COMMUNICA and AQUA Staff apps make. For each call: what it is for, who uses it, the parameters the app sends, what it answers and the errors the app handles. Code: `lib/data/auth_repository.dart` (sign-in, devices), `lib/data/aqua_api.dart` (tanks, alerts, pump), `lib/data/customers.dart` (customers, sites, family), `lib/ble/device_activation.dart` and `lib/ble/device_mapping.dart` (device shapes), `packages/sil_license` (license).

| Group                               | Base path                                                                                                                      | Status                                                                                                                                                                     |
| ----------------------------------- | ------------------------------------------------------------------------------------------------------------------------------ | -------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| Sign-in and devices                 | `/AQUACOMMUNICA/apk`                                                                                                           | Live on the server; device calls marked *not yet verified* are not yet tested against the app                                                                              |
| Token refresh                       | `/AQUACOMMUNICA/web/core/token/refresh/`                                                                                       | Live                                                                                                                                                                       |
| Tanks, alerts, pump commands        | `DATA_API_PATH` (default `/api/v1`)                                                                                            | Spec v1.1 section 12. Live on the server (the app's default). `FakeAquaApi` serves the same shapes with `USE_FAKE_DATA=true`, except `ble-command`, which it refuses (501) |
| Customers, sites, family, ownership | `DATA_API_PATH`                                                                                                                | Live on the server. Contract: [STAFF_CUSTOMERS_API.md](STAFF_CUSTOMERS_API.md). `FakeStaffApi` serves it with `USE_FAKE_DATA=true`                                         |
| Softland license                    | `https://licencemanagement.softlandindia.net/public/api/` (LIVE) or `https://202.88.237.210:8093/LicenceMgmt/public/api/` (QA) | Softland's server, not AQUA's                                                                                                                                              |

The server origin is `API_ORIGIN` (`--dart-define=API_ORIGIN=https://<server>`). The data path is `DATA_API_PATH`.

## Contents

1. Common rules
2. Sign-in and account (APK API)
3. Devices: Give Life, Reset, Replace (production, APK API)
4. Tanks, levels, history, alerts (data API)
5. Pump commands over the internet
6. Bluetooth frame signing
7. Customers, sites, devices, family, ownership (data API)
8. Softland license server (staff app)
9. Shared shapes and error handling
10. Calls by user type

---

## 1. Common rules

### Authentication
- After sign-in every call sends `Authorization: Bearer <access>`, except the calls marked *no token*.
- On `401` the app refreshes the access token once (one refresh at a time for parallel requests) and repeats the call.
- Refresh: `POST /AQUACOMMUNICA/web/core/token/refresh/` with `{"refresh": "<token>"}` returns `{"access": "...", "refresh": "..."}`. The server rotates refresh tokens, so the app always stores the new one.
- The answer to a refresh:
  - **A token:** saved; the session goes on.
  - **The server refusing the token:** signed out at once. That is a `401` with a JSON body, or a `400` or `403` whose JSON names `token_not_valid` or the `refresh` field, also inside a `{success, message, ...}` envelope.
  - **The refresh token's own expiry (`exp`) has passed:** signed out without asking the server.
  - **Anything else** (no answer, timeout, bad certificate, HTML page or redirect from a captive portal, `404`, `407`, `408`, `429`, 5xx, JSON without a token): the session is kept and the next call tries again.

### Retries on a weak connection
- `GET`, `HEAD`, and any call with an `Idempotency-Key` header are sent again after 1 s and then 3 s on no answer, a timeout, or `502`/`503`/`504`.
- Other `POST`, `PUT`, `PATCH` and `DELETE` calls are not repeated automatically. The user taps again, or the screen repeats the call with the same key where the call supports it.
- A cancelled call and a bad TLS certificate are not retried.

### Idempotency
Calls that change something on the server and can be sent twice carry `Idempotency-Key: <uuid>`:
- `POST /devices/{rxUid}/commands` and `POST /devices/{rxUid}/ble-command`: one key per button press. An HTTP retry reuses it. A moved Bluetooth challenge (result 4 or 5) sends a new request with a new key.
- `POST /customers/{id}/transfer-ownership/request`: one key per set of details. `.../confirm`: one key per `transfer_id`. The app resends the same key after a lost answer.

Calls without a key that the app repeats by hand must be safe to repeat: `reset-device/` and `replace-device/` are (see section 3).

### Errors
The app reads these bodies and shows `message` as it is:

```jsonc
{"success": false, "message": "…", "errors": {"field": ["…"]}, "code": "…"}   // APK API
{"error": {"code": "…", "message": "…"}}                                       // spec v1.1
{"detail": "…"}                                                                 // DRF
{"email": ["A user with this email already exists."]}                          // DRF field errors
```

Field errors show on the matching form field. A message no field can show is shown above the form. Status codes the app treats specially:

| Status              | Meaning in the app                                                                                                                               |
| ------------------- | ------------------------------------------------------------------------------------------------------------------------------------------------ |
| `401`               | Refresh, then retry; refused refresh signs out                                                                                                   |
| `403`               | Not allowed for this role; shown as the server's message                                                                                         |
| `404`               | Not found; for device calls it can mean "number is free" (see section 3)                                                                         |
| `409`               | Conflict: already mapped, session on another phone (`code: session_active`), or a device used elsewhere (`code: device_assigned`, `class_taken`) |
| `400`               | Validation; field messages in `errors` or `data`                                                                                                 |
| `502`, `503`, `504` | Retried (see above); if still failing, shown as "No connection"                                                                                  |

### Lists
List endpoints may return a bare array or `{"items": [...]}`. The app accepts both.

### Date and time
- Request timestamps (`date_time`) are UTC, whole seconds, ISO 8601, ending in `Z`: `2026-12-16T10:30:00Z`.
- Response timestamps are ISO 8601 with `Z` or an offset. Dates for validity are `YYYY-MM-DD`.

---

## 2. Sign-in and account (APK API)

All paths are under `/AQUACOMMUNICA/apk`. These calls carry no token unless marked.

### `POST /AQUACOMMUNICA/apk/create-parent-user/`
**Use:** a new customer creates their own account (customer app, Create account). No token.

| Parameter          | Type   | Required | Notes                                                                                         |
| ------------------ | ------ | -------- | --------------------------------------------------------------------------------------------- |
| `first_name`       | string | yes      | 2–100 characters                                                                              |
| `last_name`        | string | yes      | 1–100 characters                                                                              |
| `email`            | string | yes      | Sent lower-case; becomes the sign-in name                                                     |
| `phone_number`     | string | yes      | 10–15 digits; spaces, dashes and a leading `+` are allowed                                    |
| `address`          | string | yes      | 5–250 characters                                                                              |
| `district`         | string | yes      | 2–100 characters                                                                              |
| `state`            | string | yes      | 2–100 characters                                                                              |
| `pincode`          | string | yes      | 6 digits, first digit 1–9                                                                     |
| `gst_number`       | string | no       | 15 letters and digits, upper-case. Left out when empty. Optional on the server (audit 24-12). |
| `password`         | string | yes      | 6–128 characters; spaces count                                                                |
| `confirm_password` | string | yes      | Must equal `password`                                                                         |
| `client_type`      | string | yes      | Always `direct` from the app (`dealer` or `direct` on the server)                             |

**201:** `{"success": true, "message": "…", "data": {"user": {...}, "profile": {...}}}`, no tokens. The app goes back to sign-in with the email filled in.
**Errors:** `400` with field messages (repeated email, invalid values).

### `POST /AQUACOMMUNICA/apk/login/`
**Use:** first sign-in step, for every role. Staff get tokens at once (the server sends no OTP to staff); customers get an OTP. No token.

| Parameter  | Type   | Required   | Notes                                                                   |     |
| ---------- | ------ | ---------- | ----------------------------------------------------------------------- | --- |
| `email`    | string | yes        | Trimmed                                                                 |     |
| `password` | string | staff only | Omit for customers (email, then OTP)                                    |     |
| `uid`      | string | yes        | Install id: a random id kept on the phone (see `_installId`)            |     |
| `force`    | bool   | yes        | `false` first. `true` after the user agrees to sign out the other phone |     |

**Answers:**
```jsonc
// signed in (staff: the server sends no OTP)
{"success": true, "data": {"user": AppUser, "tokens": {"access": "…", "refresh": "…"}}}

// OTP sent (customers only)
{"success": true, "message": "OTP sent", "data": {"role": "parent_user"}}   // role optional, also data.user.role
```
- If the OTP answer names a role the flavor does not allow, the app turns the account away before the OTP screen.
- **Errors:** `401` wrong email or password; `409` or `code: "session_active"`: the account is signed in on another phone. The app asks before sending `force: true`, which signs the other phone out.
- **Customers without a password:** the server sends the code only to `parent_user` and `child_user`. Staff or an unknown email without a password get `401`. A customer without a licence gets `403` `Your profile is not active`. More than 30 code checks for one account in 24 hours gets `429`.

### `POST /AQUACOMMUNICA/apk/login/verify-otp/`
**Use:** second sign-in step for customers, after the emailed code. No token.

| Parameter | Type   | Required | Notes                      |
| --------- | ------ | -------- | -------------------------- |
| `email`   | string | yes      | The same email as `login/` |
| `otp`     | string | yes      | 4 digits                   |

**200:** `{"data": {"user": AppUser, "tokens": {...}}}`.
**Errors:** `401` invalid or expired code. The screen offers a new code after the timer.

### `POST /AQUACOMMUNICA/apk/logout/`
**Use:** the Account tab's log out, after the user confirms. Sends the Bearer token and the refresh token in the body.

| Parameter | Type   | Required | Notes                          |
| --------- | ------ | -------- | ------------------------------ |
| `refresh` | string | yes      | The refresh token to blacklist |

Best effort: the phone deletes its tokens whatever the answer.

### `POST /AQUACOMMUNICA/web/core/token/refresh/`
**Use:** automatic, when an access token is refused. No token.

| Parameter | Type   | Required | Notes                     |
| --------- | ------ | -------- | ------------------------- |
| `refresh` | string | yes      | The current refresh token |

**200:** `{"access": "…", "refresh": "…"}`. The new refresh token replaces the old one at once.

### AppUser
```jsonc
{"id": 7, "email": "anil.k@example.in", "first_name": "Anil", "last_name": "Kumar", "role": "parent_user"}
```
`role` values:

| Role                                      | App            | Notes                                                                          |
| ----------------------------------------- | -------------- | ------------------------------------------------------------------------------ |
| `parent_user`                             | AQUA COMMUNICA | Account holder                                                                 |
| `child_user`                              | AQUA COMMUNICA | Family member: view and start/stop only                                        |
| `executive`, `dealer`, `dealer_executive` | AQUA Staff     | Dealer rights; `dealer_executive` for the dealer's customers in their district |
| `production`                              | AQUA Staff     | Device registration only                                                       |
| `superadmin`                              | neither        | Cannot use the apps                                                            |
| `technician`                              | neither        | Server gives no customer data                                                  |

---

## 3. Devices: Give Life, Reset, Replace (production)

Production uses these in the Register tab. The Bluetooth steps of these flows are pending in the firmware; until they exist, the app runs them with demo data only (see the notes).

### `GET /AQUACOMMUNICA/apk/device-types/`
**Use:** Give Life To Device, the type list (`ActivationType`). Bearer token. No parameters.

**200:** `{"data": [{"device_type": "transmitter", "label": "Transmitter (TX)", "default_bt_name": "SILTX"}, ...]}`

| Field             | Notes                                                                                                                                                            |
| ----------------- | ---------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| `device_type`     | `transmitter`, `repeater`, `gateway`, `receiver`                                                                                                                 |
| `label`           | Text shown to the user                                                                                                                                           |
| `default_bt_name` | Prefix used as the Bluetooth scan filter. Items without one are left out. `SILRP` is shared by both repeater types, so the app asks the user to check the device |

**403:** inactive or expired licence profile.

### `POST /AQUACOMMUNICA/apk/check-device-serial/`
**Use:** step 1 of mapping a device (Assign device and Replace device in the customer page). Checks the serial number is free. Bearer token.

| Parameter       | Type   | Required | Notes                           |
| --------------- | ------ | -------- | ------------------------------- |
| `serial_number` | string | yes      | As typed; the server matches it |

**200:** `{"data": {"serial_number": "…", "device_type": "…", "encrypted_uuid": "…"}}`. The device is free. The app passes `encrypted_uuid` to the device over Bluetooth without reading it.
**409:** already mapped. **404:** not registered.

### `POST /AQUACOMMUNICA/apk/create-device/`
**Use:** Give Life To Device: makes a new serial number, UID and secret code for a blank device. Bearer token, production only.

| Parameter     | Type   | Required | Notes                            |
| ------------- | ------ | -------- | -------------------------------- |
| `device_type` | string | yes      | One of the six type values above |
| `date_time`   | string | yes      | UTC, see section 1               |

**201:** `{"data": {"id", "device_type", "sl_no", "uid", "secret_code", "bt_name", "validity_from", "validity_to", "licence_check_enable", "uuid"}}`. `uuid` is optional and shown when the server sends it.
**400:** field errors in `data`. **403:** not production. **409:** no UID left, or a number clash.

**Proof is required on the Bluetooth set (A-26).** The `proof` field of this answer must be sent to the device as the 12th field of the `$1,config` set. Firmware of 28-12-2026 refuses an 11-field set (no proof) with `$1,format_error#`, and the app refuses to send one. Tests and bench tools must send the proof too.

Every success uses up a number. The app never repeats this call by itself; a retry after a lost answer would make a second device. After a create with no clear answer (no connection, timeout, 5xx, 408, 429 or an unreadable reply) the Give Life screen does not send it again; only a 4xx refusal allows another try. The server has no `Idempotency-Key` for this call.

### `POST /AQUACOMMUNICA/apk/recreate-device/` *(route on the server; not yet verified against the app)*
**Use:** Give Life To Device, "change details" on a device that already has details. The user confirms. The server deletes the old identity and creates a new one. Bearer token, production only.

| Parameter     | Type   | Required | Notes                                                                                     |
| ------------- | ------ | -------- | ----------------------------------------------------------------------------------------- |
| `device_type` | string | yes      |                                                                                           |
| `date_time`   | string | yes      |                                                                                           |
| `previous`    | object | yes      | `{"sl_no": "<serial>"}` only: the old device's serial number. Other fields are not needed |

**201:** the new device (same `data` shape as `create-device/`).
**Rules:** if the answer is lost, the app may send the same `previous` again. It is deleted by then, which must not be an error. The app refuses to call this for a device that was replaced, because its number belongs to the new device.

### `POST /AQUACOMMUNICA/apk/device-details/` *(route on the server; not yet verified against the app)*
**Use:** Give Life To Device reads the details the server has for a serial number, before writing them. Used before Reset and Replace too. Bearer token, production only.

| Parameter | Type   | Required | Notes             |
| --------- | ------ | -------- | ----------------- |
| `sl_no`   | string | yes      | The serial number |

**200:** `{"data": {device fields, "bt_address": "…" or null}}`. `can_release` (true when the server accepts `release-device/`, a unit on a customer or dealer account) and `cleared` are read by Reset Device. `bt_address` is the address last sent to `replace-device/`, `null` if never replaced. `can_recreate` (false when the server would refuse a new number) and `recreate_problem` (`device_assigned`, `device_on_tank` or `null`) tell the app before it clears a device for re-issue; the Give Life flow stops with the reason and clears nothing.
**404:** not registered. In Give Life a 404 means the number is free and the app goes on; for other errors the change stops.

### `POST /AQUACOMMUNICA/apk/reset-device/` *(route on the server; not yet verified against the app)*
**Use:** Reset Device, after the device is cleared over Bluetooth. The server removes it from its mapping and marks the number unregistered (dead). Bearer token, production only.

| Parameter   | Type   | Required | Notes                                                                                            |
| ----------- | ------ | -------- | ------------------------------------------------------------------------------------------------ |
| `date_time` | string | yes      |                                                                                                  |
| `device`    | object | yes      | `{"sl_no": "<serial>"}`: the device as read before it was cleared. The server reads only `sl_no` |
| `device_type` | string | yes    | `transmitter`, `repeater`, `gateway` or `receiver`. Another type is refused (409 `device_type_mismatch`) |

**200.** Safe to repeat: the app calls it again when the answer was lost.

### `POST /AQUACOMMUNICA/apk/release-device/` *(route on the server; app call in PR #161)*
**Use:** Releases a device that belongs to a customer or dealer, so that Reset Device is accepted. Reset Device calls it after the Bluetooth clear, then `reset-device/`. Bearer token, production only.

| Parameter     | Type    | Required | Notes                                                                                           |
| ------------- | ------- | -------- | ----------------------------------------------------------------------------------------------- |
| `date_time`   | string  | yes      |                                                                                                 |
| `device`      | object  | yes      | `{"sl_no": "<serial>"}`                                                                          |
| `device_type` | string  | yes      | As for `reset-device/`                                                                          |
| `cleared`     | boolean | yes      | `true` when the unit answered the Bluetooth clear. `false` only for a dead or lost unit (user confirmed) |

**200.** Refused with 409 `device_not_cleared` (send `cleared: true` after the clear), `device_type_mismatch`, `device_on_tank` or `reissue_open`. Safe to repeat.

### `POST /AQUACOMMUNICA/apk/device-registration-status/` *(route on the server; not yet verified against the app)*
**Use:** Give Life, after the device has its details. The app reports `success` once the read-back matches. It reports `fail` only for a number the device never took (it still holds nothing): the server then deletes that device row, so the number is dead. Bearer token, production only.
| Parameter             | Type   | Required | Notes                                  |
| --------------------- | ------ | -------- | -------------------------------------- |
| `serial_number`       | string | yes      | The number created                     |
| `registration_status` | string | yes      | `success` or `fail`                    |
| `device_type`         | string | yes      | Must match the device                  |
| `email`               | string | yes      | Email of the signed-in production user |
**201** on `success`; **200** on `fail` (`deleted: true`). A repeated `success` is **200** with `already_registered: true` (it was 409 `already_registered`); the app treats both as a repeat. On a re-issue the reply carries `replaces` (the old serial), at the top or in `data`; the app shows the owner-and-tanks move only after this reply. **409 `already_registered`** on a repeat `success`: the app treats it as done. **404** on a repeat `fail`: treated as done. Other errors keep the report pending, and the app sends it again on request.

### `POST /AQUACOMMUNICA/apk/replace-device/` *(route on the server; not yet verified against the app)*
**Use:** Replace device, after the new blank device received the old identity over Bluetooth. Stores the new device's Bluetooth address for this serial number; the mapping stays. Bearer token, production only.

| Parameter    | Type   | Required | Notes                                                                                          |
| ------------ | ------ | -------- | ---------------------------------------------------------------------------------------------- |
| `date_time`  | string | yes      |                                                                                                |
| `device`     | object | yes      | `{"sl_no": "<serial>"}`: the identity written to the new device. The server reads only `sl_no` |
| `bt_address` | string | yes      | Bluetooth address of the device that now holds these details                                   |

**200.** Safe to repeat.

### Device object
The `device` fields used by the calls above (from `create-device/`):

| Field                          | Type   | Notes                                   |
| ------------------------------ | ------ | --------------------------------------- |
| `device_type`                  | string |                                         |
| `sl_no`                        | string | Serial number, e.g. `RXDEC1720260001`   |
| `uid`                          | string | Device UID                              |
| `secret_code`                  | string | Shown on the label; not exported to CSV |
| `bt_name`                      | string | Bluetooth name the device advertises    |
| `uuid`                         | string | Optional                                |
| `validity_from`, `validity_to` | string | `YYYY-MM-DD`                            |
| `id`, `licence_check_enable`   | int    | Server ids                              |

**Replaced devices.** After a replacement the old and the new device hold the same identity. Only the Bluetooth address tells them apart. Reset Device compares the address with `bt_address`: any other device is the old one and is only cleared, with no `reset-device/` call. Resetting the current device clears the old ones nearby first, then calls `reset-device/` once. iOS does not give apps the Bluetooth address, so this comparison works on Android only. The firmware's read command should return a hardware id for iOS.

**Recovery.** Before `recreate-device/`, the app calls `device-details/` and refuses a device that was replaced, because its number belongs to the new device. A 404 with code `device_reset` means the number was reset and cannot be used again: the change stops with the server's message. Any other 404 means the number is free, and the app goes on, so `recreate-device/` must accept a `previous` that is not registered.

---

## 4. Tanks, levels, history, alerts (data API)

Base `DATA_API_PATH`, default `/api/v1`. Spec v1.1 section 12. Customers see their own account's sites and alerts; staff see their allocated customers'.

### `GET /sites`
**Use:** Tanks tab: one card per site. No parameters.
**Answer:** `[Site]`.

### `GET /sites/{siteId}/level`
**Use:** Tank card and live tank screen. Polled every 30 s after each answer.

| Parameter | In   | Notes              |
| --------- | ---- | ------------------ |
| `siteId`  | path | From `Site.siteId` |

**Answer:** `TankLevel`. A level is shown only when `state` is not a no-data state (`COMM_LOSS`, `WAIT_FRESH`); the server decides freshness, not a fixed age (server answer 4, 30-12-2026) (spec section 15, `lib/data/level_rules.dart`).

### `GET /devices/{uid}`
**Use:** live tank device strip; device details (firmware, online state).

| Parameter | In   | Notes      |
| --------- | ---- | ---------- |
| `uid`     | path | Device UID |

**Answer:** `DeviceInfo`.

### `GET /devices/{txUid}/levels`
**Use:** Level history screen (24 hours, 7 days or 30 days).

| Parameter | In    | Type         | Required | Notes                                     |
| --------- | ----- | ------------ | -------- | ----------------------------------------- |
| `txUid`   | path  | string       | yes      | Transmitter UID                           |
| `from`    | query | ISO 8601 UTC | yes      | Start of the range                        |
| `to`      | query | ISO 8601 UTC | yes      | End of the range                          |
| `bucket`  | query | string       | yes      | `5m` for 24 hours, `1h` for 7 and 30 days |

**Answer:** `[LevelPoint]`.

### `GET /alerts`
**Use:** Alerts tab. Polled every 30 s. No parameters.
**Answer:** `[Alert]`. The app shows active alerts first, then newest.

### `POST /alerts/{id}/ack`
**Use:** Alerts tab, Acknowledge.

| Parameter | In   | Type   | Required | Notes                                                  |
| --------- | ---- | ------ | -------- | ------------------------------------------------------ |
| `id`      | path | string | yes      | Alert id                                               |
| `note`    | body | string | no       | Sent only when not empty, e.g. "Gateway power checked" |

**Answer:** any `2xx`.

### Shapes
```jsonc
// Site
{"siteId": "S1", "name": "Home – overhead tank", "location": "Thrissur",
 "devices": [{"uid": "10000001", "cls": "TX", "type": "transmitter", "name": "SN-TX-1001"}],
 "settings": SiteSettings,
 "tank": {"type": "overhead", "typeName": null, "heightCm": 150, "capacityL": 1000, "sensorCount": 4}}
// tank may be missing on older sites

// TankLevel
{"tx": "10000001", "lvl": 50, "flow": false, "patFault": false, "lowAlarm": false,
 "batt": 80, "battMv": 3050, "at": "2026-12-14T08:00:00Z", "ageS": 30,
 "state": "OK",                                   // COMM_LOSS and WAIT_FRESH mean no data; SENSOR_FAULT
 "pump": {"phase": "IDLE", "leftS": 0}}           // IDLE, RUNNING, STOPPING

// DeviceInfo
{"uid": "50000001", "cls": "RX", "fw": "1.2.0", "online": true, "lastSeen": "2026-12-14T08:00:00Z", "reporting": true, "warning": null, "warningText": null}  // warningText: CLOCK_NOT_SYNCED text for a Gateway, shown on the device row

// LevelPoint
{"t": "2026-12-14T08:00:00Z", "lvl": 50, "flow": false}

// Alert
{"id": "A1", "type": "LOW_WATER", "severity": "warning",   // info, warning, critical
 "siteId": "S1", "uid": "10000001", "detail": "Level 25 %", "state": "ACTIVE",
 "raisedAt": "…", "clearedAt": null, "ackAt": null, "ackBy": null, "note": null}
```

`cls`: `TX` (transmitter), `GW` (gateway), `RX` (receiver), `FR` (repeater).

---

## 5. Pump commands over the internet

Used by the tank screen's Start pump and Stop pump, for staff and customers (`canControlPumps`). The app polls the status until a result or the deadline.

### `POST /devices/{rxUid}/commands`
**Use:** start or stop the pump through the Receiver, over the internet.

| Parameter         | In     | Type   | Required | Notes                       |
| ----------------- | ------ | ------ | -------- | --------------------------- |
| `rxUid`           | path   | string | yes      | Receiver UID                |
| `Idempotency-Key` | header | uuid   | yes      | One per button press        |
| `cmd`             | body   | string | yes      | `PUMP_START` or `PUMP_STOP` |
| `args`            | body   | object | yes      | Always `{}` from the app    |

**202:** `{"cmdId": "c-123"}`.

### `GET /commands/{cmdId}`
**Use:** polled every 2 s after the command until a result or a 70 s deadline.

| Parameter | In   | Notes                |
| --------- | ---- | -------------------- |
| `cmdId`   | path | From the POST answer |

**Answer:**
```jsonc
{"cmdId": "c-123", "state": "SENT", "res": null, "leftS": null}            // SENT, DONE, EXPIRED
{"cmdId": "c-123", "state": "DONE", "res": 0, "code": "OK", "leftS": 600}  // code optional
```
- No answer, or `502`/`503`/`504`, while polling does not fail the command. The app keeps asking until the deadline.
- `EXPIRED` shows result 11.

### Result codes
Two tables, one per source. `receiverResultText` (`lib/core/result_texts.dart`) is for every Bluetooth AQRA result and follows the Receiver firmware (`AM_R_*`, `aqua_mgmt.h`). `resultText` is for server command results (`pump_controller.dart`, `EXPIRED` shows 11). A Gateway answer uses `gatewayResultText`.

| Code | Receiver (AQRA) | Server command |
| ---- | --------------- | -------------- |
| 0    | OK | OK |
| 1    | No fresh level data | No fresh level data |
| 2    | Tank is full | Tank is full |
| 3    | Busy: pump is in stop hold, or the Receiver is busy (settings, update or restart) | Pump is in stop hold, try later |
| 4, 5 | Security check failed, try again | Security check failed, try again |
| 6    | Pump is not running | Pump is not running |
| 7    | Command was not understood | Command was not understood |
| 8    | Wrong receiver | Wrong receiver |
| 9    | Settings out of range (BAD_PROFILE) | Invalid settings |
| 10   | The Receiver could not save. Try again. (STORE_FAILED) | Could not save |
| 11   | Settings out of range (BAD_SETTINGS) | Command expired, or the device clock is not set |
| 12   | Not supported by this Receiver firmware (not sent by v1.2.1) | This receiver or gateway does not support that command. |
| 13   | Not defined: "Unknown result (13)" | The command values are not accepted. |

Code 3 depends on the command: `receiverResultText(code, cmd:, settings:)` picks the Receiver text.

---

## 6. Bluetooth frame signing

The phone holds no key. For every Bluetooth command it asks the server to sign a frame for the Receiver's current challenge. Bluetooth control therefore needs the internet for each command.

### `POST /devices/{rxUid}/ble-command`
**Use:** Receiver pump START and STOP, and the Receiver pump mode (CONFIG), over Bluetooth (Nearby and the Receiver control screen).

| Parameter         | In     | Type       | Required | Notes                                                                      |
| ----------------- | ------ | ---------- | -------- | -------------------------------------------------------------------------- |
| `rxUid`           | path   | string     | yes      | Receiver UID                                                               |
| `Idempotency-Key` | header | uuid       | yes      | One per command; a re-sign after a moved challenge uses a new key          |
| `cmd`             | body   | int        | yes      | `1` pump start, `2` pump stop, `3` CONFIG                                  |
| `arg1`            | body   | int        | yes      | For CONFIG: mode bits (b0 START_HOLD, b1 STOP_UNTIL_START); otherwise `0`  |
| `arg2`            | body   | int        | yes      | For CONFIG: starter pulse, 1–10 s; otherwise `0`                           |
| `challenge`       | body   | hex string | yes      | The 8 bytes at AQRS [24–31] of the Receiver's status, as 16 hex characters |

**200:** `{"frame": "4151524301…"}`: the 32-byte AQRC frame, 64 hex characters, to write to the Receiver.

**Who may ask:** staff for allocated customers' Receivers; parent_user for their own Receivers (all commands); child_user START and STOP only; production none. The app does not offer production a Receiver, but the server must still refuse what a role may not do. See [STAFF_CUSTOMERS_API.md](STAFF_CUSTOMERS_API.md#customer-access).

The app checks the Receiver's AQRA read-back (mode [10], pulse [11]) against what it sent.

### `POST /devices/{rxUid}/ble-profile`
**Use:** writes the site's saved pump run limit into the Receiver's profile over Bluetooth (Receiver settings, opened from a site). Save the site setting first (`PUT /sites/{id}/settings`); the server takes the limit from the saved setting, not from the request.

| Parameter         | In     | Type       | Required | Notes                                                                                                                   |
| ----------------- | ------ | ---------- | -------- | ----------------------------------------------------------------------------------------------------------------------- |
| `rxUid`           | path   | string     | yes      | Receiver UID                                                                                                            |
| `Idempotency-Key` | header | uuid       | yes      | One per write; a re-sign after a moved challenge uses a new key                                                         |
| `profile`         | body   | hex string | yes      | The Receiver's profile body: the last 24 bytes of its 26-byte Profile read (characteristic 843c0004), 48 hex characters |
| `challenge`       | body   | hex string | yes      | The 8 bytes at AQRS [24–31] of the Receiver's status, as 16 hex characters                                              |

**200:** `{"frame": "…", "autoStopMin": 45, "generation": 8}`: `frame` is the signed 64-byte AQRP frame (128 hex characters), written unchanged to characteristic 843c0004. `autoStopMin` is the limit the server signed.

**Errors:** 400 `profile` or `challenge` not valid; 403; 404; 409 `receiver_not_on_site`, `profile_transmitter_mismatch`, `pump_limit_out_of_range` (a stored site value above 60: change it first); 503 `ble_signing_disabled`. The app shows its own text for these codes (`_codeTexts` in `lib/core/api_error.dart`, from the A-6 table): the server message is kept for any other code.

**App flow** (`lib/ble/rx_profile.dart`, `runRxProfile`): read STATUS (challenge) and the Profile → this call → check the frame (`AQRP`, Receiver UID) → write it to 843c0004 → wait for the RESULT with command `0x10`: `0` stored, `9` refused, `10` could not store, `4`/`5` a moved challenge (signed again once). A `0` is success: the profile read still shows the **active** limit until a restart, so no read-back is compared. The limit becomes active after a restart.

### `POST /devices/{rxUid}/ble-wifi`
**Use:** sets the Receiver's Wi-Fi over Bluetooth (Receiver Wi-Fi, opened from Nearby by staff and the account holder). Not child users or production. The device must be on one of the caller's sites.

Body: `challenge` (16 hex digits, from the device's status), `ssid` (1 to 32 bytes), `password` (8 to 63 plain characters), `ip`, `mask`, `router`, `peerIp` (the Gateway of the site), `port` (1024 to 65535, the same on both ends), and optional `peerUid` (only when the site has more than one Gateway). `Idempotency-Key` header, one per write.

**200:** `{"frame": "<356 hex>", "peerUid": "<8 hex>"}`: `frame` is the signed, encrypted 178-byte AQRW frame, written unchanged to characteristic 843c0007. The password is never stored, logged or returned.

**App flow** (`lib/ble/wifi_setup.dart`, `runWifiSetup`): read STATUS → this call → check the frame (`AQRW`, length 178, Receiver UID) → write it to 843c0007 → wait for the RESULT with command `0x11`: `0` saved, `11` refused (check the settings), `4`/`5` a moved challenge (signed again once). A timeout says the settings may or may not be saved. Gateway Wi-Fi (`AQGW`, 843c1007) is not in the app yet.

**Errors:** 400 (the message names the field); 401; 403; 404; 409 `device_not_on_site`, `peer_not_on_site`, `peer_ambiguous`; 503 `ble_signing_disabled`.

### Restart the Receiver (`ble-command`, cmd 48)

After a stored `ble-profile` write (`restartRequired: true`), the app offers **Restart receiver now**. It is the same signed command as the pump flow: `POST /devices/{rxUid}/ble-command` with `{"cmd": 48, "arg1": 0, "arg2": 0, "challenge": "<16 hex>"}` and an `Idempotency-Key`; the 32-byte AQRC frame is written unchanged to the command characteristic (843c0002). The RESULT for command `0x30` comes first; the Receiver restarts about 1 s later, so the Bluetooth link drops (the app does not report it as a loss). Result `3` (BUSY) means a pump pattern or an update is running: the stored limit stays pending. Restarting is optional: a power cycle does the same.


---

## 7. Customers, sites, devices, family, ownership (data API)

The customers API is on the server; the write calls are not yet verified against the app. The contract is in [STAFF_CUSTOMERS_API.md](STAFF_CUSTOMERS_API.md) with shapes and rules; this section lists every call the app makes, what it is for and its parameters. `FakeStaffApi` serves the same shapes.

### `GET /customers`
**Use:** Customers tab (staff): the allocated customers, searched in the app. No parameters.
**Answer:** `{"items": [Customer]}` or `[Customer]`. Staff only; `403` for family members and the account holder.

### `GET /customers/{id}`
**Use:** Customer page (staff) and the account holder's own page.

| Parameter | In   | Notes       |
| --------- | ---- | ----------- |
| `id`      | path | Customer id |

**Answer:** `Customer`: `id, name, email, phone, address, sites[], users[]`.

### `GET /customers/me`
**Use:** Home tab, for the customer. For a family member, the account they belong to.
**Answer:** `Customer`.

### `POST /customers/{id}/sites`
**Use:** Add site (staff and the account holder); "Add tank" on a place adds to that place.

| Parameter  | In   | Type   | Required | Notes                                                                                                            |
| ---------- | ---- | ------ | -------- | ---------------------------------------------------------------------------------------------------------------- |
| `id`       | path | string | yes      | Customer id                                                                                                      |
| `name`     | body | string | yes      | Tank or site name                                                                                                |
| `location` | body | string | no       | Place; omitted when empty                                                                                        |
| `tank`     | body | object | no       | `{type, typeName, heightCm, capacityL, sensorCount, material, materialName, shape, widthCm}`; omitted when empty |

`tank.type`: `overhead`, `underground`, `ground`, `other`. For `other`, `typeName` is the user's own words (1–40 characters). `heightCm` 10–3000 (optional), `capacityL` 1–1000000 (required when a tank is given), `sensorCount` 1–4 (required). `material`: `plastic`, `concrete`, `aluminium`, `steel`, `fibreglass`, `brick`, `other` (optional); `materialName` is the user's own words for `other` (required then, 1–40 characters). `shape`: `cylindrical`, `rectangular`, `square`, `other` (optional). `widthCm` 10–3000 (optional; the diameter for a cylindrical tank). A tank edit sends all of them, so a `null` clears a value.

**201:** `CustomerSite`. **400:** name missing, or a tank value missing or out of range.

### `PATCH /sites/{siteId}`
**Use:** Edit site: rename, change place and tank details.

| Parameter  | In   | Type           | Required | Notes                                                  |
| ---------- | ---- | -------------- | -------- | ------------------------------------------------------ |
| `siteId`   | path | string         | yes      |                                                        |
| `name`     | body | string         | yes      |                                                        |
| `location` | body | string or null | yes      | `null` clears the place                                |
| `tank`     | body | object         | yes      | Same fields as above; a `null` field clears that field |

**200:** `CustomerSite`. **400:** as above.

### `PUT /sites/{siteId}/settings`
**Use:** Pump and alarm settings on a site (staff and the account holder).

| Parameter         | In   | Type   | Required | Notes                                                |
| ----------------- | ---- | ------ | -------- | ---------------------------------------------------- |
| `siteId`          | path | string | yes      |                                                      |
| `pumpMaxRunMin`   | body | int    | yes      | Pump run limit, 5–60 min                             |
| `lowAlarmPct`     | body | int    | yes      | `0` (off), `25` or `50` %                            |
| `offlineAlertMin` | body | int    | yes      | Device-offline alert after this many minutes, 10–120 |

**200:** `SiteSettings`. **400:** a value out of range.

### `POST /sites/{siteId}/devices` (by serial number)
**Use:** Assign device (customer page, site): attach a registered TX, GW, RX or repeater to a site.

| Parameter       | In   | Type   | Required | Notes                                       |
| --------------- | ---- | ------ | -------- | ------------------------------------------- |
| `siteId`        | path | string | yes      |                                             |
| `serial_number` | body | string | yes      | Must be a registered device from production |
| `device_type`   | body | string | yes      | Must match the registered type              |

**201:** `SiteDevice`. **404:** "No registered device has this serial number." **400:** type mismatch. **409** `device_assigned`: a TX, RX or PC already on another site, or any device on another customer's site. **409** `class_taken`: the site already has that class of device.

The app runs the check first (`check-device-serial/`, then the Bluetooth step) before calling this.

### `POST /sites/{siteId}/devices` (share)
**Use:** Share a Gateway or repeater already on another of the same customer's sites.

| Parameter | In   | Type   | Required | Notes                           |
| --------- | ---- | ------ | -------- | ------------------------------- |
| `siteId`  | path | string | yes      |                                 |
| `uid`     | body | string | yes      | Device UID of the shared device |

**201:** `SiteDevice` with the same `uid` as on the other site. **404:** the customer has no such device.

### `PUT /sites/{siteId}/devices/{uid}`
**Use:** Replace device on a site: a new registered device takes the place of `uid`.

| Parameter       | In   | Type   | Required | Notes                          |
| --------------- | ---- | ------ | -------- | ------------------------------ |
| `siteId`        | path | string | yes      |                                |
| `uid`           | path | string | yes      | The device being replaced      |
| `serial_number` | body | string | yes      | The new device's serial number |
| `device_type`   | body | string | yes      | Same class as the old device   |
| `old_unit`      | body | string | yes      | `cleared` (answered the Bluetooth clear) or `released` (dead or lost, user confirmed). Missing: 409 `old_unit_not_cleared` |

**200:** `SiteDevice`. Rules as for Assign. The replaced device is unlinked from the site and keeps its registration.

### `DELETE /sites/{siteId}/devices/{uid}`
**Use:** Remove device from a site (confirmed by the user).

| Parameter | In   | Notes |
| --------- | ---- | ----- |
| `siteId`  | path |       |
| `uid`     | path |       |

**204.** Unlinks the device from this site only. Other sites sharing it keep it.

### `POST /customers/{id}/users`
**Use:** Add family member (staff and the account holder). The server emails the new user their login email and a password, not a link.

| Parameter    | In   | Type   | Required | Notes                                     |
| ------------ | ---- | ------ | -------- | ----------------------------------------- |
| `id`         | path | string | yes      | Customer id                               |
| `email`      | body | string | yes      | Must not already be used by any AQUA user |
| `first_name` | body | string | yes      |                                           |
| `last_name`  | body | string | no       | Sent as `""` when empty                   |

**201:** `CustomerUser` with role `child_user`. **400:** `email` already exists, or invalid.

### `DELETE /customers/{id}/users/{userId}`
**Use:** Remove family member (confirmed by the user).

| Parameter | In   | Notes                       |
| --------- | ---- | --------------------------- |
| `id`      | path | Customer id                 |
| `userId`  | path | The family member's user id |

**204.** **403:** the account holder cannot be removed.

### `POST /customers/{id}/transfer-ownership/request`
**Use:** Transfer ownership, step 1 (account holder, Home tab). Nothing moves yet: the server emails a 6-digit code (valid 5 minutes) to the account holder. After step 2 all sites with their devices, settings and history move to a new owner. The server creates the new owner's account and emails the username and password. The previous owner keeps an account with no sites; their family members lose access. Only the account holder, for their own account.

| Parameter         | In     | Type   | Required | Notes                                                               |
| ----------------- | ------ | ------ | -------- | ------------------------------------------------------------------- |
| `id`              | path   | string | yes      | The account holder's customer id                                    |
| `Idempotency-Key` | header | uuid   | yes      | One per set of details; the same key again returns the first result |
| `first_name`      | body   | string | yes      | As create-parent-user                                               |
| `last_name`       | body   | string | yes      |                                                                     |
| `email`           | body   | string | yes      | The new owner's email; must not be an existing AQUA user            |
| `phone_number`    | body   | string | yes      |                                                                     |
| `address`         | body   | string | yes      |                                                                     |
| `district`        | body   | string | yes      |                                                                     |
| `state`           | body   | string | yes      |                                                                     |
| `pincode`         | body   | string | yes      | 6 digits                                                            |
| `gst_number`      | body   | string | no       | Omitted when empty                                                  |

No password is sent: the server creates one and emails it. The server should make it temporary, so the new owner must choose a new one at first sign-in, because email is not private. Customers sign in with email and OTP only (the app sends no password, PR #109), so the app does not use this password until D-12 is decided.

**202:** `{"transfer_id": 7, "status": "pending", "otp_expires_at": "…", "expires_in_seconds": 300, "otp_sent_to": "a***@example.in"}`. `status` is `completed` when the same key belongs to a transfer that is already done. **400:** the email already has an account (field error on `email`), or the customer has no sites. **429** `too_many_requests`: at most 5 requests per hour. A new request cancels an open one.

### `POST /customers/{id}/transfer-ownership/confirm`
**Use:** Transfer ownership, step 2: the code from the email. The sites move in one transaction.

| Parameter         | In     | Type   | Required | Notes                                                                 |
| ----------------- | ------ | ------ | -------- | --------------------------------------------------------------------- |
| `Idempotency-Key` | header | uuid   | yes      | One per `transfer_id`; the same key again returns the finished result |
| `transfer_id`     | body   | int    | yes      | From step 1                                                           |
| `otp`             | body   | string | yes      | 6 digits, as text (it may start with 0)                               |

**200:** `{"transfer_id", "status": "completed", "completed_at", "new_owner", "removed_users"}`. **400** `invalid_otp` or `otp_expired`, **404** `transfer_not_found`, **409** `transfer_not_pending`: nothing moves.

### Customer and site shapes

```jsonc
// Customer
{"id": "C1", "name": "Anil Kumar", "email": "anil.k@example.in", "phone": "+91 98470 11111",
 "address": "Thrissur, Kerala", "sites": [CustomerSite], "users": [CustomerUser]}

// CustomerSite
{"siteId": "S1", "name": "Home – overhead tank", "location": "Thrissur",
 "devices": [SiteDevice], "settings": SiteSettings,
 "tank": {"type": "overhead", "typeName": null, "heightCm": 150, "capacityL": 1000, "sensorCount": 4}}

// SiteDevice
{"uid": "10000001", "cls": "TX", "type": "transmitter", "name": "SN-TX-1001"}   // name optional

// SiteSettings
{"pumpMaxRunMin": 30, "lowAlarmPct": 25, "offlineAlertMin": 15}

// CustomerUser
{"id": 12, "email": "devi.k@example.in", "name": "Devi Kumar", "role": "child_user"}
```

### Who may call what

| Call                                   | Staff (dealer, executive, dealer_executive) | Account holder (parent_user) | Family (child_user) | Production |
| -------------------------------------- | ------------------------------------------- | ---------------------------- | ------------------- | ---------- |
| `GET /customers`                       | yes                                         | no                           | no                  | no         |
| `GET /customers/{id}`                  | allocated only                              | own account                  | own account         | no         |
| `GET /customers/me`                    | no                                          | yes                          | yes                 | no         |
| Add or edit sites, settings            | yes                                         | yes                          | 403                 | no         |
| Assign, share, replace, remove devices | yes                                         | yes                          | 403                 | no         |
| Family add and remove                  | yes                                         | yes                          | 403                 | no         |
| Transfer ownership                     | no                                          | yes                          | 403                 | no         |
| Pump START and STOP                    | yes                                         | yes                          | yes                 | no         |

Production registers devices (section 3) and nothing else here. The app hides the controls a role may not use, but the server must enforce this table itself.

---

## 8. Softland license server (staff app)

Used by the staff app before sign-in, on each start and each new day (`lib/data/license.dart`). Client: `packages/sil_license`, copied from the SIL WhatsApp app. It is separate from the AQUA server: no AQUA password or token is sent there. The `BaseUrl` the license server returns is not used.

Base: QA `https://202.88.237.210:8093/LicenceMgmt/public/api/`, LIVE `https://licencemanagement.softlandindia.net/public/api/` (selected by `LICENSE_LIVE=true`). QA (IP address, certificate never matches): HTTPS is tried first, then HTTP, also when the certificate is not valid. LIVE: HTTPS only. On an untrusted network, QA's license answer can therefore be read or changed.

### `POST ProductRegistration`
**Use:** Staff app, Register tab: register a company and get its Customer ID.

| Parameter                                                                                                                                                                  | Required            | Notes           |
| -------------------------------------------------------------------------------------------------------------------------------------------------------------------------- | ------------------- | --------------- |
| `CustomerName`, `CustomerContactPerson`, `CustomerAddress`, `CustomerCity`, `CustomerState`, `CustomerZip`, `CustomerContact`, `CustomerEmail`, `PhoneNumber`, `GSTNumber` | yes (from the form) | Company details |
| `DeviceModel`, `DeviceType` (3, mobile), `Version` (app version), `ProjectName` (`LICENSE_PROJECT`, default `Aqua_communica`)                                              | sent by the app     |                 |
| `DeviceIdentifier2`–`5`, `CustomerURL`, `UniqueIDentifier`, `CustomerCityId`                                                                                               | sent empty          |                 |

**Answer:** `status` `success` and `CustomerId`.

### `POST ProductAuthentication`
**Use:** Staff app, sign-in step 1: is this Customer ID approved for this phone?

| Parameter          | Notes                          |
| ------------------ | ------------------------------ |
| `UniqueIDentifier` | This phone's identifier        |
| `CustomerId`       | The Customer ID the user typed |

**Answer:** `Authenticationstatus` `approve` when approved; `ProductRegistrationId`, `ProjectCode`, `QMS` (message on refusal).

### `POST DeviceRegistration`
**Use:** Staff app, sign-in step 2: bind this phone to the approved product.

| Parameter               | Notes                   |
| ----------------------- | ----------------------- |
| `DeviceModel`           | `ANDROID` (or `IOS`)    |
| `UniqueIDentifier`      | This phone's identifier |
| `ProductRegistrationId` | From step 1             |
| `DeviceIdentifier1`     | This phone's identifier |
| `DeviceType`            | 3                       |
| `CreatedBy`             | 1                       |

**Answer:** `status` `Success`, `Block` (awaiting approval, shown as a message), or other (failed). `DeviceRegistrationId`, `ProjectName`.

### `POST CheckDeviceStatus`
**Use:** Staff app, each start, resume and new day: is the license still valid?

| Parameter               | Notes                   |
| ----------------------- | ----------------------- |
| `UniqueIDentifier`      | This phone's identifier |
| `ProductRegistrationId` |                         |
| `DeviceRegistrationId`  |                         |

**Answer:** `status` `1` or `3` = valid, `7` = expired. `LicenceActiveTo` gives the expiry date, shown on the Account tab.

---

## 9. Shared shapes and error handling

- **Envelope:** APK calls answer `{success, message, data}`; the app reads `data`. Data API calls answer the bare object or list.
- **Errors:** see section 1.
- **Empty lists** are `[]`, not `404`.
- **Repeat-safe:** every call the app repeats by itself is either `GET`, or carries `Idempotency-Key`, or is one of the device calls marked safe to repeat in section 3.
- **Demo:** `USE_FAKE_AUTH=true` (which also sets `USE_FAKE_DATA`) replaces these calls with in-memory fakes that keep the same shapes. Calls the fakes refuse: `ble-command` and `ble-profile` (501), the firmware Bluetooth commands, and the Softland license server in demo mode.

---

## 10. Calls by user type

Which calls each role's screens make. The role decides the tabs (`lib/features/home/home_shell.dart`) and the controls (`UserRole` in `lib/data/models.dart`). Section numbers in brackets refer to the calls above. A role that is not listed makes no server call: `superadmin` and `technician` cannot use either app.

### Every app user (both apps)

| Call                                              | When                                       |
| ------------------------------------------------- | ------------------------------------------ |
| `POST /AQUACOMMUNICA/apk/login/` [2]              | Sign-in, step 1                            |
| `POST /AQUACOMMUNICA/apk/login/verify-otp/` [2]   | Customers only: sign-in, step 2            |
| `POST /AQUACOMMUNICA/apk/logout/` [2]             | Account tab, log out                       |
| `POST /AQUACOMMUNICA/web/core/token/refresh/` [2] | Automatic, when an access token is refused |

### Account holder (`parent_user`), AQUA COMMUNICA

Tabs: Tanks, Home, Alerts, Nearby, Account.

| Tab or screen                                 | Calls                                                                                                                                                                                 |
| --------------------------------------------- | ------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| Sign-in, new account                          | `POST apk/create-parent-user/` [2], before sign-in                                                                                                                                    |
| Tanks; live tank                              | `GET /sites` [4]; `GET /sites/{id}/level` every 30 s [4]; `GET /devices/{uid}` [4]; `GET /devices/{tx}/levels` (history) [4]                                                          |
| Start pump, stop pump (internet)              | `POST /devices/{rx}/commands` [5]; `GET /commands/{cmdId}` every 2 s [5]                                                                                                              |
| Alerts                                        | `GET /alerts` every 30 s [4]; `POST /alerts/{id}/ack` [4]                                                                                                                             |
| Home (own account)                            | `GET /customers/me` [7]                                                                                                                                                               |
| Home: add or rename a site, tank details      | `POST /customers/{id}/sites` [7]; `PATCH /sites/{siteId}` [7]                                                                                                                         |
| Home: assign, replace, share, remove a device | `POST /AQUACOMMUNICA/apk/check-device-serial/` [3] (then Bluetooth step); `POST /sites/{id}/devices` [7]; `PUT /sites/{id}/devices/{uid}` [7]; `DELETE /sites/{id}/devices/{uid}` [7] |
| Home: pump and alarm settings                 | `PUT /sites/{siteId}/settings` [7]                                                                                                                                                    |
| Home: family members                          | `POST /customers/{id}/users` [7]; `DELETE /customers/{id}/users/{userId}` [7]                                                                                                         |
| Home: transfer ownership (two steps)          | `POST /customers/{id}/transfer-ownership/request` [7], then `POST /customers/{id}/transfer-ownership/confirm` with the 6-digit code [7]                                              |
| Nearby: Receiver pump START/STOP              | `POST /devices/{rx}/ble-command` (cmd 1, 2) [6]                                                                                                                                       |
| Nearby: Receiver pump mode                    | `POST /devices/{rx}/ble-command` (cmd 3, CONFIG) [6]                                                                                                                                  |

### Family member (`child_user`), AQUA COMMUNICA

Tabs: Tanks, Home, Alerts, Nearby, Account. View only, except pump START and STOP.

| Tab or screen                            | Calls                                                        |
| ---------------------------------------- | ------------------------------------------------------------ |
| Sign-in                                  | `apk/login/` and `verify-otp/` [2]                           |
| Tanks; live tank; history                | Same reads as the account holder [4]                         |
| Start pump, stop pump (internet)         | `POST /devices/{rx}/commands`, `GET /commands/{cmdId}` [5]   |
| Alerts                                   | `GET /alerts` [4]. Acknowledge is shown (see the note below) |
| Home (the account's own page, read only) | `GET /customers/me` [7]                                      |
| Nearby: Receiver pump START/STOP         | `POST /devices/{rx}/ble-command` (cmd 1, 2) [6]              |

No call changes sites, devices, settings, family or ownership. The server must answer `403` for those.

### Dealer, executive, dealer executive (`dealer`, `executive`, `dealer_executive`), AQUA Staff

Tabs: Customers, Alerts, Nearby, Account. The Staff app first checks the Softland license (section 8), then signs in as below.

| Tab or screen                                  | Calls                                                                                                                           |
| ---------------------------------------------- | ------------------------------------------------------------------------------------------------------------------------------- |
| License, before sign-in                        | Softland `ProductAuthentication`, `DeviceRegistration`, `CheckDeviceStatus` [8]; company registration `ProductRegistration` [8] |
| Sign-in                                        | `apk/login/` [2]. Staff get tokens with no OTP; the app shows the OTP screen only if a staff response asks for one              |
| Customers list                                 | `GET /customers` [7]                                                                                                            |
| Customer page (contact, sites, family)         | `GET /customers/{id}` [7]                                                                                                       |
| Open live tank; live tank; history             | `GET /sites/{id}/level`, `GET /devices/{uid}`, `GET /devices/{tx}/levels` [4]                                                   |
| Start pump, stop pump (internet)               | `POST /devices/{rx}/commands`, `GET /commands/{cmdId}` [5]                                                                      |
| Add or edit a site, tank details               | `POST /customers/{id}/sites`; `PATCH /sites/{siteId}` [7]                                                                       |
| Assign, replace, share, remove a device        | `POST apk/check-device-serial/` [3] (then Bluetooth step); `POST`, `PUT`, `DELETE` on `/sites/{id}/devices` [7]                 |
| Pump and alarm settings                        | `PUT /sites/{siteId}/settings` [7]                                                                                              |
| Family members                                 | `POST /customers/{id}/users`; `DELETE /customers/{id}/users/{userId}` [7]                                                       |
| Alerts                                         | `GET /alerts`; `POST /alerts/{id}/ack` [4]                                                                                      |
| Nearby: Receiver pump START/STOP and pump mode | `POST /devices/{rx}/ble-command` (cmd 1, 2, 3) [6]                                                                              |
| Account: log out                               | `apk/logout/` [2]                                                                                                               |

Staff do not transfer ownership (`canTransferOwnership` is for the account holder only).

### Production, AQUA Staff

Tabs: Register, Nearby, Account. The Register tab has Give Life To Device, Reset Device, Replace device and Completed devices.

| Tab or screen                          | Calls                                                                                                               |
| -------------------------------------- | ------------------------------------------------------------------------------------------------------------------- |
| License, sign-in                       | As for the other staff roles [8], [2]                                                                               |
| Give Life To Device: types             | `GET apk/device-types/` [3]                                                                                         |
| Give Life: check the held device       | `POST apk/device-details/` [3] (route on the server; not yet verified against the app)                              |
| Give Life: new number                  | `POST apk/create-device/` [3]; or `POST apk/recreate-device/` after a change is confirmed [3] (route on the server) |
| Reset Device                           | `POST apk/device-details/` [3] (route on the server); `POST apk/reset-device/` [3] (route on the server)            |
| Replace device                         | `POST apk/device-details/` [3] (route on the server); `POST apk/replace-device/` [3] (route on the server)          |
| Give Life: report the result           | `POST apk/device-registration-status/` [3] (route on the server; not yet verified against the app)                  |
| Completed devices, print label, export | No server call. Stored and printed on the phone                                                                     |
| Nearby                                 | Bluetooth scan only. Production cannot open a Receiver, so no `ble-command`                                         |
| Account: log out                       | `apk/logout/` [2]                                                                                                   |

Production has no route to customers, sites, tanks, alerts or pump control.

### Not in the apps

`superadmin`, `technician`: no call from either app. The server must refuse them at sign-in.

### Points to check
- **Server routes the apps do not call.** `apk/map-device/`, `apk/dashboard/`, `apk/create-tank/`, `apk/tank-device-config/`, `apk/gateway-command/`, `apk/transfer-ownership/` and `apk/device-delete/` exist on the server (`apps/apk/urls.py`) but no app calls them. The apps use the `/api/v1` equivalents (sections 4, 7). `device-delete/` (by `sl_no`, refused for an assigned or tank-linked device) is the server's way to remove a device without a failed registration; the app does not use it. Decide whether to retire these routes on the server.

- **Alerts acknowledge** has no role check in the app. A family member can acknowledge alerts, but the permission table in section 7 gives them no writes. Decide whether family members may acknowledge. If not, the app must hide the button and the server must answer `403`.
- **Production device calls** marked *not yet verified* are live on the server, but the app has not been tested against them. The server has the routes (`apps/apk/urls.py`). Until verified, the Bluetooth steps of these flows run with demo data only.
- **Check-device-serial** is called only from the customer page's assign and replace flows, not from production.
