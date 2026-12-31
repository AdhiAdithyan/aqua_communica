# AQUA COMMUNICA: server API used by the app

This document lists every server endpoint the app calls, as the Dart code in
this repository calls it. It was written from the code. Where a value is not
in the code, the text says "not in code".

Server placeholder: `https://<server>`. Every path below is relative to that
origin.

## 1. Base URLs and configuration

| Setting | Default in code | Used for |
| --- | --- | --- |
| `API_ORIGIN` (`--dart-define`) | `https://aqua.example.in` (placeholder; a release build fails without it) | Origin of every request |
| `DATA_API_PATH` | `/api/v1` | Data API: sites, levels, devices, alerts, commands, customers |
| `apkPrefix` (fixed) | `/AQUACOMMUNICA/apk` | Sign-in, registration, device production |
| `refreshPath` (fixed) | `/AQUACOMMUNICA/web/core/token/refresh/` | Token refresh |
| `USE_FAKE_DATA` | Defaults to the value of `USE_FAKE_AUTH` (off in a normal build) | Offline demo data; no request is sent |

Connection timeouts: connect 15 s, receive 20 s (`lib/core/api_client.dart`).

Every request except the ones marked "no token" carries
`Authorization: Bearer <access token>`. The access token comes from secure
storage. The "no token" requests are sign-in, OTP, account creation and the
token refresh.

Request bodies are JSON (`Content-Type: application/json`). Responses are
read as JSON. Some responses are wrapped in an envelope with a `data` key, and
some are not; the code accepts both as noted per endpoint.

## 2. Error handling in the app

All HTTP failures become one error type, `ApiError`
(`lib/core/api_error.dart`). It is built from the response body in this order:

1. `{"error": {"code": "...", "message": "..."}}`: the code is looked up in the
   text map below, otherwise the message is shown.
2. A body with `message` or `detail`, and optionally `code`, `errors` or
   `data` (field lists): the code is looked up in the text map, otherwise the
   message is shown.
3. A body that is a map of field names to lists (the staff customers API
   style): the first field error is shown.
