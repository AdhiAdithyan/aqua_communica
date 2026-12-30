# Decisions for the product owner (30-12-2026)

These need a yes or no, or a choice, before the app work can be finished. Details are in `APP.md` in this folder.

## D1. Wi-Fi write (0x11) in app scope?

The Receiver firmware can receive Wi-Fi settings over Bluetooth (`0x11`). The app and server do not send them. Options:
- No: the technician uses another tool. Simple; no app work.
- Yes: a new signed frame, a new screen and tests. Larger.

Blocks: APP-4. Firmware answer needed first: FIRMWARE Q3.

## D2. TX, FR2 and Gateway Bluetooth screens in scope?

The firmware has phone services for TX, FR2 and Gateway. The app has none. Gateway settings cannot be changed from the app today. Options:
- No: keep as is.
- Yes, per device: each needs a screen and frames.

Blocks: APP-5. Firmware answer needed first: FIRMWARE Q6.

## D3. Error text for server codes

Five server codes have no app text: `secret_unreadable`, `device_not_cleared`, `bluetooth_names_used_up`, `already_reissued`, `device_in_use`. Options:
- Show the server message as it is (no app change).
- Add app text for each code (approved wording needed).

Recommended: app text for `device_not_cleared` and `secret_unreadable`, since production staff see them.

Blocks: APP-1.

## D4. Freshness rule

The app shows "No data" only when the server says `COMM_LOSS` or `WAIT_FRESH`. The time rule is with the server team: SERVER Q4. Confirm this is accepted as the rule for production.

Blocks: release sign-off for the level and pump screens.
