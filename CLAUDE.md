@../aqua_kit/CLAUDE.md

# aqua_communica (Flutter, Android + iOS)

New AQUA COMMUNICA mobile app. Keep `../aqua_kit` cloned next to this folder: `aqua_codec` is a path dependency.

## Sources of truth
- Auth and device registration use the **live server APK API** (`/AQUACOMMUNICA/apk-1/...`). OTP verification is for customers (parent_user, child_user) only; staff use email + password (see Flavors). This differs from spec v1.1 `POST /auth/login`. The server is what is deployed, so the app follows the server.
- Token refresh: `POST /AQUACOMMUNICA/web/core/token/refresh/` (SimpleJWT, ROTATE_REFRESH_TOKENS=True). Always store the new refresh token.
- Tanks, levels, history, alerts and pump commands follow spec v1.1 section 12 under `DATA_API_PATH` (default `/api/v1`). These endpoints are still on the server's pending list. Until they exist, `FakeAquaApi` serves the same shapes (`USE_FAKE_DATA=true`, the default).
- Screen rules: spec v1.1 section 15, all in `lib/data/level_rules.dart`.
- Receiver Bluetooth: spec v1.1 section 16, `lib/ble/`. The app holds **no key**: the server signs each frame (`POST /devices/{rx}/ble-command`).

## Flavors (`AppFlavor`, `lib/core/config.dart`)
- `customer` (app id `in.co.softland.aquacommunica`, "AQUA COMMUNICA"): parent_user and child_user. Email, then emailed OTP, no password. Calls `CUSTOMER_OTP_PATH` (default `/AQUACOMMUNICA/apk-1/login/request-otp/`): this endpoint is NOT on the server yet, so confirm the path with the server team.
- `staff` (app id suffix `.staff`, "AQUA Staff"): executive, dealer, production. Email + password only, **no OTP**. Posts to `STAFF_LOGIN_PATH` (default `apk-1/login/`); signs in when the response has `data.tokens`. The live `apk-1/login/` still emails an OTP instead, so until the server changes, the app falls back to the OTP screen.
- After sign-in, an account the flavor does not allow is logged out and told to use the other app.
- Android: `--flavor customer|staff` is required. iOS has no flavor schemes yet: use `--dart-define=APP_FLAVOR=staff` (default customer).

## Roles (server `CustomUser.Role`)
superadmin (cannot log in to the app), executive, dealer, production, parent_user (customer), child_user.
- production: Register device tab (`apk-1/register-device/`).
- everyone else: Tanks, Alerts, Nearby, Account.

## Run
```
flutter test
flutter run --flavor customer --dart-define=API_ORIGIN=https://<server>   # real login, demo tank data
flutter run --flavor customer --dart-define=USE_FAKE_AUTH=true              # offline demo, OTP 1234
flutter run --flavor staff --dart-define=USE_FAKE_AUTH=true                 # staff app demo, no OTP (production@, dealer@, executive@)
flutter run --flavor customer --dart-define=API_ORIGIN=https://<server> --dart-define=USE_FAKE_DATA=false
```

## Layout
- `lib/core/`: config, dio client (single-flight refresh), secure token store, errors, result texts
- `lib/data/`: models, auth repository, AquaApi (HTTP + fake), providers, pump controller, level rules
- `lib/ble/`: AQRS/AQRA frames, Receiver link, TX advert classifier
- `lib/features/`: screens