4. Anything else: a fixed text for timeouts ("The server did not answer in
   time"), no connection, a bad certificate, or "Request failed (<status>)".

A 2xx reply that is not the expected shape raises `ApiError` with the text
"Server returned a bad response." (or "The server sent an unexpected reply."
on the sign-in and device paths). The app does not crash on a captive portal
page.

### Codes with a fixed text (`_codeTexts`, `lib/core/api_error.dart`)

These codes are shown with the text below instead of the server message.

| Code | Shown to the user (summary) |
| --- | --- |
| `receiver_offline` | The Receiver is not connected to the server; use Bluetooth next to it |
| `pump_command_not_sent` | The command could not be sent; try again |
| `pump_control_disabled` | Pump control over the internet is not available yet |
| `profile_transmitter_mismatch` | The Receiver follows another transmitter; check its profile |
| `pump_limit_out_of_range` | Change the run limit in the site settings first |
| `ble_signing_disabled` | Bluetooth control is not available on this server yet |
| `receiver_not_on_site` | The Receiver is not on the user's sites |
| `secret_unreadable` | The record of the device cannot be read; contact support |
| `device_not_cleared` | Clear the unit over Bluetooth first, or confirm it is dead or lost. Nothing was changed |
| `bluetooth_names_used_up` | No Bluetooth names are left for this device type. Nothing was issued |
| `old_unit_not_cleared` | The old unit still holds its number; clear it or confirm it is out of service. Nothing was changed |
| `pump_running` | The pump is running or still stopping; wait, then try again |
| `already_reissued` | The unit already has a new number; start Give Life again without the old number |
| `device_in_use` | A registered or assigned device cannot be deleted. Nothing was changed |
| `device_type_mismatch` | The serial number belongs to another device type |
| `number_allocation_failed` | No device number could be given; try again |
| `reissue_open` | A new number is already being set up for this device |
| `transmitter_needs_new_number` | The transmitter has already sent readings; give the new unit a new number and replace the transmitter |

### Codes the app reads on purpose

| Code | Where | Meaning in the app |
| --- | --- | --- |
| `session_active` (409) | `apk/login/` | The account is signed in elsewhere. The app asks, then repeats the login with `force: true` |
| `wrong_app` (403) | Raised by the app (`lib/data/providers.dart`), not sent by the server | The account belongs to the other app |
| `device_not_found` (404) | `apk/device-details/` | Shown as "No device is registered with this serial number" |
| `device_reset` (404) | `apk/device-details/`, `apk/device-registration-status/` | The number was reset and cannot be used again |
| `already_registered` (409 per the code comment; a 200 with `already_registered: true` is also accepted) | `apk/device-registration-status/` | A repeat success report; treated as done |
| `token_not_valid` (401, or 400/403 naming it) | Token refresh | The session is ended at once (see section 9) |
| `old_unit_not_cleared` (409) | `apk/replace-device/` | Named in the interface comment; the app shows the text above |

The app treats a `409` without a code as "session active" only on sign-in
(`ApiError.isSessionActive`, read by the login screen). On other calls the
server message is shown.

## 3. Sign-in and account

### 3.1 `POST /AQUACOMMUNICA/apk/login/`

No token. Used by the customer app (email only) and the staff app (email and
password).

Request body:

| Field | Value |
| --- | --- |
| `email` | Email, trimmed |
| `password` | Only when a password was given (staff). Left out otherwise |
| `uid` | Per-install UUID v4, created once and kept in secure storage |
| `force` | `true` only on the second try after `session_active` |

Response read by the app:

- When `data.tokens` is present, the user is signed in. `data.tokens.access`
  and `data.tokens.refresh` are saved, and `data.user` is parsed.
- Otherwise an OTP was emailed. The role is read from `data.role` or
  `data.user.role` (used to turn away an account of the other app before the
  code is entered). Unknown roles are ignored.

Codes: `session_active` (409) as described above.

### 3.2 `POST /AQUACOMMUNICA/apk/login/verify-otp/`

No token. Customers only (parent_user and child_user), after section 3.1
returns an OTP step.

Request body: `email` (trimmed), `otp` (the code from the email; the app
accepts any text, the server checks it).

Response: `data.user` and `data.tokens` (same shape as section 3.1). A reply
without `data` raises "The server sent no session."

### 3.3 `POST /AQUACOMMUNICA/apk/create-parent-user/`

No token. Creates a customer account (parent_user) without signing in.

Request body (from `CustomerRegistration.toJson`):

| Field | Notes |
| --- | --- |
| `first_name`, `last_name` | As entered |
| `email` | Trimmed and lower-cased |
| `state`, `district`, `pincode`, `address`, `phone_number` | As entered |
| `gst_number` | Sent only when not empty |
| `password`, `confirm_password` | Sent only when a password is given |
| `client_type` | `"direct"`, sent only together with a password |

Response: `data.user.email` is read and shown as the sign-in email. If it is
missing, the email that was sent is used.

### 3.4 `POST /AQUACOMMUNICA/apk/logout/`

Token required. Body: `{"refresh": "<refresh token>"}`. The app clears its
local tokens and user record whether or not the call succeeds. If the access
token was refreshed during the call, the logout is sent again with the rotated
refresh token. The response body is not read.

### 3.5 `POST /AQUACOMMUNICA/web/core/token/refresh/` (token refresh)

No token. Called by the app's auth interceptor on a `401` from any request.

Request body: `{"refresh": "<refresh token>"}`.

Response: the access token is read from `data.tokens.access`, or
`tokens.access`, or `access` at the top level (the code tries each place in
turn). The new refresh token, when present, is saved. The project notes say
the server rotates refresh tokens (`ROTATE_REFRESH_TOKENS=True`); the app code
does not set this. When the reply has no refresh token, the stored one is kept.

Outcomes (`lib/core/api_client.dart`):

- Token returned: saved, and the failed request is sent once more with the new
  token. The same `Idempotency-Key` header is reused.
- Server refuses the token (JSON `401`, or `400`/`403` whose JSON names
  `token_not_valid` or the `refresh` field): the session is cleared.
- The refresh token's own `exp` (read from the JWT) has passed: the session is
  cleared without a call.
- No answer, timeout, bad certificate, captive portal, 404, 407, 408, 429, 5xx,
  or JSON without a token: the session is kept, the request fails, and the next
  request tries the refresh again.

Only one refresh runs at a time; other `401` responses wait for it.

### 3.6 `GET /AQUACOMMUNICA/apk/device-types/`

Token sent (the default for every request that is not marked no-token). Response:
`data` is a list. Each item gives `device_type`, `label` and `default_bt_name`.
Items without a type or a Bluetooth name are dropped. An empty list raises
"The server sent no device types."

The app's own label is used when the type is known (`deviceTypes` in
`lib/data/auth_repository.dart`). `repeater_l1` and `repeater_l2` are app-only
names; the server type is `repeater`.

