# Staff and customer account API (as the app calls it)

This document lists every call the app makes for customers, sites and devices.
It covers the staff app (dealer, dealer_executive, executive) and the
customer's own Home tab (parent_user). It was written from
`lib/data/customers.dart` (`HttpStaffApi`, the models and the request bodies),
`lib/ble/device_mapping.dart`, `lib/features/customers/site_config_screen.dart`,
and the transfer screens in `lib/features/auth/`.

Server placeholder: `https://<server>`. Paths are relative to that origin.
The data path prefix is `DATA_API_PATH` (default `/api/v1`). The sign-in and
device-production prefix is `/AQUACOMMUNICA/apk`. Calls that use it are marked.

Shared rules for all calls in this document:

- Every call sends `Authorization: Bearer <access token>` (see API.md, section 1).
- Errors follow the rules in API.md, section 2. The staff calls also accept the
  DRF style of error body: top-level field lists such as
  `{"email": ["..."]}`, which the app shows as the first field error.
- A reply that does not match the expected shape raises "Unexpected reply from
  server." (`HttpStaffApi._call`).
- `Idempotency-Key` is sent only on the two transfer-ownership calls.
- The app retries GET calls on a weak connection, and no other call (see API.md,
  section 7).
- Customer IDs and site IDs go into URLs through `Uri.encodeComponent`.

## 1. Call list

| # | Method and path | Purpose | Idempotency-Key |
| --- | --- | --- | --- |
| 1 | GET `/api/v1/customers` | Customers allocated to the caller | No |
| 2 | GET `/api/v1/customers/{id}` | One customer | No |
| 3 | GET `/api/v1/customers/me` | The caller's own account (Home tab) | No |
| 4 | POST `/api/v1/customers/{id}/sites` | Add a site | No |
| 5 | PATCH `/api/v1/sites/{siteId}` | Rename or edit a site and its tank | No |
| 6 | POST `/AQUACOMMUNICA/apk/check-device-serial/` | Check a device serial before it is added | No |
| 7 | POST `/api/v1/sites/{siteId}/devices` | Assign a registered device (by serial) to a site | No |
| 8 | PUT `/api/v1/sites/{siteId}/devices/{uid}` | Replace a device on a site and on the sites that share it | No |
| 9 | POST `/api/v1/sites/{siteId}/devices` | Use a Gateway or repeater of another site | No |
| 10 | DELETE `/api/v1/sites/{siteId}/devices/{uid}` | Take a device off one site | No |
| 11 | PUT `/api/v1/sites/{siteId}/settings` | Save the site settings | No |
| 12 | POST `/api/v1/customers/{id}/users` | Add a family member (child_user) | No |
| 13 | DELETE `/api/v1/customers/{id}/users/{userId}` | Remove a family member | No |
| 14 | POST `/api/v1/customers/{id}/transfer-ownership/request` | Transfer step 1: send the code | Yes |
| 15 | POST `/api/v1/customers/{id}/transfer-ownership/confirm` | Transfer step 2: confirm with the code | Yes |

Calls 7 and 9 use the same path with different bodies. Call 8 uses PUT on the
device path.

## 2. Reads

### 2.1 GET `/api/v1/customers`

Response: a list of customers, or an object with `items`. Each item is read by
`Customer.fromJson`. Sites that fail to parse are left out of the customer (see
the site rules in section 3.1), so one bad site does not hide the others.

### 2.2 GET `/api/v1/customers/{id}`

Response: one customer, same shape as 2.1.

The device-assignment flow calls this again after a failed save to check
whether the change was saved (section 5.4).

### 2.3 GET `/api/v1/customers/me`

Response: the caller's own account. For a family member (child_user), the
account they belong to. Same shape as 2.1. Used by the Home tab of a customer.

## 3. Models read from the server

### 3.1 Customer (`Customer.fromJson`)

| Field | Read as | Notes |
| --- | --- | --- |
| `id` | string | Used in URLs |
| `name`, `email` | string | Missing values become "" |
| `phone`, `address` | string or null | |
| `sites` | list of CustomerSite | Each site that fails to parse is dropped |
| `users` | list of CustomerUser | Family members |

