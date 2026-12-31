@../aqua_kit/CLAUDE.md

# aqua_communica (Flutter, Android + iOS)

New AQUA COMMUNICA mobile app. Keep `../aqua_kit` cloned next to this folder: `aqua_codec` is a path dependency.

## Sources of truth
- Auth and device registration use the **live server APK API** (`/AQUACOMMUNICA/apk/...`). OTP verification is for customers (parent_user, child_user) only; staff use email + password (see Flavors). This differs from spec v1.1 `POST /auth/login`. The server is what is deployed, so the app follows the server.
- Token refresh: `POST /AQUACOMMUNICA/web/core/token/refresh/` (SimpleJWT, ROTATE_REFRESH_TOKENS=True). Always store the new refresh token.
- Tanks, levels, history, alerts and pump commands follow spec v1.1 section 12 under `DATA_API_PATH` (default `/api/v1`), live on the server (`USE_FAKE_DATA` defaults to `false`). `FakeAquaApi` serves the same shapes only with `USE_FAKE_DATA=true`, for the offline demo.
- Screen rules: spec v1.1 section 15, all in `lib/data/level_rules.dart`.
- Receiver Bluetooth: spec v1.1 section 16, `lib/ble/`. The app holds **no key**: the server signs each frame (`POST /devices/{rx}/ble-command`).

## Flavors (`AppFlavor`, `lib/core/config.dart`)
- `customer` (app id `in.co.softland.aquacommunica`, "AQUA COMMUNICA"): parent_user and child_user. Email only on `apk/login/` (no password field), then the emailed OTP on `apk/login/verify-otp/` (the live server flow). A new customer first creates a parent_user account on `apk/create-parent-user/` (`RegisterScreen`), then signs in with that email and password.
- `staff` (app id suffix `.staff`, "AQUA Staff"): executive, dealer, dealer_executive, production. Email + password, **no OTP**. Same `apk/login/`; signs in when the response has `data.tokens`. The live server sends the OTP only to parent_user and child_user; staff sign in without one. If a staff response asks for an OTP, the app shows the OTP screen.
- Staff license (staff only, before sign-in; `lib/data/license.dart`, `lib/features/license/`): a Softland Customer ID is validated for the phone with `packages/sil_license` (copied from sil_whatsapp), then the stored expiry date is checked on start, resume and each new day. `LICENSE_LIVE=true` uses the LIVE license server (default QA). Demo: any ID, 404 not found, 999 expired.
- After sign-in, an account the flavor does not allow is logged out and told to use the other app. If the OTP-pending `apk/login/` response names the role (`data.role` or `data.user.role`), the app turns the account away before the OTP step (`AuthRepository.pendingRole`).
- With `USE_FAKE_AUTH=true` the demo session is kept in secure storage, so it survives an app restart.
- Android: `--flavor customer|staff` is required.
- iOS: schemes `customer` and `staff` use build configurations `Debug-`, `Release-` and `Profile-customer|staff`. The staff ones set bundle id `in.co.softland.aquacommunica.staff` and display name "AQUA Staff" (`APP_DISPLAY_NAME`, read by Info.plist). Every Runner configuration sets `FLAVOR` (the plain `Debug`, `Release` and `Profile` to `customer`), so an Xcode build or archive runs as its configuration's flavor even when `ios/Flutter/Generated.xcconfig` was last written for the other one. The plain `Runner` scheme builds the customer app. On iOS the flavor always comes from the build, so `--dart-define=APP_FLAVOR=...` has no effect there. Add a new build setting to the flavor configurations too, or `--flavor` builds miss it.

## Roles (server `CustomUser.Role`)
superadmin (cannot log in to the app), executive, dealer, dealer_executive, production, parent_user (customer), child_user, technician (neither app lets it in: the server gives it no customer data).
- dealer_executive: same tabs and rights as a dealer, for the dealer's customers in their district.
- production: Register device tab with Give Life To Device (`apk/create-device/`), Reset Device and Replace device; no manual entry, no sheet import.
- dealer, executive: My customers tab (allocated customers: sites, devices, pump and alarm settings, family users, Receiver pump mode and Wi-Fi over Bluetooth), Alerts, Nearby, Account. The customers API is on the server (`/api/v1/customers...`); the read calls are verified against the app by the live test, the write calls are not yet. Contract in `docs/STAFF_CUSTOMERS_API.md`; `FakeStaffApi` serves it with `USE_FAKE_DATA=true`.
- customers: Tanks, Home, Alerts, Nearby, Account. Home is their own account (`GET /customers/me`): sites, devices, settings, family.
- Permissions (`UserRole` in `lib/data/models.dart`):
  - production registers devices (`canRegisterDevices`).
  - Staff (dealer, executive, dealer_executive: `canManageCustomers`) for their allocated customers, and parent_user for their own account (`canEditSites`, `canManageFamily`): add and rename sites, assign, replace and remove devices, pump and alarm settings, Receiver pump mode and Wi-Fi over Bluetooth, add and remove family members.
  - parent_user transfers all sites to a new owner (`canTransferOwnership`, Home tab, `RegisterScreen(transferFrom:)`, `POST /customers/{id}/transfer-ownership/request`, then `.../confirm` with the 6-digit code emailed to the account holder; not yet tested with the app).
  - child_user views the Home tab only: no device or settings changes, no device add or remove, no family changes. Pump start/stop stays allowed.
  - Pump start/stop (internet and Bluetooth) is for staff and customers (`canControlPumps`); production sees Receivers in Nearby but cannot open them.