## 4. Device production (production role)

All calls below use `apkPrefix`. Every `date_time` field is the current UTC
time in the form `YYYY-MM-DDTHH:MM:SSZ` (whole seconds).

Device types are sent as the server type: `repeater_l1` and `repeater_l2` are
sent as `repeater` (`serverDeviceType`).

### 4.1 `POST /AQUACOMMUNICA/apk/create-device/`

Creates a new device number. Every successful call uses up one number, so the
app never repeats it on its own.

Request body: `device_type`, `date_time`.

Response: `data` is read by `CreatedDevice.fromJson`. Required, non-empty
strings: `device_type`, `sl_no`, `uid`, `secret_code`, `bt_name`. Also read:
`id`, `validity_from`, `validity_to`, `licence_check_enable` (`true`/`false` or
`0`/`1`), `uuid`, `enc_uid`, `proof`, `lic_start`, `lic_end`, `replaces`,
`configurable`. A reply with `configurable: false` is refused with "This
device was made before secret codes."

No `Idempotency-Key` is sent. The app does not retry this call on its own
(it is a POST without the header).

### 4.2 `POST /AQUACOMMUNICA/apk/recreate-device/`

Used when the device already holds details and the user confirms a new number.
The app calls this path when `previous` or `previousSerial` is given.

Request body: `device_type`, `date_time`, `previous: {"sl_no": "<serial>"}`,
and `cleared: true` when the details of the unit were read and cleared first.
Response: same as 4.1. Refused for a replaced device.

### 4.3 `POST /AQUACOMMUNICA/apk/device-details/`

Request body: `{"sl_no": "<serial>"}`.

Response (`data`): the identity fields of 4.1 (when `configurable` is not
false), plus:

| Field | Use |
| --- | --- |
| `bt_address` | Current Bluetooth address, trimmed |
| `configurable` | `false` for a device made before secret codes |
| `configure_message` | Text shown when not configurable |
| `assigned` | Device is assigned to a site |
| `tank_linked` | Device is linked to a tank |
| `can_reset`, `can_recreate`, `can_replace` | `false` only when stated |
| `recreate_problem` | Reason a new number cannot be made. Values the app names: `device_assigned` (belongs to a customer or dealer) and `device_on_tank` (linked to a tank); any other text is shown as the reason |
| `can_release` | Device can be released (customer or dealer device) |
| `cleared` | Server has the device as cleared |
| `unit_holds_number` | A unit still holds this number |

Errors: `device_not_found` (404) and `device_reset` (404), both replaced by
app texts (section 2).

### 4.4 `POST /AQUACOMMUNICA/apk/reset-device/`

Clears a device so it becomes unregistered. Safe to repeat.

Request body: `date_time`, `device: {"sl_no": "<serial>"}`, `device_type`, and
either `old_unit: "released"` (dead or lost) or `cleared: true`.

Response body is not read; an empty 2xx is success.

### 4.5 `POST /AQUACOMMUNICA/apk/replace-device/`

Tells the server that the device at a Bluetooth address now holds a new
identity.

