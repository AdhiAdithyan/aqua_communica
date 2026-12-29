# Software Requirements Specification: AQUA COMMUNICA mobile app

|           |                                                                                                                                                                                                   |
| --------- | ------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| Product   | AQUA COMMUNICA mobile app: flavors "AQUA COMMUNICA" (customers) and "AQUA Staff" (staff)                                                                                                          |
| Platforms | Android and iOS (Flutter)                                                                                                                                                                         |
| Version   | 1.0.0 (`main`)                                                                                                                                                                                    |
| Date      | 14 Dec 2026                                                                                                                                                                                       |
| Related   | [API.md](API.md), [STAFF_CUSTOMERS_API.md](STAFF_CUSTOMERS_API.md), [FLOWCHARTS.md](FLOWCHARTS.md), [WIREFRAMES.md](WIREFRAMES.md), AQUA API specification v1.1, AQUA phone–device interface v0.9 |

## 1. Introduction

### 1.1 Purpose
This document states what the AQUA COMMUNICA mobile app must do. It is for developers, testers, the server team and the product owner.

### 1.2 Scope
AQUA COMMUNICA monitors water tanks and controls pumps. A Transmitter (TX) on the tank measures the level. Repeaters (FR) and a Gateway (GW) carry the data to the server. A Receiver (RX) next to the pump switches it.

The mobile app lets:
- customers see their tank levels, history and alerts, start and stop the pump, and manage their own sites and family members;
- dealers and executives set up and look after the customers allocated to them;
- production staff register new devices.

The app does not hold device keys. The server signs every Bluetooth command.

### 1.3 Definitions

| Term             | Meaning                                                                                                                                                 |
| ---------------- | ------------------------------------------------------------------------------------------------------------------------------------------------------- |
| Site             | One tank installation: a TX and an RX, with an optional Gateway and repeaters. Without a Gateway, the Receiver takes the TX directly and uploads itself |
| TX, FR, GW, RX   | Transmitter, repeater, gateway, Receiver                                                                                                                |
| AQRS, AQRC, AQRA | Receiver Bluetooth frames: status (32 B), command (32 B), result (12 B)                                                                                 |
| Challenge        | 8 bytes in AQRS that change after every command; a signed command is valid for one challenge                                                            |
| Flavor           | One of two app builds: `customer` or `staff`                                                                                                            |
| Fresh data       | A level report not older than 600 s and not in a no-data state                                                                                          |
| OTP              | One-time 4-digit code sent by email at sign-in                                                                                                          |

## 2. Overall description

### 2.1 Product perspective
The app is a client of the AQUA COMMUNICA server:
- Sign-in, token refresh and device registration use the live server's APK API.
- Tanks, alerts, pump commands and customer data use the spec v1.1 data API. Until the server provides it, the app serves the same data from built-in demo fakes.
- The app talks to Receivers directly over Bluetooth Low Energy for local pump control and pump mode settings.

### 2.2 User classes

| Role                         | App            | Summary                                                                   |
| ---------------------------- | -------------- | ------------------------------------------------------------------------- |
| parent_user (account holder) | AQUA COMMUNICA | Owns the account; full control of own sites, devices, settings and family |
| child_user (family member)   | AQUA COMMUNICA | Views the account; may start and stop the pump only                       |
| dealer                       | AQUA Staff     | Sets up and looks after allocated customers                               |
| executive                    | AQUA Staff     | Same as dealer                                                            |
| dealer_executive             | AQUA Staff     | Same as a dealer, for the dealer's customers in their district            |
| production                   | AQUA Staff     | Gives blank devices their identity                                        |
| superadmin                   | none           | Cannot sign in to the app                                                 |
| technician                   | none           | Cannot sign in to the app; the server gives this role no customer data    |

### 2.3 Operating environment
- Android (min SDK from Flutter defaults) and iOS phones with Bluetooth Low Energy.
- Internet over mobile data or Wi-Fi; often weak in rural sites.
- Bluetooth range to the Receiver for local control.

### 2.4 Constraints
- The server is the source of truth: where the server differs from spec v1.1, the app follows the server (sign-in uses `apk/login/` with OTP, not spec `POST /auth/login`).
- The phone stores no device key. Each Bluetooth command needs the internet, because the server signs it.
- Tokens are kept only in secure storage (Keychain or Android Keystore).