### 3.2 CustomerSite (`CustomerSite.fromJson`)

| Field | Read as | Notes |
| --- | --- | --- |
| `siteId` | required | Missing or empty raises "Site in the server reply has no siteId." |
| `name` | string | Missing becomes "" |
| `location` | string or null | |
| `devices` | list of SiteDevice | |
| `settings` | SiteSettings | Required: a missing one raises an error |
| `tank` | TankInfo | Missing gives an empty tank |
| `active` | bool | Read as `active != false`. When `false`, the site was switched off on the server's website |

A site needs one TX and one RX to work (`requiredClasses`); a Gateway is
optional.

### 3.3 SiteDevice (`SiteDevice.fromJson`)

| Field | Read as | Notes |
| --- | --- | --- |
| `uid` | required | Used in URLs; missing raises "Device in the server reply has no uid." |
| `cls` | string | `TX`, `RX`, `GW` or `FR` |
| `type` | string or null | |
| `name` | string or null | The serial number of the device (`hasSerial` compares it) |

Classes shared between sites: `GW` and `FR` only (`shareableClasses`). A TX and
an RX belong to one tank.

### 3.4 SiteSettings (`SiteSettings.fromJson` and `toJson`)

| Field | Range | Notes |
| --- | --- | --- |
| `pumpMaxRunMin` | 5 to 60 minutes | Longest pump run per start |
| `lowAlarmPct` | 0, 25 or 50 | 0 means off |
| `offlineAlertMin` | 10 to 120 minutes | Delay before the no-data alert |

All three fields are required in a reply. A missing or non-whole value raises an
error, and so does a value outside these ranges (the reply is refused, not
defaulted). The request body is the same three fields.

### 3.5 TankInfo (`TankInfo.fromJson` and `toJson`)

| Field | Values |
| --- | --- |
| `type` | `overhead`, `underground`, `ground`, `other` |
| `typeName` | Text up to 40 characters; kept only when `type` is `other` |
| `heightCm` | 10 to 3000 |
| `widthCm` | 10 to 3000 (width of a rectangular or square tank; diameter of a cylinder) |
| `capacityL` | 1 to 1000000 |
| `sensorCount` | 1 to 4 |
| `material` | `plastic`, `concrete`, `aluminium`, `steel`, `fibreglass`, `brick`, `other` |
| `materialName` | Text up to 40 characters; kept only when `material` is `other` (required then) |
| `shape` | `cylindrical`, `rectangular`, `square`, `other` |