Request body: `date_time`, `device: {"sl_no": "<new serial>"}`, `device_type`,
`bt_address`, and `old_unit` (`"cleared"` or `"released"`, optional in the
body but the app always sends one from the screen).

Response body is not read; an empty 2xx is success. The server refuses with
`old_unit_not_cleared` (409) while the old unit still holds its number.

### 4.6 `POST /AQUACOMMUNICA/apk/release-device/`

Releases a customer or dealer device so it can be reset.

Request body: `date_time`, `device: {"sl_no": "<serial>"}`, `device_type`, and
either `old_unit: "released"` (dead or lost) or `cleared: <bool>`.
Response body is not read.

### 4.7 `POST /AQUACOMMUNICA/apk/device-registration-status/`

Reports the result of giving a device its details.

Request body: `serial_number`, `registration_status` (`"success"` or
`"fail"`), `device_type`, `email`.

Response: `replaces` (old serial when the owner and tanks moved to this device)
is read from the top level or from `data`. `already_registered: true` (top
level or in `data`) marks a repeated report.

Handling of errors:

- success + `already_registered`: treated as done.
- fail + 404: treated as a repeat (the server already deleted the row).
- success + 404 `device_reset`: the number was reset; the app stops and does
  not keep the report.

### 4.8 `POST /AQUACOMMUNICA/apk/check-device-serial/` (staff, device mapping)

Used by the staff app when a device is added to a site
(`lib/data/customers.dart`, `checkDevice`). It is a production-prefix path,
not a data API path.

Request body: `{"serial_number": "<serial>"}`.

Response: `data` with `serial_number`, `encrypted_uuid` (required, passed on
and never read), `device_type`, `bt_name`. Missing `serial_number` or
`encrypted_uuid` raises "The server sent no device details. Try again later."

Status codes (from the code comment): 409 when the device is already mapped to
a site, 404 when it is not registered. The app shows the server message for
both.

## 5. Data API (`DATA_API_PATH`, default `/api/v1`)

These are the calls of spec v1.1 section 12 as the app uses them.

### 5.1 `GET /api/v1/sites`

Response: a list, or an object with `items`. Each site: `siteId` (required),
`name`, `location`, `devices` (list of `uid`, `cls`, `type`, `name`), `tank`
(see the TankInfo fields in STAFF_CUSTOMERS_API.md, section 3).

### 5.2 `GET /api/v1/sites/{siteId}/level`

Response: `tx`, `lvl` (percent), `flow`, `patFault`, `lowAlarm`, `fullFlow`,
`batt`, `battMv`, `at` (time of the reading), `ageS` (age in seconds), `state`
(defaults to `UNKNOWN`), `pump` (`phase`: `IDLE`, `RUNNING` or `STOPPING`;
`leftS`: seconds left in a run). Polled every 30 s after each answer; a failed
poll keeps the last data.

### 5.3 `GET /api/v1/devices/{uid}`

Response: `uid`, `cls`, `fw`, `online`, `lastSeen`, `reporting` (`false` for a
device the server gets no data from, such as a Receiver), `warningText`.

### 5.4 `GET /api/v1/devices/{txUid}/levels`

Query: `from` and `to` (UTC ISO 8601 times), `bucket`.

Buckets used by the app: `5m` for the last 24 hours, `1h` for 7 days and for
30 days. The app asks in pieces of at most 7 days (`historyMaxCall`); the code
comment says the server answers at most 8 days per call.

Response: a list, or `items`. Each point: `t` (time, required), `lvl`, `flow`.
Points without a usable time are dropped.

### 5.5 `GET /api/v1/alerts`

Response: a list, or `items`. Each alert: `id`, `type`, `severity`
(`critical`, `warning`, otherwise info), `siteId`, `uid`, `state` (`ACTIVE`
means active), `raisedAt` (required), `clearedAt`, `detail`, `ackBy`, `ackAt`,
`note`. Polled every 30 s.

### 5.6 `POST /api/v1/alerts/{id}/ack`

Body: `{"note": "<text>"}`, the `note` key only when the note is not empty.
The response body is not read.

