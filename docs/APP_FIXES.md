# App fixes

What the app team must fix, what is already done, and what waits for another team or a decision. Basis: app `main` at `c7ac29e` (app code changed by PR #99 since `fe04099`). Requests to the firmware and server teams are in [FIRMWARE_SERVER_REQUESTS.md](FIRMWARE_SERVER_REQUESTS.md); the combined tracker is [OPEN_ISSUES.md](OPEN_ISSUES.md).

## Done (merged)

| PR                 | Fix                                                                                     | Where                                                                                           |
| ------------------ | --------------------------------------------------------------------------------------- | ----------------------------------------------------------------------------------------------- |
| #84                | START not disabled for stop hold or a full tank                                         | `lib/features/ble/rx_control_screen.dart`                                                       |
| #84                | Level hidden while the pump is switched                                                 | `rx_control_screen.dart` (about line 167)                                                       |
| #84                | Mismatched device cleared with the server identity on Reset                             | `lib/ble/config_link.dart` (`clearIdentity`), `lib/features/devices/device_service_screen.dart` |
| #84                | A 404 with code `device_reset` stops the change                                         | `lib/features/devices/give_life_screen.dart` (`_heldState`)                                     |
| #84                | History keeps one point per time                                                        | `lib/data/providers.dart` (`historyProvider`)                                                   |
| #84                | Receiver settings note when values come from the stored profile                         | `lib/features/customers/receiver_config_screen.dart`                                            |
| #85                | `wrong_device` after a mismatch raises the mismatch error                               | `lib/ble/config_link.dart`                                                                      |
| #85                | Reset lists the blank name of the type; cleared only when it reports a mismatch         | `device_service_screen.dart` (`_blankName`)                                                     |
| #85                | Give Life stays on screen while the success report is pending                           | `lib/features/devices/give_life_screen.dart` (`canPop`)                                         |
| #85                | Give Life mismatch says "Use Reset Device with the serial number on the label"          | `give_life_screen.dart` (`_readOrMismatch`)                                                     |
| #85                | Refusal texts: belongs to a customer or dealer; remove it from the tank first           | `lib/ble/device_activation.dart`, `device_service_screen.dart`                                  |
| #85                | Settings busy text: pump running or stop hold                                           | `lib/core/result_texts.dart`                                                                    |
| #85                | Send dialog says profile values can be older than the last save                         | `receiver_config_screen.dart`                                                                   |
| #88                | `DeviceMismatch` text no longer says the device cannot be cleared                       | `lib/ble/device_mapping.dart`                                                                   |
| #93                | Gateway checksum tests; shared-Gateway note on the site screen                          | `test/ble_config_test.dart`, `lib/features/customers/site_config_screen.dart`                   |
| #99                | Re-issue sends the old serial as `previous` (`{sl_no}`)                                 | `lib/features/devices/device_service_screen.dart`, `lib/data/auth_repository.dart`              |
| #91-#98, #100      | Docs: team requests, detailed report, Gateway items, stale docs, reports, open items v3 | `docs/`                                                                                         |
| #86, #87, #89, #90 | Docs: mismatch reports, open issues, stale docs, Gateway answers                        | `docs/`                                                                                         |

## Open, app can fix without another team

### A-7. Gateway checksum in app tests (done)
- **Needs:** D-6 (use the Gateway vector in app tests).
- **Do:** build the 11-field and 12-field Gateway `$1,config` frames from the vector values and assert the CRC32C checksums `03247B67` and `39B1D7C1`. The app's frame builder is `configSetFrame` in `lib/ble/config_frames.dart`; `crcHex` is the CRC32C helper.
- **Test file:** `test/ble_config_test.dart`.
- **Note:** the proof is server-computed, so assert it only as a passed-in value.

### A-8. Shared Gateway note (done; text fixed)
- **Needs:** D-8 (keep sharing).
- **Done:** the sharing note on the site screen (`lib/features/customers/site_config_screen.dart`, about line 624) now says a Gateway sends readings to one Receiver only, and a second tank's Receiver does not get readings yet.
- **Where the rule lives:** `shareableFor` in `lib/data/customers.dart` (about line 208).

### A-9. Manual checks for PRs #84 and #85
- **Do:** run on a Receiver and a production phone:
  - START during stop hold and at a full tank: the Receiver's answer is shown.
  - Restart during a pump run: "The Receiver is busy: the pump is running or in stop hold. Restart when it is idle."
  - Settings write during stop hold: "The Receiver is busy: the pump is running or in stop hold. Try again shortly."
  - Reset with a repeater that has lost its own copy: it is listed by its blank name and cleared only after its mismatch.
  - Give Life with a pending report: Back is blocked until the report is sent.

### A-14. Unsent success report lost on leave (done)
- **Done:** a success report the server did not get is kept on the phone (`PendingReportStore` in `lib/data/given_devices.dart`) and sent the next time Give Life opens (`_resendPending` in `give_life_screen.dart`). The leave dialog says so. Not tested on a device.
- **Test:** full suite only; no new test for the resend path yet.

### A-15. Gateway result code 2 text (done)
- **Done:** `gatewayResultText` in `lib/core/result_texts.dart` shows the server `reply.text`, or the Gateway table. Code 2 there is "The Gateway's sender list is full.", not "Tank is full" (the Receiver meaning). Test: `test/gateway_result_text_test.dart`.
- **Now:** the app sends no Gateway commands yet, so no screen calls it. Use it when one does.

### A-3 (server reply, 24-12). `device` key on reset and replace (fix in PR #121, open)
- **Correction:** the server does not ignore `device`; it requires `device.sl_no`. The app sent only `date_time` (and `bt_address` for replace), so both calls returned 400. Fixed in PR #121: sends `device: {"sl_no": <serial>}`. Test: `test/http_contract_test.dart`.
- **Note:** this A-3 is the server team's item. It is not the A-3 in `OPEN_ISSUES.md` (mismatch text for other callers).

## Open, blocked by another team

### A-1. Re-issue passes no old serial (done)
- **Done:** the re-issue button passes the checked serial to Give Life (`GiveLifeScreen(previousSerial:)`). The create sends `previous: {sl_no}` on `recreate-device/` (`lib/data/auth_repository.dart`). Test: `test/http_contract_test.dart`.
- **Where (before PR #99):** `lib/features/devices/device_service_screen.dart` (about line 602) opened `GiveLifeScreen()` with no argument.
- **Test:** `test/http_contract_test.dart` checks the `sl_no`-only body.

### A-2. Settings save sends profile-read values (run limit fixed)
- **Firmware still open:** F-3 (profile read returns the active values).
- **Done:** a run limit write now sends the pump mode and starter pulse shown on the Receiver screen (`runRxProfile(pump:)`, `profileBodyWith` in `lib/ble/rx_profile.dart`) and the body checksum is made again (`crc32Ieee`, zlib CRC-32; the server refuses a wrong one). The dialog says so. Test: `test/rx_profile_pump_test.dart`.
- **Now:** the send dialog warns that values can be old (`receiver_config_screen.dart`, about line 145).

### A-5. Vector tests for the TX, repeater and Receiver (done)
- **Done:** 12-field and 11-field checksums for TX, repeater and Receiver from the firmware answers part 4. Test: `test/receiver_vectors_test.dart`.

### A-4. Level hidden during a run
- **Blocked by:** F-5 (true level in a status frame), or decision D-3.
- **Now:** the level is hidden during any pump run or stop hold (`rx_control_screen.dart`, about line 167).
- **Decision:** D-3, keep it hidden (safe), or show it when not stopping.

### A-12. Child user can reach the Ack button (done)

- **Now:** child users see the Home tab only (`lib/features/home/home_shell.dart`, lines 96–98). The Ack button in `lib/features/alerts/alerts_screen.dart` (trailing when `a.active && !a.acked`) has no role check.
- **Done:** D-11 = no. The Ack button is hidden for `childUser` (`lib/features/alerts/alerts_screen.dart`, `canAck`). Test: `test/alerts_ack_role_test.dart`.

### A-13. Password change at first sign-in

- **Now:** not built. Customers sign in with email and OTP only (PR #109), so this applies only if D-12 keeps the emailed password. A new owner or family member gets an emailed password (audit 24-12).
- **Blocked by:** D-12.
- **Do:** if D-12 is yes, the server adds a flag and the app adds a "choose a new password" step after first sign-in.

## Decisions for the app team

| #    | Decision                                                   | Affects |
| ---- | ---------------------------------------------------------- | ------- |
| D-3  | Level hidden during a run: keep, or show when not stopping | A-4     |
| D-4  | Send dialog enough until F-3                               | A-2     |
| D-6  | Gateway checksum in app tests                              | A-7     |
| D-8  | Keep sharing a Gateway, with a note                        | A-8     |
| D-11 | Family member acknowledges alerts (A-12): no               | A-12    |
| D-12 | Password change at first sign-in (A-13)                    | A-13    |

## Not app work

- F-1, F-2, F-3, F-4, F-5, F-6, F-7, F-8 (firmware), S-1, S-2, S-3 (server): see [FIRMWARE_SERVER_REQUESTS.md](FIRMWARE_SERVER_REQUESTS.md).
