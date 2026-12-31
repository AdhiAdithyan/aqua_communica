# Architecture

This document describes how the app is built, as it is in the code. File paths are relative to the repository root.

## 1. Flavors

The app has two flavors, defined by the `AppFlavor` enum in `lib/core/config.dart`.

| Value | Purpose | Sign-in | Roles allowed (`AppFlavor.allows`) |
|---|---|---|---|
| `customer` | AQUA COMMUNICA | Email, then emailed OTP | parent_user, child_user |
| `staff` | AQUA Staff | Email and password, no OTP | executive, dealer, dealer_executive, production |

- `AppFlavor.parse` reads the build flavor from Flutter's `appFlavor` value (set by `--flavor` on Android and by the iOS scheme), falling back to the `APP_FLAVOR` define. Any value other than `staff` means `customer`.
- `AppFlavor.usesOtp` is true only for `customer`.
- `AppFlavor.appName` gives "AQUA COMMUNICA" or "AQUA Staff".
- Android flavors and their application ids are in `android/app/build.gradle.kts`.

## 2. Build-time configuration

All values come from `lib/core/config.dart` (`AppConfig`). None is secret.

| Define | Default in code | Effect |
|---|---|---|
| `API_ORIGIN` | a placeholder origin | Server origin, without a path. A release build without it fails when the HTTP client is built (`originMissingInRelease`, `lib/core/api_client.dart`). |
| `DATA_API_PATH` | `/api/v1` | Path prefix for tanks, levels, history, alerts, pump commands and customers. |
| `USE_FAKE_AUTH` | `false` | Uses `FakeAuthRepository` and keeps the demo session in secure storage. |
| `USE_FAKE_DATA` | equal to `USE_FAKE_AUTH` | Uses `FakeAquaApi` and `FakeStaffApi` instead of the live data API. |
| `APP_FLAVOR` | `customer` | Flavor when no build flavor is set (tests, platforms other than Android and iOS). |
| `LICENSE_LIVE` | off | Staff app: use the live Softland license server instead of the QA server. |
| `LICENSE_PROJECT` | `Aqua_communica` | Staff app: product name at the license server. |
| `BLE_CONFIG` | `true` | Enables Bluetooth identity configuration in Give Life, Reset and Replace. |

Fixed values: app version `1.0.0` (`appVersion`), poll interval 30 seconds (`pollInterval`), auth path prefix `/AQUACOMMUNICA/apk`, token refresh path `/AQUACOMMUNICA/web/core/token/refresh/`.

The demo mode is wired so that a fake session never calls the live server: `USE_FAKE_DATA` follows `USE_FAKE_AUTH` unless set.

## 3. Start-up and screen gate

`lib/main.dart` starts the app inside a `ProviderScope` with `retry: noRetry` (see section 8). `lib/app.dart` picks the first screen from two states:

1. `licenseProvider` (staff only). `LicenseLoading` shows the splash screen, `LicenseRequired` shows the license screen. The license screen replaces everything, including when the license ends during use.
2. `authProvider`. `AuthLoading` shows the splash screen, `SignedOut` shows the login screen (with a notice when there is one), and `SignedIn` shows `HomeShell`.

The app re-checks the license on resume (`onResume` in `lib/app.dart`).

## 4. Sign-in flows

Code: `lib/data/auth_repository.dart` (interface and HTTP implementation), `lib/data/providers.dart` (`AuthNotifier`), `lib/features/auth/`.

Live server endpoints used by `HttpAuthRepository` (paths as listed in `lib/data/auth_repository.dart`):

| Step | Endpoint |
|---|---|
| Email sign-in (returns a user, or emails an OTP) | `POST /AQUACOMMUNICA/apk/login/` |
| OTP check (returns user and tokens) | `POST /AQUACOMMUNICA/apk/login/verify-otp/` |
| New customer account (parent_user) | `POST /AQUACOMMUNICA/apk/create-parent-user/` |
| Sign-out (server blacklists the refresh token) | `POST /AQUACOMMUNICA/apk/logout/` |
| Token refresh | `POST /AQUACOMMUNICA/web/core/token/refresh/` |