### 5.7 `POST /api/v1/devices/{rxUid}/commands`

Starts a pump command. Sent with header `Idempotency-Key: <UUID>` (one per
button press, reused on a retry of the same command).

Request body: `{"cmd": "PUMP_START" | "PUMP_STOP", "args": {}}`.

Response: `cmdId` is required (a missing or empty value raises "Server returned
no command id."). The status is 202 per the code comment.

Errors the app handles (`lib/data/pump_controller.dart`):

- A 4xx other than 408 and 429 means the command did not start; the next
  press uses a new key.
- A 503 without `pump_control_disabled` is shown as "The command could not be
  sent. Try again." and keeps the key, so the next press repeats the same
  command.
- `pump_control_disabled`: no retry (see section 10).
- `receiver_offline`, `pump_command_not_sent`: fixed texts in section 2.

### 5.8 `GET /api/v1/commands/{cmdId}`

Polled every 2 s until the deadline of 70 seconds from the first press.

Response: `cmdId`, `state` (`DONE` = done, `EXPIRED` = expired, anything else
= still sent), `res` (result code; 0 means success), `code`, `leftS`.

A `DONE` or `EXPIRED` state ends the poll. An expired command counts as result
11, and so does a `DONE` without `res`. A poll that fails on the way (network,
5xx) does not fail an accepted command; the app keeps asking. Only `401` and
`403` stop the poll.

### 5.9 `GET /api/v1/customers/me`

Response: a customer object (`id`, `name`, `email`, `phone`, `address`,
`sites`, `users`). Full field list in STAFF_CUSTOMERS_API.md, section 2.
Used by the Home tab of a customer.

## 6. Bluetooth signing endpoints

The app holds no key. For every Bluetooth command the server signs the
frame, using the Receiver's challenge. The app writes the returned frame to the
Receiver unchanged. Each of the three calls below sends
`Idempotency-Key` (one UUID per attempt; a retry of the same attempt reuses it,
a new challenge gets a new key).

Each call is preceded by a read of the Receiver's STATUS (which gives the
Receiver UID and the challenge).

### 6.1 `POST /api/v1/devices/{rxUid}/ble-command`

Used for pump start and stop (`RxCmd.pumpStart` 0x01, `pumpStop` 0x02),
Receiver CONFIG (0x03, `rxCmdConfig`), and Receiver restart (0x30,
`RxCmd.restart`).

Request body:

| Field | Value |
| --- | --- |
| `cmd` | Command number (integer) |
| `arg1`, `arg2` | Integers; 0 by default |
| `challenge` | Challenge bytes as lower-case hex |

Response: `frame`, a hex string that must decode to exactly 32 bytes (64 hex
characters). Anything else raises "Server returned a bad frame."

Codes: `receiver_offline`, `receiver_not_on_site`, `ble_signing_disabled`
(fixed texts in section 2). `ble_signing_disabled` is not retried.

### 6.2 `POST /api/v1/devices/{rxUid}/ble-profile`

Writes the site's saved run limit into the Receiver's profile (AQRP frame).

Request body: `profile` (hex of the Receiver's profile bytes from offset 2,
with the run limit changed when given), `challenge` (hex string).

Response: `frame` (hex, must decode to exactly 64 bytes) and `autoStopMin`
(an integer; the run limit the server applied). A missing or non-integer
`autoStopMin` raises "Server returned a bad frame."

Codes: `profile_transmitter_mismatch`, `pump_limit_out_of_range`,
`receiver_not_on_site` (fixed texts). The app retries the signing once when
the Receiver answers BAD_AUTH or BAD_CHALLENGE (4 or 5).

### 6.3 `POST /api/v1/devices/{rxUid}/ble-wifi`

Sends the Wi-Fi settings to the Receiver as a signed, encrypted AQRW frame.

Request body:

| Field | Value |
| --- | --- |
| `challenge` | Challenge bytes as lower-case hex |
| `ssid`, `password` | Wi-Fi name and password (the server does not store or log the password, per the code comment) |
| `ip`, `mask`, `router`, `peerIp` | Addresses (text) |
| `port` | Integer |