### 2.5 Assumptions and dependencies
- The server will add the data API (spec section 12) and the customers API ([STAFF_CUSTOMERS_API.md](STAFF_CUSTOMERS_API.md)).
- The server will enforce the role rules in section 3.9; the app only hides controls.
- Receiver firmware follows phone–device interface v0.9.

## 3. Functional requirements

Each requirement has an id. "Shall" is required; "should" is desired.

### 3.1 Flavors and sign-in

| Id       | Requirement                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                          |
| -------- | ------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------ |
| F-AUTH-1 | The customer flavor shall sign in with the email address only, then a 4-digit emailed OTP. No password is entered.                                                                                                                                                                                                                                                                                                                                                                                                                   |
| F-AUTH-2 | The staff flavor shall sign in with email and password. The server sends no OTP to staff; if a staff response asks for one, the app shall show the OTP screen.                                                                                                                                                                                                                                                                                                                                                                       |
| F-AUTH-3 | Each flavor shall turn away accounts it does not serve, with a message naming the right app. If the first sign-in step names the role, this shall happen before the OTP step.                                                                                                                                                                                                                                                                                                                                                        |
| F-AUTH-4 | When the server reports a session on another phone (`409` or `session_active`), the app shall ask before signing that session out (`force: true`).                                                                                                                                                                                                                                                                                                                                                                                   |
| F-AUTH-5 | The session shall survive an app restart.                                                                                                                                                                                                                                                                                                                                                                                                                                                                                            |
| F-AUTH-6 | Logout shall ask for confirmation, tell the server, and delete tokens on the phone even if the server does not answer.                                                                                                                                                                                                                                                                                                                                                                                                               |
| F-AUTH-7 | superadmin shall not be able to use either app.                                                                                                                                                                                                                                                                                                                                                                                                                                                                                      |
| F-LIC-1  | The staff flavor (executive, dealer, dealer_executive, production) shall open only after a Softland Customer ID is validated for the phone. The customer flavor shall never ask for a license.                                                                                                                                                                                                                                                                                                                                       |
| F-LIC-2  | The stored expiry date shall be checked on start, on return to the app and on a new day; the last day is valid. When it has passed, the app shall ask the license server again, and stay closed if that fails.                                                                                                                                                                                                                                                                                                                       |
| F-LIC-3  | On Android the license shall count only with automatic date, time and time zone.                                                                                                                                                                                                                                                                                                                                                                                                                                                     |
| F-LIC-4  | A company without a Customer ID shall be able to register from the license screen.                                                                                                                                                                                                                                                                                                                                                                                                                                                   |
| F-LIC-5  | The Account tab shall show the license and check it on request. A refusal closes the app; no connection does not.                                                                                                                                                                                                                                                                                                                                                                                                                    |
| F-AUTH-8 | The customer flavor shall let a new customer create an account (name, email, phone, address, district, state, pincode, GST number, password), then sign in with that email and the emailed OTP. Every field except the GST number shall be required, and lengths shall be checked before sending: first name 2–100, last name 1–100, email 6–255, phone 10–15 digits, address 5–250, district and state 2–100, pincode 6 digits, GST number 15 letters and digits when given, password 6–128. The staff flavor shall not offer this. |

### 3.2 Navigation

| Id      | Requirement                                                                                                         |
| ------- | ------------------------------------------------------------------------------------------------------------------- |
| F-NAV-1 | Customers shall see the tabs Tanks, Home, Alerts, Nearby, Account.                                                  |
| F-NAV-2 | Dealers, executives and dealer executives shall see Customers (screen title My customers), Alerts, Nearby, Account. |
| F-NAV-3 | Production shall see Register, Nearby, Account.                                                                     |

### 3.3 Tanks and live level (spec section 15)

| Id       | Requirement                                                                                                                                                                                                    |
| -------- | -------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| F-TANK-1 | The Tanks tab shall list each site the user may see, with its tank type, height, capacity and number of sensors (those that are set), level band and pump state. Customers see only their own account's sites. |
| F-TANK-2 | The live tank screen shall show the reported level band (0 %, 25 %, 50 %, 75 %, 100 % steps), inflow, battery, data age and the uploading device.                                                              |
| F-TANK-3 | A level older than 600 s, or in state `COMM_LOSS` or `WAIT_FRESH`, shall show grey "No data". A sensor fault shall show as such.                                                                               |
| F-TANK-4 | Level and alerts shall refresh every 30 s after the previous answer.                                                                                                                                           |
| F-TANK-5 | The level history shall show 24 hours (5-minute buckets) or 7 days (1-hour buckets) as a step chart.                                                                                                           |