### Customer app

1. The login screen asks for the email only (`lib/features/auth/login_screen.dart`). The app calls `apk/login/`, which emails a 4-digit OTP.
2. If the response names the role (`data.role` or `data.user.role`), `AuthRepository.pendingRole` is set. When the role belongs to the other app, the app refuses before the OTP step.
3. The OTP screen (`lib/features/auth/otp_screen.dart`) calls `apk/login/verify-otp/`. The OTP is described in the screen as valid for 5 minutes.
4. New customers use `RegisterScreen` (`lib/features/auth/register_screen.dart`), which calls `apk/create-parent-user/`. They then sign in with that email and password.

Transfer of ownership: `lib/features/auth/transfer_code_screen.dart` takes the 6-digit code in step 2 of a transfer. `CLAUDE.md` says the transfer route exists on the server but is not yet tested with the app.

### Staff app

1. Email and password go to `apk/login/`.
2. When the response carries `data.tokens`, the user is signed in directly. No OTP is used.
3. If the server asks for an OTP anyway, the app shows the OTP screen (the same step as above).

### Account checks after sign-in

- `AuthNotifier._accept` checks `flavor.allows(user.role)`. A role the flavor does not allow is logged out and the user sees a message that points to the other app (`_wrongAppMessage`). A role no app allows gets the message "This account cannot sign in to the AQUA apps."
- `AuthNotifier._restore` runs the same check on a stored session at start-up, so a session saved by the other app (same phone, other flavor) is logged out.
- Signing out posts the refresh token to the logout endpoint. The local tokens and stored user are cleared even when that call fails (`HttpAuthRepository.logout`, `lib/data/auth_repository.dart`).
- A session that the server ends (see section 7) moves the state to `SignedOut` with the message "Your session has ended. Please log in again."

### Stored session

Tokens are stored by `SecureTokenStore` in `lib/core/token_store.dart` (Keychain on iOS, Android Keystore on Android), under the keys `aqua.access` and `aqua.refresh`. The refresh token rotates: every refresh saves the new one. `MemoryTokenStore` is used in tests.

## 5. Roles and permissions

`UserRole` in `lib/data/models.dart` maps the server's `CustomUser.Role` values (`parse`). Unknown values become `unknown`.

| Role | Server value | Flavor | Notes |
|---|---|---|---|
| Super admin | `superadmin` | none | Cannot log in to the app. |
| Company executive | `executive` | staff | |
| Dealer | `dealer` | staff | |
| Dealer executive | `dealer_executive` | staff | Same rights as a dealer, for the dealer's customers in their district. |
| Production | `production` | staff | Registers devices. |
| Customer | `parent_user` | customer | Account holder. |
| Family member | `child_user` | customer | Views the Home tab only. |
| Technician | `technician` | none | The server gives it no customer data. |

Permission getters on `UserRole` (`lib/data/models.dart`):

| Getter | True for | Used for |
|---|---|---|
| `canRegisterDevices` | production | Register tab, Give Life, Reset, Replace |
| `canManageCustomers` | dealer, executive, dealer_executive | Customers tab, allocated customers |
| `isCustomer` | parent_user, child_user | Home tab, customer flows |
| `canControlPumps` | staff with customer management, and customers | Start and stop pumps (internet and Bluetooth) |
| `canEditSites` | staff with customer management, and parent_user | Sites, devices, pump and alarm settings, Receiver pump mode |
| `canManageFamily` | staff with customer management, and parent_user | Add and remove family members |
| `canTransferOwnership` | parent_user | Transfer of all sites to a new owner |

Production sees Receivers in the Nearby tab but cannot open them (`CLAUDE.md`).

## 6. Tabs per role

`lib/features/home/home_shell.dart` builds the bottom navigation from the user's role:

| Role | Tabs, in order |
|---|---|
| dealer, executive, dealer_executive | Customers, Alerts, Nearby, Account |
| production | Register, Nearby, Account |
| parent_user | Tanks, Home, Alerts, Nearby, Account |
| child_user | Home only (no bottom bar; the live tank opens from Home) |

The tabs are kept in an `IndexedStack`. Hidden tabs keep their state but turn off their animations (`TickerMode`).

Screens behind the tabs are in `lib/features/`: `customers/` (customer list, detail, site set-up, Receiver configuration and Wi-Fi), `sites/`, `tank/`, `history/`, `alerts/`, `ble/` (Nearby and Receiver pump control), `devices/` (Register, Give Life, Reset and Replace, given devices, printer), `account/`, `license/`.

## 7. Data access

### Interfaces and implementations

| Interface | HTTP implementation | Fake implementation | Selected by |
|---|---|---|---|
| `AuthRepository` | `HttpAuthRepository` | `FakeAuthRepository` | `USE_FAKE_AUTH` |
| `AquaApi` (tanks, levels, history, alerts, pump commands) | `HttpAquaApi` (`lib/data/aqua_api.dart`) | `FakeAquaApi` (`lib/data/fake_aqua_api.dart`) | `USE_FAKE_DATA` |
| `StaffApi` (customers) | `HttpStaffApi` (`lib/data/customers.dart`) | `FakeStaffApi` | `USE_FAKE_DATA` |
| `LicenseGateway` (staff) | `SoftlandLicenseGateway` | `FakeLicenseGateway` | `USE_FAKE_AUTH` (see `lib/data/license.dart`) |

The selection happens in the providers in `lib/data/providers.dart`. `HttpAquaApi` and `HttpStaffApi` use the shared Dio client from `dioProvider`.

### Data API paths

`HttpAquaApi` prefixes its paths with `DATA_API_PATH`. The paths it uses (`lib/data/aqua_api.dart`) include `sites`, `sites/{id}/level`, `devices/{uid}`, `alerts`, `commands/{id}`, plus the device and command POST calls. Staff customers use `/customers...` under the same prefix (`docs/STAFF_CUSTOMERS_API.md`, per `CLAUDE.md`).

### Sign-in and device tokens

Every request except login, OTP and refresh carries a Bearer token. The `AuthInterceptor` in `lib/core/api_client.dart` marks those no-token requests.

## 8. HTTP client, retries and token refresh

Code: `lib/core/api_client.dart`.

- Dio client with a connect timeout of 15 seconds and a receive timeout of 20 seconds.
- Interceptors: `AuthInterceptor` (Bearer token and refresh), then `RetryInterceptor`.

### Retries (`RetryInterceptor`)

- Delays: 1 second, then 3 seconds (`RetryInterceptor.defaultDelays`).
- Retried when the request got no answer, timed out, or got a 502, 503 or 504 from a proxy.
- Only when a resend is safe: GET and HEAD requests, or any request with an `Idempotency-Key` header.
- Not retried when the server's error code is `pump_control_disabled` or `ble_signing_disabled`, because a resend cannot help.

### Token refresh (`AuthInterceptor`)

- A 401 starts one refresh. Every 401 that arrives while it runs waits for the same refresh (single-flight).
- The refresh posts the stored refresh token and saves the rotated one.
- The refresh token's `exp` is checked before asking the server. An expired token signs the user out without a request.
- Signed out at once when the server refuses the token: a JSON 401, or a 400 or 403 whose JSON names `token_not_valid` or the `refresh` field.
- Any other failure (no answer, timeout, certificate error, captive portal page, 404, 407, 408, 429, 5xx, JSON without a token) keeps the session. The request is marked so that `RetryInterceptor` does not resend it, and the next request tries the refresh again.

## 9. State management

Code: `lib/data/providers.dart`, `lib/data/license.dart`, `lib/data/pump_controller.dart`.