The app checks these values before it sends them (`TankInfo.validate`). The
server checks them too (the request is refused with the server's message). The
request body always contains every key, using `null` for unset values.

### 3.6 CustomerUser (`CustomerUser.fromJson`)

| Field | Read as |
| --- | --- |
| `id` | integer (required) |
| `email`, `name` | strings (`name` is a single field, not first and last) |
| `role` | `parent_user` (account holder) or `child_user` (family member) |

### 3.7 TransferRequest (`TransferRequest.fromJson`)

| Field | Read as | Notes |
| --- | --- | --- |
| `transfer_id` | integer (required) | Sent back on the confirm call |
| `otp_sent_to` | string | Masked email address; default "your email address" |
| `status` | `"completed"` or other | `completed` means an earlier confirm already went through |

### 3.8 FreeDevice (`lib/ble/device_mapping.dart`, from call 6)

| Field | Read as | Notes |
| --- | --- | --- |
| `serial_number` | required | |
| `encrypted_uuid` | required | Passed on, never read by the app |
| `device_type` | string or null | Registered type |
| `bt_name` | string or null | Bluetooth name the unit shows (used to find it) |

## 4. Writes

### 4.1 POST `/api/v1/customers/{id}/sites` (add a site)

Body: `name`, `location` (only when given), `tank` (the TankInfo JSON). The
server requires the tank on a new site. Response: CustomerSite.

### 4.2 PATCH `/api/v1/sites/{siteId}` (edit a site)

Body: `name`, `location` (may be `null`), `tank` (TankInfo JSON). Response:
CustomerSite.

### 4.3 PUT `/api/v1/sites/{siteId}/settings` (save settings)

Body: `pumpMaxRunMin`, `lowAlarmPct`, `offlineAlertMin`. Response: the saved
SiteSettings, read and validated (section 3.4).

### 4.4 POST `/api/v1/customers/{id}/users` (add family member)

Body: `email`, `first_name`, `last_name` (empty string when not given).
Response: CustomerUser. The server emails the new member their login email and
a password (per the code comment on `StaffApi.addUser`).

### 4.5 DELETE `/api/v1/customers/{id}/users/{userId}` (remove family member)

No body. The response body is not read.

## 5. Devices on a site

### 5.1 Check a serial: POST `/AQUACOMMUNICA/apk/check-device-serial/`

This call uses the device prefix, not the data path.

Body: `{"serial_number": "<serial>"}`. Response: `data` read as FreeDevice
(section 3.8).

Status codes from the code comment: 409 when the device is already mapped to a
customer, 404 when it is not registered. The app shows the server message for
both. The screen also checks the device type against the type the user chose
(repeater FR#1 and FR#2 both count as `repeater`).

### 5.2 Assign a registered device: POST `/api/v1/sites/{siteId}/devices`

Body: `serial_number`, `device_type` (the app's type, such as `transmitter`,
`receiver`, `gateway`, `repeater`, `repeater_l1`, `repeater_l2`). Response:
SiteDevice.

The app blocks a TX, GW or RX when the site already has one of that class
("This site already has a TX. Remove it first."). This check is done in the app
before the call.

### 5.3 Replace a device: PUT `/api/v1/sites/{siteId}/devices/{uid}`

`{uid}` is the UID of the old device on this site. Body: `serial_number`
(the new one), `device_type`, `old_unit` (`cleared` when the old unit answered
the Bluetooth clear, or `released` when it is dead or lost). Response:
SiteDevice.

The server applies the replacement on this site and on every other site of the
customer that shares the old UID, all or nothing: when the new device is not
available, the old one stays (per the code comment).

### 5.4 Share a Gateway or repeater: POST `/api/v1/sites/{siteId}/devices`

Same path as 5.2 with body `{"uid": "<uid>"}`. Response: SiteDevice. Only GW and
FR devices of the same customer can be shared; a site takes one Gateway
(`shareableFor`).

### 5.5 Remove a device from one site: DELETE `/api/v1/sites/{siteId}/devices/{uid}`

No body. Other sites that share the device keep it.

### 5.6 The mapping flow the app runs

`DeviceMapping.run` (`lib/ble/device_mapping.dart`) with the screen in
`site_config_screen.dart`:

1. Screen checks (no server call): when adding, a site that already has a TX,
   GW or RX of that class is refused. When replacing, the screen asks how the
   old unit leaves (cleared or released) before anything else runs.
2. Check the serial: call 5.1. A registered type that differs from the chosen
   type stops the flow with "This serial number is registered as ...".
3. Device step: the phone finds the unit by its Bluetooth name (`bt_name`) and
   reads its serial. Only a unit whose name matches exactly is used. The step
   times out after 60 seconds ("The device did not confirm in time"). A
   confirmation is kept even when the timeout fires, so a retry only tells the
   server. A second device write is not started while one is still running.
4. Save: call 5.2 (new device on the site) or 5.3 (replacement).
5. If the save answers 404 or 409, or there was no answer (offline), the app asks
   the server (`customer(customerId)`, call 2.2) whether the site now lists the
   serial. If it does, the save counts as done. If not, the error is shown.

The Bluetooth step has three variants (`deviceLinkProvider`):
- Demo (`USE_FAKE_DATA` and `USE_FAKE_AUTH`): `DummyDeviceLink`. Serials that
  start with `FAR` are "not nearby", serials that start with `REFUSE` do not
  confirm. Nothing is sent to the server for the device.
- Real login with `BLE_CONFIG` on (default): `SiteDeviceLink`, the scan above.
- Real login with `BLE_CONFIG=false`: `UnavailableDeviceLink`. The step stops
  with "not available in this version of the app yet." No save is made.

## 6. Transfer of ownership

Only a parent_user (the account holder) can transfer all sites. The screen is
the Home tab with `RegisterScreen(transferFrom:)`. The server route exists; the
project notes say it has not yet been tested with the app.

### 6.1 Step 1: POST `/api/v1/customers/{id}/transfer-ownership/request`

`{id}` is the account being transferred from. The body is the new owner's
details (`CustomerRegistration.toJson`):

- `first_name`, `last_name`, `email` (trimmed and lower-cased), `state`,
  `district`, `phone_number`, `address`, `pincode`
- `gst_number` (only when not empty)
- No `password`, `confirm_password` or `client_type` key: the transfer screen
  has no password field ("the server emails one"), so the body carries none.

Header: `Idempotency-Key`. The key is reused when the same details are sent
again, so a lost reply does not send a second code. A changed set of details
gets a new key.

Response: TransferRequest (section 3.7). The server sends a 6-digit code by email
to the account holder. Nothing moves yet. When `status` is `completed`, the
transfer already went through, and the app closes the screen as done.

### 6.2 Step 2: POST `/api/v1/customers/{id}/transfer-ownership/confirm`

Body: `{"transfer_id": <integer>, "otp": "<6-digit code>"}`. The app checks
the code is exactly six digits before it sends (`^\d{6}$`).

Header: `Idempotency-Key`, a new key for each new request. It is reused when the
same code is sent again.

Response: the body is not read. On success the sites, devices and settings
move to the new owner, and the server emails the new owner their username and
password (per the code comment on `confirmTransfer`).

### 6.3 Resend a code

The "Send a new code" action calls step 1 again with the same owner details
and a new resend key. The app keeps the `transfer_id` from the new reply for
the confirm call, renews the confirm key, and shows "A new code was sent. The
earlier code no longer works." (screen text). If the reply says `completed`,
the screen closes as done.

### 6.4 Error codes handled in the transfer flow

The app does not read any transfer-specific code on the HTTP path. Errors show
the server message (API.md, section 2). The demo returns `invalid_otp` and
`transfer_not_pending` for wrong or used codes (`FakeStaffApi`); the real server
codes for those cases are not in code.

## 7. Error codes in the staff path

| Code or status | Call | Handling |
| --- | --- | --- |
| 403 | Any staff call | Not in code as a special case. The server refuses a customer that is not allocated to the caller (per the code comment on `StaffApi`). Shown as the server message |
| 404 | Call 5.1 | Not registered; server message shown |
| 409 | Call 5.1 | Already mapped; server message shown |
| 404 or 409 | Call 7 (save) in mapping | Checked against the site listing (section 5.6, step 5) |
| 401 | Any call | Token refresh (API.md, section 3.5) |
| 503 | Any call | Shown as the server message |

The codes `device_assigned`, `class_taken`, `invalid_otp` and
`transfer_not_pending` appear only in `FakeStaffApi` (the demo). The real server
codes for them are not in code. (`device_assigned` and `device_on_tank` do
appear in `device_activation.dart` as values of the server's
`recreate_problem` field, which is an apk field, not a staff call.)

## 8. Demo

With `USE_FAKE_DATA=true` (or `USE_FAKE_AUTH=true`), `FakeStaffApi` serves the
same shapes from memory. It has demo customers S1 to S3 that match the fake
data API. Serials that begin with `USED` answer as on another site (409), and
serials that begin with `NONE` are not registered (404). A site takes one TX,
one GW and one RX.

## 9. Facts not verified

- Whether the server returns the full customer or only the changed site on
  calls 4 and 5: not in code (the app parses the site returned).
- The response of calls 8, 10, 13 and 15: the app reads no body for 10, 13 and
  15; for 8 it parses a SiteDevice, so the server must return one.
- Whether `old_unit` on call 8 is required by the server when the device was
  never cleared: not in code.
- The server's handling of a transfer request with a password: not in code.
- The server's error codes for transfer and family calls: not in code (the
  demo codes in section 7 are not confirmed against the server).
- The route `customers/{id}/transfer-ownership` is documented as existing on
  the server but not yet tested with the app (project notes).