### 3.4 Pump control over the internet

| Id       | Requirement                                                                                                                 |
| -------- | --------------------------------------------------------------------------------------------------------------------------- |
| F-PUMP-1 | Every signed-in role that sees a tank may start and stop its pump, family members included.                                 |
| F-PUMP-2 | START shall be disabled at 100 %, on stale data, on a sensor fault, and during stop hold.                                   |
| F-PUMP-3 | Each press shall send one command with a new `Idempotency-Key`; a retry shall reuse it.                                     |
| F-PUMP-4 | The app shall poll the command status every 2 s until a result or a 70 s deadline, and show the result text (section 3.10). |
| F-PUMP-5 | A status poll that gets no answer, or `502`/`503`/`504`, shall not fail an accepted command.                                |

### 3.5 Alerts

| Id        | Requirement                                                                                      |
| --------- | ------------------------------------------------------------------------------------------------ |
| F-ALERT-1 | The Alerts tab shall list open alerts first, then cleared ones, with site name, detail and time. |
| F-ALERT-2 | A user shall be able to acknowledge an open alert with an optional note.                         |
| F-ALERT-3 | Customers shall see only their own account's alerts; staff see their customers' alerts.          |

### 3.6 Account and site set-up (Home tab and Customers tab)

| Id       | Requirement                                                                                                                                                                                                                                                                                                                                                                                                                                                           |
| -------- | --------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| F-SITE-1 | Staff shall list and search their allocated customers.                                                                                                                                                                                                                                                                                                                                                                                                                |
| F-SITE-2 | The customer page (staff) and the Home tab (customers) shall show contact details, sites with device completeness, and app users.                                                                                                                                                                                                                                                                                                                                     |
| F-SITE-3 | Users with edit rights shall add and rename sites, and record the tank type (for Other, in the user's own words), capacity (litres) and number of sensors (1–4), all required, and the height (cm), optional. One site is one tank; a location may have several tanks, and the customer page and Home tab shall group sites by location.                                                                                                                              |
| F-SITE-4 | Users with edit rights shall assign a registered device to a site by serial number and type, replace it with a new registered device of the same class that is on no site (on every tank that shares it), and remove it. A site takes at most one TX, one GW and one RX; repeaters are not limited. Sites of one customer may share a Gateway or a repeater; a TX or RX belongs to one site. A replace shall say what became of the old unit: `cleared` (it answered the Bluetooth clear) or `released` (dead or lost; the user confirms twice). A site is complete, and its live tank opens, once it has a TX and an RX. |
| F-SITE-5 | Users with edit rights shall set the pump run limit (5–60 min in use; the Receiver holds at most 60. The spec figure of 5–120 min is pending the product owner's correction, see PRD-1 in the developer handoff), the low-water alert (off, 25 %, 50 %) and the offline alert delay (10–120 min). Out-of-range stored values shall be flagged.                                                                                                                        |
| F-SITE-6 | Users with family rights shall add a family member by name and email and remove family members. The account holder cannot be removed.                                                                                                                                                                                                                                                                                                                                 |
| F-SITE-9 | The account holder shall transfer all sites, with their devices and settings, to a new owner by entering the same details as a new customer, without a password. The app shall ask for confirmation first. The server shall create the new owner's account and email them the username and password. The previous owner and their family shall lose access.                                                                                                           |
| F-SITE-7 | A family member shall see the same pages read-only, with a note that only the account holder can make changes.                                                                                                                                                                                                                                                                                                                                                        |
| F-SITE-8 | Before a device is assigned or replaced, the app shall ask the server whether it is free, send its details to it over Bluetooth, and tell the server it is mapped only after the device confirms.                                                                                                                                                                                                                                                                     |

### 3.7 Bluetooth

| Id      | Requirement                                                                                                                                                                                                                                                                     |
| ------- | ------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| F-BLE-1 | Nearby shall scan for 20 s and list AQUA transmitters and Receivers.                                                                                                                                                                                                            |
| F-BLE-2 | A denied permission, Bluetooth off or Location off shall give a plain message on how to fix it.                                                                                                                                                                                 |
| F-BLE-3 | Next to a Receiver, the user shall start and stop the pump over Bluetooth: read status (AQRS), get a signed frame from the server, write it (AQRC), wait for the result (AQRA, 8 s).                                                                                            |
| F-BLE-4 | If the challenge moved on while the server was signing (result 4 or 5), the app shall sign again once.                                                                                                                                                                          |
| F-BLE-5 | The app shall ignore results of other commands, but accept a refusal that names no command (the Receiver could not read the frame).                                                                                                                                             |
| F-BLE-6 | Users with edit rights shall set the Receiver pump mode (start hold, stop until start, starter pulse 1–10 s) over Bluetooth (CONFIG 0x03). The app shall read the current settings first (profile 0004) and warn when it can only show defaults, and shall check the read-back. |
| F-BLE-7 | A lost link shall show a message with Reconnect.                                                                                                                                                                                                                                |

### 3.8 Device registration (production)

| Id      | Requirement                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                     |
| ------- | ------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| F-REG-1 | Production shall give life to a blank device: choose the type, choose a device found by that type's default Bluetooth name, create its identity on the server and write it to the device. A failed write shall be repeated with the same identity. The types come from `apk/device-types/`; types that share a Bluetooth name shall be pointed out. Demo data only beyond the type list until the Bluetooth command exists.                                                                                                                                                                                                                                                                                                                                                                                                                                                     |
| F-REG-5 | Before creating an identity, the app shall read the device. A blank device gets a new identity. A device with details shall show them, and get new ones only after the user confirms; the server receives the previous details with the request and deletes them. The details of a device that was replaced shall not be changed: it must be cleared with Reset Device first. After writing, the app shall read the device again and show what it holds.                                                                                                                                                                                                                                                                                                                                                                                                                        |
| F-REG-6 | **Reset Device:** production shall enter a serial number; the app shall get its details from the server, find the device by its Bluetooth name, clear it after a confirmation, and then tell the server to unregister it. A unit on a customer's or dealer's account shall be released first (`release-device/`, with `cleared` true after the clear). A device with another serial number shall not be cleared. A failed server call shall be repeated without clearing again. A device that was replaced shall only be cleared: its serial number stays registered for the device that replaced it. Resetting the replacement shall first clear the replaced devices nearby; if one cannot be cleared, the replacement shall not be reset. A device with the blank name of its type (a repeater whose own copy is gone) is listed too, and is cleared only when it reports a mismatch, using the server's identity for the typed serial number. Demo data only until the server and Bluetooth calls exist. |
| F-REG-7 | **Replace device:** production shall enter a serial number; the app shall get its details from the server and write them to another, blank device, then tell the server that device's Bluetooth address. Demo data only until the server and Bluetooth calls exist.                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                             |
| F-REG-3 | When the user taps Print label, the app shall print the device's details, and its previous details if they were changed, on a 2-inch (58 mm) ESC/POS Bluetooth printer (Android). The app itself shall find and pair the printer. A printer error shall not affect the device.                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                  |
| F-REG-4 | Production shall see every device completed on this phone, filtered by device type and by search, with all its details, and print it again. Devices reset or replaced on this phone, and those whose details were changed, shall be marked Reset or Replaced, on the label too. The devices shown shall be exported as a CSV file, without the secret codes, through the phone's share sheet.                                                                                                                                                                                                                                                                                                                                                                                                                                                                                   |
| F-REG-2 | The app shall offer no manual entry and no sheet import of devices.                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                             |

### 3.9 Permissions

| Action                                    | production | dealer, executive, dealer_executive | parent_user | child_user |
| ----------------------------------------- | ---------- | ----------------------------------- | ----------- | ---------- |
| Register devices                          | ✓          |                                     |             |            |
| See tanks, history, alerts                |            | ✓ (allocated)                       | ✓ (own)     | ✓ (own)    |
| Start / stop pump (internet or Bluetooth) |            | ✓                                   | ✓           | ✓          |
| Acknowledge alerts                        |            | ✓                                   | ✓           | ✓          |
| Add and rename sites                      |            | ✓                                   | ✓           |            |
| Assign, replace and remove devices        |            | ✓                                   | ✓           |            |
| Pump and alarm settings                   |            | ✓                                   | ✓           |            |
| Receiver pump mode over Bluetooth         |            | ✓                                   | ✓           |            |
| Add and remove family members             |            | ✓                                   | ✓           |            |

A `dealer_executive` has the same rights as a dealer, for the dealer's customers in their district.

Defined in `UserRole` (`lib/data/models.dart`): `canRegisterDevices`, `canManageCustomers`, `isCustomer`, `canControlPumps`, `canEditSites`, `canManageFamily`.

The Nearby tab is on every role's bar. Production sees Receivers there but cannot open them (`canControlPumps`); family members get pump control only. The server must still refuse `ble-command` for production and CONFIG for child_user.

**Phone permissions.** Asked when first needed, not at start. After a refusal the app says why it needs the permission and offers **Open settings**.

| Permission                                       | Who                                                          | For                                                                       |
| ------------------------------------------------ | ------------------------------------------------------------ | ------------------------------------------------------------------------- |
| Nearby devices (Android 12+), Bluetooth (iPhone) | every role                                                   | Nearby scan                                                               |
| Nearby devices (Android 12+), Bluetooth (iPhone) | dealer, executive, dealer_executive, parent_user, child_user | Receiver pump control                                                     |
| Nearby devices (Android 12+)                     | production                                                   | Label printer                                                             |
| Location (Android 11 and older only)             | every role                                                   | Android needs it for a Bluetooth scan; the app does not read the location |

### 3.10 Result codes
Server command results and Bluetooth AQRA results share one table: see [API.md](API.md#result-codes).

## 4. Non-functional requirements

### 4.1 Weak connection

| Id      | Requirement                                                                                                                                                                                                                                                                                                                                               |
| ------- | --------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| N-NET-1 | Safe requests (GET, HEAD, or with an Idempotency-Key) shall be retried after 1 s and 3 s on no answer, timeout, or 502/503/504.                                                                                                                                                                                                                           |
| N-NET-2 | A failed refresh of shown data shall keep the last data with a "No connection" note, not replace it with an error.                                                                                                                                                                                                                                        |
| N-NET-3 | A refusal of the token refresh by the server (a JSON 401, or a 400/403 naming `token_not_valid` or the `refresh` field) shall sign out at once, as shall a refresh token whose own expiry has passed. Anything else (no answer, timeout, bad certificate, portal page or redirect, 404, 407, 408, 429, 5xx, JSON without a token) shall keep the session. |
| N-NET-4 | Polls shall not overlap: the next one starts 30 s after the previous answer.                                                                                                                                                                                                                                                                              |
| N-NET-5 | Errors shall show at once with Try again, without hidden repeated retries.                                                                                                                                                                                                                                                                                |
| N-BLE-1 | Bluetooth connect shall be tried twice, 20 s each. The MTU request is optional; frames are written as long writes.                                                                                                                                                                                                                                        |

### 4.2 Security
- Tokens only in secure storage; never in logs.
- No device key on the phone; the server signs each frame for one challenge.
- Each flavor accepts only its own roles.
- The server enforces all permissions (section 3.9).

### 4.3 Usability
- Plain-language messages; no raw exception text.
- Accessible labels on controls (used by the automated UI tests).
- Read-only controls are shown greyed out, with a note explaining why.

### 4.4 Maintainability
- Every server API has an interface, an HTTP implementation and a fake.
- Screen rules are plain Dart, unit tested.
- `flutter analyze` and `flutter test` pass before merge.

## 5. External interfaces
- Server HTTP API: [API.md](API.md).
- Softland license server (staff flavor): [API.md](API.md).
- Receiver Bluetooth: service and characteristics per phone–device interface v0.9; status 0001 (AQRS, read), command 0002 (AQRC, write), result 0003 (AQRA, notify), profile 0004.

## 6. Open items
- The server must add the data API (spec section 12) and the customers API, including `GET /customers/me`.
- The server sends no OTP to staff (verified in the backend, `apps/apk/serializers/auth.py`). If it ever does, the staff app shows the OTP screen.
- Decision needed: allow Receiver CONFIG over `ble-command` for parent_user. The Phase 2a brief (section 9) limited parents to START and STOP.
- Field test on a real phone with the real server and a Receiver, on a weak network.