- State is kept with Riverpod (`flutter_riverpod` 3.x). Providers are `Provider`, `NotifierProvider` (`authProvider`, `licenseProvider`), `FutureProvider` and `StreamProvider`, most with `autoDispose`.
- Provider retries are off: `ProviderScope(retry: noRetry)` in `lib/main.dart`, and the `noRetry` function in `providers.dart`. The HTTP client already retries, and errors show at once with a Try again button.
- `_poll` in `providers.dart` fetches now and then again `AppConfig.pollInterval` (30 seconds) after each answer, so requests never overlap. A failed poll keeps the last data and shows a "No connection" note. Used by the tank level (`levelProvider`) and alerts (`alertsProvider`).
- History (`historyProvider`) is a one-time fetch, with ranges of 1 day, 7 days and 30 days (`lib/data/providers.dart`).

## 10. Pump control

Code: `lib/data/pump_controller.dart`.

- Internet pump commands: a POST with an `Idempotency-Key`, then GET `commands/{id}` every 2 seconds until the command is DONE or EXPIRED. The wait is at most 70 seconds (`maxWait`). The 70 seconds include the POST and its retries.
- A dropped status poll does not fail a command the server accepted. The controller keeps asking until the deadline. Only a refusal (401 session or 403 not allowed) ends the wait.
- A definite refusal (4xx other than timeout or rate limit) fails the command at once.

## 11. Bluetooth

Code: `lib/ble/`, `lib/features/ble/`.

- Receiver link (`lib/ble/rx_link.dart`): the connect call has a 20-second timeout. The app tries the connect again once after 1 second. On Android it asks for a larger packet size (247 bytes); the request is optional, because frames also go as long writes and reads at the default size.
- Configuration link (`lib/ble/config_link.dart`): connect is tried in a loop with a 1-second pause between tries. The configuration reply needs an agreed packet size of at least 162 bytes (`configReplyMtu`), and the app asks for a larger size up to two times. A smaller size stops with a message.
- Receiver frames (`lib/ble/rx_frames.dart`) use spec v1.1 section 16; only version 1 is handled.
- The app holds no key. Each Bluetooth command needs the internet, because the server signs it (`POST /devices/{rx}/ble-command`, per `CLAUDE.md`).
- Bluetooth steps and frame details are described in `docs/BLUETOOTH.md`.

## 12. Staff license

Code: `lib/data/license.dart`, `lib/features/license/`, and the package `packages/sil_license/`.

- Staff app only. The customer app returns `LicenseNotNeeded` (`lib/data/license.dart`).
- A Softland Customer ID is checked once for the phone with `SoftlandLicenseGateway` (through `packages/sil_license`, `LicenseRepository.validateMobileLicense`). New companies can register with `registerCustomer`.
- The stored expiry date is checked at every start, at every return to the app and on each new day. The license server is asked again only when that date has passed or the user asks for it.
- States (`LicenseState`): `LicenseLoading`, `LicenseNotNeeded`, `LicenseValid` (with the info, expiry date and days left), `LicenseRequired`.
- A clock set by hand blocks the app until the clock is automatic again (test `test/license_test.dart`).
- Storage: `SecureLicenseStore` (secure storage) in production, `MemoryLicenseStore` in tests.
- Demo gateway (`FakeLicenseGateway`): any Customer ID is valid for a year, except 404 (not found) and 999 (expired).
- The license screen has a validation form and a registration form (`license_screen.dart`, `license_register_form.dart`). The Account tab shows the license details (`license_card.dart`).

## 13. Weak connection behaviour (summary)

| Situation | Behaviour |
|---|---|
| Safe request fails with no answer, timeout or 502, 503, 504 | Retried after 1 s, then 3 s |
| Unsafe request (no Idempotency-Key) fails | Not retried; the error shows |
| Refresh token refused by the server | Signed out at once |
| Refresh got no answer or a server fault | Session kept; next request tries again |
| Level or alerts poll fails | Last data kept, "No connection" note, next poll after 30 s |
| Pump command accepted, status poll drops | Keeps asking until 70 s deadline |
| Bluetooth connect fails | Tried again (see section 11); a lost link shows Reconnect |
