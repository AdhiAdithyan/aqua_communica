# App changes for the app developer: configuration close, 30-12-2026

For: the app developer.
Scope: the configuration part only (give a device its identity, check, clear, reset, replace and release it).
Code checked: the latest app zip, `Adithyan chettan\aqua_communica.zip` (modified 30-12-2026 09:34). The firmware is fixed and is not changed by this document.

Do not change anything outside the items below. The proof check, the secret check, the release order, the status words and the reply length already match the firmware and are verified.

## Closure requirement

The configuration part is to be closed on 30-12-2026. The three changes in section 1, section 3 and section 4 are required for that closure. The change in section 2 is a test only. Section 5 lists items that are not changes.

The list of changes in this document is final. No further configuration mismatches will be added to it for the closure of 30-12-2026.

Closure is confirmed when:
1. The three changes are made in the app.
2. The tests in section 6 pass.
3. The result is reported in writing to the project on 30-12-2026.

The settings part is not part of this closure and is not affected by this document.

---

## 1. Blank Receiver shows zero as its number

**Status:** done. PR #188, merged (main `e0a5793`).

**Problem.** A Receiver that is not configured yet sends `00000000` as its number. The app shows it as `RX-00000000`, which looks like a faulty unit.

**Example.** A technician opens the Receiver settings for a new unit. The title reads `RX-00000000`, but the unit is simply blank and advertises SILRX.

**Where.**
- `lib/features/ble/rx_control_screen.dart`, line 156
- `lib/features/customers/receiver_config_screen.dart`, lines 322-328

**Current code, rx_control_screen.dart line 156:**
```dart
trailing: Text(st.rxUid),
```

**New code, rx_control_screen.dart line 156:**
```dart
trailing: Text(st.rxUid == '00000000' ? 'not configured' : st.rxUid),
```

**Current code, receiver_config_screen.dart lines 322-328:**
```dart
subtitle: _rxUid == null
    ? widget.device.platformName
    : 'RX-$_rxUid',
```

**New code, receiver_config_screen.dart lines 322-328:**
```dart
subtitle: _rxUid == null
    ? widget.device.platformName
    : _rxUid == '00000000'
        ? '${widget.device.platformName} - not configured'
        : 'RX-$_rxUid',
```

**Result.** A blank Receiver shows `SILRX - not configured`. A configured one shows `RX-50000007` as before.

**Why.** Only the display changes. Commands already refuse `00000000` (`rx_frames.dart` lines 148-154), so nothing else needs to change.

---

## 2. "Reset again" after a Gateway reset: test only

**Status:** no code change. Bench test 2 and 2b pending.

**Checked.** In `lib/features/devices/device_service_screen.dart`, the messages at lines 499 and 507 appear only when a serial or a number is still held after the reset check. When both Gateway copies are clear, the code takes the normal success path and does not show them.

**Action.** No code change. Run the test in section 6 to confirm.

---

## 3. "Do not send it again" message on a repeated set

**Status:** not applied. The new text here conflicts with the A4 change in PR #187 (it brings back the Reset Device step, which cannot clear a record the check reads as blank). Awaiting decision on the wording.

**Problem.** On a repeated set the message says "do not send it again", and it sits next to the Reset step. It should be clear that the technician clears the device first, and that "do not send again" applies only if clearing fails.

**Example.** A repeater's record cannot be read on check. The technician reads "do not send it again" and does not know whether to clear, or to stop.

**Where.** `lib/ble/config_link.dart`, lines 189-197.

**Current code:**
```dart
throw const MappingException(
  'The device holds a record the check cannot read. Clear the '
  'device (Reset Device), then configure it again. If the clear '
  'does not work, tell the support team; do not send it again.',
);
```

**New code:**
```dart
throw const MappingException(
  'The device holds a record the check cannot read. Clear the '
  'device (Reset Device) first, then configure it again. If the '
  'clear does not work, tell the support team and do not send the '
  'details again.',
);
```

**Why.** The order is now clear: clear first, and stop only if the clear fails.

---

## 4. Repeater silent after its 3-minute window: new message

**Status:** done. PR #188, merged (main `e0a5793`). Uses `device.name` (`^SILRP`) instead of `identity.deviceType`, which is not in scope in `_exchange`.

**Problem.** A configured repeater answers configuration frames only for 3 minutes after power-on. After that it gives no answer, and the app shows only "No answer from the device. Send again.", so the technician thinks the repeater is faulty.

**Example.** A repeater has been running for hours. The technician checks it, gets no answer, and sends again for nothing. With the new message, the technician switches the repeater off and on, and checks within 3 minutes.

**Where.** `lib/ble/config_link.dart`, line 394.

**Current code:**
```dart
throw const MappingException('No answer from the device. Send again.');
```

**New code:**
```dart
throw MappingException(
  identity.deviceType == 'repeater'
      ? 'The repeater answers configuration only for 3 minutes after it is '
            'switched on. Switch it off and on, then try again within 3 minutes.'
      : 'No answer from the device. Send again.',
);
```

**Check first.** The `identity` value and its `deviceType` must be in scope at line 394. If they are not, pass the device type in as a parameter from the caller. The value `'repeater'` is the same one the app already uses (`device_activation.dart`, `_typeCode`, which maps `'repeater'` to `RP`).

---

## 5. Items that are not changes

- **Mismatch branches (`config_link.dart` lines 134 and 247): do not remove.** Repeaters and Gateways do send `mismatch`, so these branches are needed.
- **Proof, secret check, release order, status words, reply length (MTU 162):** verified; no change.
- **Replace path (`device_service_screen.dart` lines 382 and 587):** it writes the server's details, so the proof comes from the server. Verified; no change.

---

## 6. Tests to run after the change

**Status:** `flutter test` passes (498 pass, 8 skipped). Bench tests 1a, 1b, 2, 2b, 3, 4, 4b not yet run.

| No | Test | Expected result |
|---|---|---|
| 1a | Open the settings of a blank Receiver (number `00000000`) | Title shows `SILRX - not configured` |
| 1b | Open the settings of a configured Receiver (number `50000007`) | Title shows `RX-50000007` |
| 2 | Gateway with two copies: press Reset once; both copies clear | Shows the cleared result, no "Reset again" |
| 2b | Gateway with one copy still held after the reset check | Shows "The device still holds serial number ... Reset again to clear it." |
| 3 | Repeated set, record cannot be read, clear works | Message says to clear first; "do not send" only if the clear fails |
| 4 | Repeater configured, switched on more than 3 minutes ago, check sent | Shows the 3-minute power-cycle message |
| 4b | Transmitter silent | Still shows "No answer from the device. Send again." |

---

## 7. Not in the app change list

- **JSON key names** (`enc_uid`, `proof`, `lic_start`, `lic_end`): the server team confirms them from the server code.
- **Server items S1 to S11:** the server team confirms them from the server code.