Response: `frame` (hex, must decode to exactly 178 bytes, 356 hex characters)
and `peerUid` (the Gateway UID the server used as the other end; a string).
Anything else raises "Server returned a bad frame."

The Receiver's result code 11 means refused; 0 means saved (texts in
`lib/ble/wifi_setup.dart`).

## 7. Retries (`lib/core/api_client.dart`, `RetryInterceptor`)

The retry rule runs for every request on the shared client.

A request is retried when all of these are true:

1. The failure is transient: no connection, a timeout, a socket error that
   dio did not classify, or HTTP `502`, `503` or `504`. A `503` or `502` whose
   code is `pump_control_disabled` or `ble_signing_disabled` is not retried.
2. The request is safe: method `GET` or `HEAD`, or the request has an
   `Idempotency-Key` header (the server runs it once).
3. The token refresh did not fail with no answer (a retry would refresh again).

Delays: 1 second, then 3 seconds. That is two retries at most.

Not retried: POST requests without an `Idempotency-Key` (for example
`apk/create-device/`, `apk/login/`, `apk/logout/`). These are sent once.

## 8. Requests and their keys (summary)

| Call | Method and path | Idempotency-Key | Retried by the app |
| --- | --- | --- | --- |
| Sign in | POST `apk/login/` | No | No (POST) |
| OTP | POST `apk/login/verify-otp/` | No | No |
| Create customer | POST `apk/create-parent-user/` | No | No |
| Sign out | POST `apk/logout/` | No | No |
| Token refresh | POST `web/core/token/refresh/` | No | Not retried; sent once per 401 |
| Device types | GET `apk/device-types/` | Not needed | Yes (GET) |
| Create device | POST `apk/create-device/` | No | No |
| Recreate device | POST `apk/recreate-device/` | No | No |
| Device details | POST `apk/device-details/` | No | No |
| Reset device | POST `apk/reset-device/` | No | No |
| Replace device | POST `apk/replace-device/` | No | No |
| Release device | POST `apk/release-device/` | No | No |
| Registration report | POST `apk/device-registration-status/` | No | No |
| Check serial | POST `apk/check-device-serial/` | No | No |
| Sites, level, device, history, alerts | GET `/api/v1/...` | Not needed | Yes (GET) |
| Ack alert | POST `/api/v1/alerts/{id}/ack` | No | No |
| Pump command | POST `/api/v1/devices/{rxUid}/commands` | Yes | Yes |
| Command status | GET `/api/v1/commands/{cmdId}` | Not needed | Yes (GET) |
| Signed Bluetooth frames | POST `/api/v1/devices/{rxUid}/ble-command`, `ble-profile`, `ble-wifi` | Yes | Yes |
| Staff customer calls | See STAFF_CUSTOMERS_API.md | Transfer calls only | GET calls only |

## 9. Session rules

- Tokens are stored in secure storage. The access token goes in the
  `Authorization` header. The refresh token is replaced on every refresh.
- A session is ended only when the server refuses the refresh token, or the
  refresh token has expired by its own `exp` claim. Other failures keep the
  session (section 3.5).
- Sign-out (`apk/logout/`) clears local tokens even when the call fails.

## 10. Calls not made by the app

- `apk/register-device`: not in code. The app does not call it.
- The licence server (staff app): not part of this API. It is called by the
  `sil_license` package in `packages/sil_license`, with its own endpoints.
- Server routes the app calls for the first time are listed in
  STAFF_CUSTOMERS_API.md.

## 11. Facts not verified

- Whether the server answers the `ble-*` calls with a 200 or a 201 status: not
  in code (the app accepts any 2xx).
- The exact server response of `apk/logout/`, `apk/reset-device/`,
  `apk/replace-device/` and `apk/release-device/`: the app does not read the
  body.
- The meaning of `bucket` values other than `5m` and `1h`: not in code.
- The full list of `device_type` values the server knows: not in code (the app
  reads `apk/device-types/` at run time).
