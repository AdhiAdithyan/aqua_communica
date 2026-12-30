# Decisions for the product owner (30-12-2026)

These need a yes or no, or a choice, before the app work can be finished. Details are in `APP.md` in this folder.

## D1. Wi-Fi write (0x11) in app scope?

**Decision (product owner): yes, in scope.** Firmware answers needed first (FIRMWARE-3). Not started.

The Receiver firmware can receive Wi-Fi settings over Bluetooth (`0x11`). The app and server do not send them. Options:
- No: the technician uses another tool. Simple; no app work.
- Yes: a new signed frame, a new screen and tests. Larger.

Blocks: APP-4. Firmware answer needed first: FIRMWARE Q3.

## D2. TX, FR2 and Gateway Bluetooth screens in scope?

**Decision (product owner): yes, in scope.** Firmware frame lists needed first (FIRMWARE-6). Not started.

The firmware has phone services for TX, FR2 and Gateway. The app has none. Gateway settings cannot be changed from the app today. Options:
- No: keep as is.
- Yes, per device: each needs a screen and frames.

Blocks: APP-5. Firmware answer needed first: FIRMWARE Q6.

## D3. Error text for server codes

**Decision (product owner): approved.** Implemented in PR #199, #214 and #216 (`api_error.dart`). All production and pump codes now have text.

Five server codes have no app text: `secret_unreadable`, `device_not_cleared`, `bluetooth_names_used_up`, `already_reissued`, `device_in_use`. Options:
- Show the server message as it is (no app change).
- Add app text for each code (approved wording needed).

Recommended: app text for `device_not_cleared` and `secret_unreadable`, since production staff see them.

Blocks: APP-1.

## D4. Freshness rule

**Decision (product owner): accepted.** Server rule in server answer Q4; app already uses server state only (PR #193).

The app shows "No data" only when the server says `COMM_LOSS` or `WAIT_FRESH`. The time rule is with the server team: SERVER Q4. Confirm this is accepted as the rule for production.

Blocks: release sign-off for the level and pump screens.

## Other answers (product owner, 30-12-2026)

- Server Q2, secrets in `Backend.zip`: **No**, the zip did not leave the company. No secret rotation required by this decision. Zip hygiene (SERVER-3) still applies to any new zip.
- Server Q10, `device-delete/`: **yes**, keep the route. Server to document it in `docs/API.md`.
- Customer account transfer, decided 30-12-2026: **OTP required** for every transfer, including the one-call path. The one-call path keeps its semantics: holder keeps login, sites and devices move to the new owner, family removed. Today the server one-call route (`POST /api/v1/customers/{id}/transfer-ownership`, `transfer_now`) has no OTP, so it must change. The apk OTP routes (`apk/transfer-ownership/{pk}/` and `.../verify/`) delete the holder's login, so they do not fit this decision as they stand. Owner: server team (new request and confirm steps). App: code-entry step after the request, once the server contract exists. Web flow already uses OTP.
