# Board test checklist: Gateway identity over Bluetooth

For a real Gateway and a phone with a Bluetooth radio. Run on a device, not an emulator.
Source of the FW-* items: `APP AND FIRMWARE CHANGE DOCUMENT 18-12-2026.md`.
Source of the app change: `lib/ble/config_link.dart`, `clearIdentity` (PR #20).

## Setup

- [ ] Staff app built with `--flavor staff --dart-define=BLE_CONFIG=true` and a live `API_ORIGIN`, signed in with a production user (Give Life, change details and reset are only in the staff app).
- [ ] Server has `enc_uid`, a 16-character serial, a 9-character Bluetooth name and a 64-hex secret for the Gateway.
- [ ] Gateway is blank (advertises `SILGW`). Note the time of each step.
- [ ] Logs captured from the app and the Gateway serial console, if available.

## A. Give life (set identity)

- [ ] Give Life To Device completes on the Gateway.
- [ ] Read-back after the set shows the new UID and serial (FW-GW-3, expected `40000001` for the test Gateway).
- [ ] Time from the set reply to the next successful connect: record it (FW-GW-4, FW-RP-9).

## B. Clear, then change-details

- [ ] Gateway is configured. Run change-details with no delay after a clear.
- [ ] Expected: succeeds, no "Could not reach".
- [ ] Record: time of `cleared` reply, time of restart, time of next accepted connect.

## C. Clear, then reset

- [ ] Gateway is configured. Run Reset Device with no delay after a clear.
- [ ] Expected: succeeds, no "Could not reach".
- [ ] Record the same three times as in B.

## D. Clear answer only when both copies are cleared (FW-GW-7)

- [ ] Clear a configured Gateway.
- [ ] Expected: `cleared` is sent only after the Gateway copy and the FR copy are both empty.
- [ ] Read back the FR copy: it must not still hold the old identity.

## E. Restart timing (the value `settle` depends on)

- [ ] Measure the Gateway boot time after `cleared` and after a save.
- [ ] Repeat 5 times; record min and max.
- [ ] If max is above 2 s, the app wait after clear (`settle`, 2 s) is too short. Report the value.

## F. Not configured

- [ ] Clear a blank Gateway.
- [ ] Expected: returns at once, no wait, no error.

## Results

| Item | Date | Device / Gateway serial | Result | Times (clear / restart / connect) | Notes |
| ---- | ---- | ----------------------- | ------ | --------------------------------- | ----- |
| A    |      |                         |        |                                   |       |
| B    |      |                         |        |                                   |       |
| C    |      |                         |        |                                   |       |
| D    |      |                         |        |                                   |       |
| E    |      |                         |        |                                   |       |
| F    |      |                         |        |                                   |       |

Any failure: attach the app log and the Gateway serial output. Do not retry the give-life step: each create uses up a number.
