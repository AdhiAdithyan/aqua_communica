@../aqua_kit/CLAUDE.md

# aqua_communica (Flutter, Android + iOS)

New AQUA COMMUNICA mobile app. Keep `../aqua_kit` cloned next to this folder: `aqua_codec` is a path dependency.

## Sources of truth
- Auth and device registration use the **live server APK API** (`/AQUACOMMUNICA/apk-1/...`): email + password, then a 4-digit OTP emailed to the user. This differs from spec v1.1 `POST /auth/login`. The server is what is deployed, so the app follows the server.
- Token refresh: `POST /AQUACOMMUNICA/web/core/token/refresh/` (SimpleJWT, ROTATE_REFRESH_TOKENS=True). Always store the new refresh token.
- Tanks, levels, history, alerts and pump commands follow spec v1.1 section 12 under `DATA_API_PATH` (default `/api/v1`). These endpoints are still on the server's pending list. Until they exist, `FakeAquaApi` serves the same shapes (`USE_FAKE_DATA=true`, the default).
- Screen rules: spec v1.1 section 15, all in `lib/data/level_rules.dart`.
- Receiver Bluetooth: spec v1.1 section 16, `lib/ble/`. The app holds **no key**: the server signs each frame (`POST /devices/{rx}/ble-command`).

## Roles (server `CustomUser.Role`)
superadmin (cannot log in to the app), executive, dealer, production, parent_user (customer), child_user.
- production: Register device tab (`apk-1/register-device/`).
- everyone else: Tanks, Alerts, Nearby, Account.

## Run
```
flutter test
flutter run --dart-define=API_ORIGIN=https://<server>            # real login, demo tank data
flutter run --dart-define=USE_FAKE_AUTH=true                       # fully offline demo, OTP 1234
flutter run --dart-define=API_ORIGIN=https://<server> --dart-define=USE_FAKE_DATA=false
```

## Layout
- `lib/core/`: config, dio client (single-flight refresh), secure token store, errors, result texts
- `lib/data/`: models, auth repository, AquaApi (HTTP + fake), providers, pump controller, level rules
- `lib/ble/`: AQRS/AQRA frames, Receiver link, TX advert classifier
- `lib/features/`: screens