## Run
```
flutter test
flutter run --flavor customer --dart-define=API_ORIGIN=https://<server>   # real login, live data
flutter run --flavor customer --dart-define=USE_FAKE_AUTH=true              # offline demo, any password, OTP 1234
flutter run --flavor staff --dart-define=USE_FAKE_AUTH=true                 # staff app demo, any password, no OTP (production@, dealer@, executive@)
# live API tests against a running server (see test/live_server_test.dart):
flutter test test/live_server_test.dart --dart-define=LIVE_ORIGIN=http://127.0.0.1:8000 --dart-define=LIVE_TOKEN=<access token>
```

## Documents
`docs/README.md` indexes the SRS, wireframes, flowcharts, code tree, API, testing, build and per-role user guides. Update them when behaviour changes.

## Layout
- `lib/core/`: config, dio client (single-flight refresh), secure token store, errors, result texts

## Weak signal (network and Bluetooth)
- HTTP: GET/HEAD and requests with an Idempotency-Key are retried on no answer, timeout or 502/503/504 (1 s, then 3 s; `RetryInterceptor`). Token refresh: the server refusing the token (a JSON 401, or a 400/403 naming `token_not_valid` or the `refresh` field, also inside the envelope) signs out at once, and so does a refresh token whose own `exp` has passed (checked before asking). Anything else (no answer, timeout, bad certificate, captive portal page or redirect, 404, 407, 408, 429, 5xx, JSON without a token) keeps the session.
- Riverpod provider retries are off (`retry: noRetry` in `main.dart`); errors show at once with Try again.
- Tank level and alerts poll 30 s after each answer (no overlapping requests). A failed poll keeps the last data with a "No connection" note.
- Internet pump commands: a dropped status poll does not fail an accepted command; the app keeps asking until the 70 s deadline.
- Bluetooth: connect is tried twice (20 s each), the MTU request is optional (frames go as long writes), a lost link shows Reconnect, and a command whose challenge moved on while the server signed it is signed again once. Bluetooth control still needs the internet for each command, because the server signs it.
- `lib/data/`: models, auth repository, AquaApi (HTTP + fake), StaffApi customers (HTTP + fake), providers, pump controller, level rules
- `lib/ble/`: AQRS/AQRA frames, Receiver link, Receiver CONFIG 0x03, Receiver Wi-Fi (AQRW, 0x11), TX advert classifier
- Give Life To Device (production; `lib/ble/device_activation.dart`, `lib/features/devices/give_life_screen.dart`; Bluetooth config on by default, `BLE_CONFIG=false` turns it off): type, Bluetooth scan by the type's default name, read the device, `apk/create-device/` (or, when it already holds details and the user confirms, `apk/recreate-device/` with them; refused for a replaced device), write the identity, read it back. Every create uses up a number: never repeat it. Types come from `apk/device-types/`. The Bluetooth identity link is `ConfigLink` (`lib/ble/config_link.dart`, frames in `lib/ble/config_frames.dart`) per the production configuration document (17-12-2026): `$0/$1/$2` text frames, CRC32C, `enc_uid` from the server. It runs by default and not with demo login; `--dart-define=BLE_CONFIG=false` makes the screen stop at the scan. The server must send `enc_uid`, a 16-character serial, a 9-character Bluetooth name and a 64-hex secret first, or each create uses up a number that cannot be sent. Each finished device is saved on the phone (`lib/data/given_devices.dart`); a success report the server did not get is kept there too and sent the next time Give Life opens and printed on a paired 58 mm ESC/POS printer (`lib/data/label_printer.dart`, search, pairing and printing in `BluetoothPrinter.kt`, Android only).
- Reset Device and Replace device (production; `lib/features/devices/device_service_screen.dart`): reset clears the device, then `apk/reset-device/`; replace writes the identity of `apk/device-details/` to a blank device, then sends its Bluetooth address to `apk/replace-device/`. Reset only clears a device whose address is not that one (the replaced device) and keeps the number registered; resetting the current device clears replaced ones nearby first. These endpoints and `recreate-device/` are in `docs/API.md`. The routes exist on the server; the app has not yet been verified against them, and the Bluetooth steps are demo only.
- Device mapping (`lib/ble/device_mapping.dart`): `apk/check-device-serial/`, then Bluetooth, then `/sites/{id}/devices`. Still undocumented: the Bluetooth command. A dummy with demo data; refused with the real server.
- `lib/features/`: screens
