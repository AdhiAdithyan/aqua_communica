# Bluetooth

This document describes the Bluetooth code of the AQUA COMMUNICA app as it is in the code now. It covers the Receiver link (status, pump commands, run limit, pump mode, Wi-Fi and restart), the production identity link used by Give Life To Device, Reset Device and Replace Device, device mapping, the nearby scan, and label printing.

All facts come from these files (paths relative to the repository root):

- `lib/ble/rx_frames.dart`: STATUS (AQRS), RESULT (AQRA), COMMAND (AQRC) and profile and Wi-Fi frame checks.
- `lib/ble/rx_link.dart`: GATT service and characteristic UUIDs, connect rules, the signed pump command.
- `lib/ble/rx_profile.dart`: run limit write (AQRP), restart (AQRC 0x30).
- `lib/ble/rx_config.dart`: pump mode and starter pulse (AQRC 0x03).
- `lib/ble/wifi_setup.dart`: Receiver Wi-Fi settings (AQRW, command 0x11).
- `lib/ble/config_frames.dart`, `lib/ble/config_link.dart`: production identity text frames and the link that sends them.
- `lib/ble/device_activation.dart`, `lib/ble/device_mapping.dart`: activation types, created devices, write and confirm, mapping.
- `lib/ble/tx_scanner.dart`: classification of nearby advertisements.
- `lib/core/result_texts.dart`: result code texts.
- `lib/features/ble/`: Nearby and Receiver control screens.
- `lib/features/customers/receiver_config_screen.dart`, `lib/features/customers/receiver_wifi_screen.dart`: Receiver settings and Wi-Fi screens.
- `lib/features/devices/`: Give Life To Device, Reset and Replace, printing screens.
- `lib/data/label_printer.dart`, `android/app/src/main/kotlin/in/co/softland/aqua_communica/BluetoothPrinter.kt`, `android/app/src/main/kotlin/in/co/softland/aqua_communica/MainActivity.kt`: label printing.

The app holds no signing key. Every signed frame is built by the server and written to the device unchanged.

## 1. Bluetooth library and licence

Bluetooth uses `flutter_blue_plus`. `AppConfig.bleLicense` is `License.commercial` (`lib/core/config.dart`). The Receiver and configuration links call `device.connect(license: AppConfig.bleLicense, ...)`.

## 2. Receiver GATT service

Defined in `RxLink` (`lib/ble/rx_link.dart`).

| Item | UUID | Use | Required |
| --- | --- | --- | --- |
| Service | `843c86a9-f215-4e9f-8ac9-a019bba5bb9b` | AQUA Receiver phone service | Yes |
| STATUS | `843c0001-...` | Read and notify, 32-byte AQRS | Yes |
| COMMAND | `843c0002-...` | Write, 32-byte AQRC | Yes |
| RESULT | `843c0003-...` | Notify, 12-byte AQRA | Yes |
| Profile | `843c0004-...` | Read 26 bytes, write 64-byte AQRP | No (older firmware may not have it) |
| Wi-Fi | `843c0007-...` | Write, 178-byte AQRW | No (older firmware may not have it) |

All UUIDs above share the suffix `-f215-4e9f-8ac9-a019bba5bb9b`. `connect()` in `RxLink` finds the service and characteristics. It throws `FrameException` when the service or one of the required characteristics is missing. It turns on notifications for STATUS and RESULT. The Profile and Wi-Fi characteristics are looked up as optional; `writeProfile` and `writeWifi` throw a `FrameException` when the characteristic is absent ("Update its firmware" for Wi-Fi).

## 3. Frames

All multi-byte integers are little-endian. Byte offsets are zero-based.

### 3.1 AQRS: STATUS, 32 bytes

Parsed by `RxStatus.parse` (`lib/ble/rx_frames.dart`). The length must be 32, bytes 0 to 3 must be `AQRS`, and byte 4 (version) must be 1. Other versions raise `FrameException` ("update the app"). In the screen streams (`parseStatusStream`) a bad notify is skipped and the stream goes on.

| Bytes | Field | Notes |
| --- | --- | --- |
| 0-3 | Magic `AQRS` | |
| 4 | Version | Only 1 is accepted |
| 5 | State code | Index into `rxStates`: 0 BOOT_SAFE, 1 UNPROVISIONED, 2 WAIT_FRESH, 3 NORMAL, 4 COMM_LOSS, 5 SENSOR_FAULT, 6 STORAGE_FAULT, 7 OTA, 8 RETIRED. Other values show as `UNKNOWN(n)` |
| 6 | Flags | Bit 0 fresh, bit 1 pump running, bit 2 pump stopping, bit 3 storage fault |
| 7 | Relays | Bits 0 to 3 are the level relays R1 to R4 (25, 50, 75, 100 %); bit 4 is flow |
| 8-11 | Receiver UID | Shown as 8 capital hex digits (`rxUid`) |
| 12-15 | Transmitter UID | `txUid` |
| 16-19 | Data age in seconds | 0xFFFFFFFF means no fresh record since boot (`dataAgeS` is null) |
| 20 | Transmitter status byte | `txStatusByte` |
| 21 | Battery percent | 255 means unknown (`battPct` is null) |
| 22-23 | Pump seconds left | `pumpLeftS` |
| 24-31 | Challenge | 8 bytes, sent to the server for signing |

`level` is null unless the fresh bit is set. Otherwise it is 100, 75, 50 or 25 from the highest relay bit, or 0 when no level relay is set. `flow` is relay bit 4.

A Receiver with UID `00000000` has no number. `checkedRxUid` (in `lib/ble/rx_frames.dart`) refuses it before any signed command is requested.

### 3.2 AQRA: RESULT, 12 bytes

Parsed by `RxResult.parse`. Bytes 0-3 are `AQRA`. The app reads:

| Bytes | Field |
| --- | --- |
| 5 | Command code the result answers (`command`) |
| 6 | Result code (`result`, see section 6) |
| 8-9 | Pump seconds left (`pumpLeftS`) |

Byte 4, byte 7 and bytes 10-11 are not read as a RESULT field. Bytes 10 and 11 are read only for a CONFIG result (see 3.6).

`isResultFor(v, cmd)` decides whether a notify answers a command. It accepts a frame whose command byte equals `cmd`. It also accepts a refusal with command byte 0 and a non-zero result: the Receiver sends that for a frame it could not read (BAD_FRAME). Results of other commands, such as an automatic stop or an earlier STOP, are ignored by every caller.

`isRestartUnsupported(r)` is true when a restart answer has command 0. The app then reports that the firmware is older than 1.2.1.

### 3.3 AQRC: COMMAND, 32 bytes

The app does not build AQRC frames. `api.bleCommandFrame` asks the server (section 4) and gets back 32 bytes. `checkCommandFrame` checks length 32, magic `AQRC`, and that bytes 8-11 hold the Receiver UID. Only then is the frame written unchanged. The rest of the layout (command, arguments, MAC) is built and checked by the server and is not in the app code.

Command codes (`RxCmd` in `lib/ble/rx_frames.dart`, `rxCmdProfile`, `rxCmdWifi`, `rxCmdConfig`):

| Code | Name | Use |
| --- | --- | --- |
| 0x01 (1) | `RxCmd.pumpStart` | Start the pump |
| 0x02 (2) | `RxCmd.pumpStop` | Stop the pump |
| 0x03 (3) | `rxCmdConfig` (`lib/ble/rx_config.dart`) | Pump mode and starter pulse. Arguments: `arg1` = mode bits, `arg2` = pulse seconds |
| 0x10 (16) | `rxCmdProfile` (`lib/ble/rx_profile.dart`) | Run limit write, via the Profile characteristic (AQRP) |
| 0x11 (17) | `rxCmdWifi` (`lib/ble/wifi_setup.dart`) | Wi-Fi settings, via the Wi-Fi characteristic (AQRW) |
| 0x30 (48) | `RxCmd.restart` | Restart the Receiver. The code comment says it is signed by the server and is for writer roles only |

The restart can also be sent from the Receiver control screen through `runPumpCommand` (8-second timeout). The config screen uses `restartRxReceiver` (5-second timeout, no read-back).

### 3.4 AQRP: Profile, 64 bytes, and the 26-byte profile read

Written frame: 64 bytes, bytes 0-3 `AQRP`, bytes 8-11 Receiver UID. `checkProfileFrame` checks both. The server builds the frame from the 24-byte profile body that the app sends as hex (`profile.sublist(2)`).

Profile read (characteristic 843c0004): 26 bytes.

| Bytes | Meaning |
| --- | --- |
| 0 | Source |
| 1 | Restart needed |
| 2 | Profile version, must be 1 |
| 2-25 | Active profile body |

Inside the body (`body[n]` is read byte `n + 2`):

- body[3] bits 0 and 1: mode bits. Bit 0 is START_HOLD (hold the start contact for the whole run). Bit 1 is STOP_UNTIL_START (keep the stop contact closed until the next start). See `RxConfig.fromProfile`.
- body[14]: starter pulse, 1 to 10 seconds.
- body[15] (read byte 17): auto-stop run limit in minutes, valid range 1 to 60. See `runLimitFromProfile`.
- body[20-23]: CRC-32 (IEEE, zlib polynomial 0xEDB88320) of body[0-19], little-endian. `crc32Ieee` and `profileBodyWith` compute and place it. The app writes the body with its checksum recomputed; the server refuses a wrong one.

Note that the profile read shows the active profile. A stored write becomes active only after a restart, so right after a write the read still shows the old run limit (comment in `lib/ble/rx_profile.dart`).

### 3.5 AQRW: Wi-Fi settings, 178 bytes

`wifiFrameLen` is 178 (`lib/ble/rx_frames.dart`). `checkWifiFrame` checks length 178, magic `AQRW` at bytes 0-3, and the Receiver UID at bytes 6-9. The server builds the frame (`api.bleWifiFrame` expects 356 hex characters and also returns the peer Gateway UID). The field layout beyond the magic and UID is not in the app code.

### 3.6 CONFIG reply (AQRA for command 0x03)

`RxConfig.fromResult` reads bytes 10 (mode bits: bit 0 START_HOLD, bit 1 STOP_UNTIL_START) and 11 (pulse seconds). `runRxConfig` compares this read-back with the values sent. A result 0 with a different read-back throws `RxConfigMismatch` ("The receiver saved different settings - try again.").

### 3.7 AQRX: not a frame in the code

There is no AQRX frame in the app. The text "AQRX" appears only as an advertised name prefix:

- A Receiver with firmware 1.2.0 advertises `AQRX-<uid>` (comment A-14). It has no set-up service, so `ConfigLink.scan` skips it, and when no other device is found it raises "This Receiver has old firmware. Update it first." (`lib/ble/config_link.dart`).
- `NearbyDevice.isReceiver` (`lib/ble/tx_scanner.dart`) treats `AQRX-` as a Receiver name, together with `SILRX` and `AQUA-RX`. A Receiver with management off advertises `AQUA-RX`.

Refusals from the Receiver are AQRA frames with a result code (section 6), not AQRX frames.

## 4. Keyless signing flow

The app holds no key. For a signed command it sends the Receiver's current challenge to the server and writes back the frame that the server returns, unchanged.

Common steps for pump, CONFIG, run limit, restart and Wi-Fi (`lib/ble/rx_link.dart`, `rx_profile.dart`, `rx_config.dart`, `wifi_setup.dart`):

1. Read STATUS (843c0001) and parse AQRS. The receiver UID must not be `00000000`.
2. Ask the server with the UID and challenge:
   - pump start, stop, restart: `POST /devices/{rxUid}/ble-command` with `cmd`, `arg1`, `arg2`, `challenge` (hex) and an `Idempotency-Key` header (`bleCommandFrame` in `lib/data/aqua_api.dart`). The response must be 32 bytes.
   - run limit: `POST /devices/{rxUid}/ble-profile` with the profile body and challenge. The response is 64 bytes plus `autoStopMin`.
   - Wi-Fi: `POST /devices/{rxUid}/ble-wifi` with challenge, SSID, password, addresses and port. The response is 178 bytes plus `peerUid`.
3. Check the returned frame (`checkCommandFrame`, `checkProfileFrame` or `checkWifiFrame`).
4. Start listening for the RESULT notify that answers this command (`isResultFor`). Listen before the write so a fast answer is not missed.
5. Write the frame unchanged to the command, profile or Wi-Fi characteristic. Writes use `withoutResponse: false` and `allowLongWrite: true`.
6. Wait for the RESULT with the timeout for that command (section 5).
7. If the result is 4 or 5 (BAD_AUTH or BAD_CHALLENGE) on the first attempt, the challenge has moved on. The app runs the whole flow again once: it reads STATUS again, gets a new challenge, and sends a new request with a new `Idempotency-Key`. A second 4 or 5 is returned as the result.
8. For the pump command, read STATUS again after the RESULT. The challenge changes after each command. If that read fails, the last known status is returned, so the RESULT is not turned into an error.

HTTP retries inside one signing request keep the same `Idempotency-Key` (see `docs/API.md` and the client retry rules). A new challenge always gets a new key.

Timeouts:

- Pump start or stop (`runPumpCommand`): 8 seconds. If no RESULT arrives, the app reads STATUS and reports "The pump is running" or "not running", because the frame may already have started the pump.
- Run limit (`runRxProfile`): 5 seconds. A timeout says the limit may have been saved and asks the user to read the Receiver before changing it.
- CONFIG (`runRxConfig`): 5 seconds. A timeout says the settings may have been saved.
- Restart (`restartRxReceiver`): 5 seconds. The RESULT comes first; the Receiver restarts about one second later and the link drops, so there is no read-back.
- Wi-Fi (`runWifiSetup`): 8 seconds. A timeout says the Wi-Fi settings may or may not be saved and asks the user to send them again.

## 5. Commands on screen

| Screen | Function | Command |
| --- | --- | --- |
| `lib/features/ble/rx_control_screen.dart` | `_pump(RxCmd.pumpStart)`, `_pump(RxCmd.pumpStop)`, `_pump(RxCmd.restart)` | 0x01, 0x02, 0x30 through `RxLink.pump` (`runPumpCommand`) |
| `lib/features/customers/receiver_config_screen.dart` | Pump mode and starter pulse | 0x03 (`runRxConfig`) |
| same | Write site's run limit | 0x10 (`runRxProfile`) |
| same | Restart | 0x30 (`restartRxReceiver`) |
| `lib/features/customers/receiver_wifi_screen.dart` | Send Wi-Fi settings | 0x11 (`runWifiSetup`) |

Pump mode and starter pulse: `RxConfig` has `startHold` (default false), `stopUntilStart` (default false) and `pulseS` (default 2, valid 1 to 10). `modeBits` is value 1 for start hold (bit 0) plus value 2 for stop-until-start (bit 1). Invalid pulse values throw `ArgumentError`.

Run limit and restart on the config screen change the stored profile. The run limit becomes active only after a restart. The profile write sends the pump mode and pulse on the same screen with it (`profileBodyWith`).

Wi-Fi (`WifiSettings`, `lib/ble/wifi_setup.dart`): the client checks the SSID is 1 to 32 bytes (UTF-8), the password is 8 to 63 printable ASCII characters, and the port is 1024 to 65535. The server has the last word. The password is used for one signed frame and not kept. The Gateway address and port are sent as the peer; the peer UID returned by the server is shown after success.

Receiver control screen (`lib/features/ble/rx_control_screen.dart`): `_connect` connects, reads STATUS, and refuses a Receiver whose UID is not the site's registered Receiver (`siteRxUid`). Status updates are streamed. In `nearby_screen.dart`, a Receiver opens this screen only when the user has `canControlPumps`; the screen's own buttons are the start, stop and restart commands above.

## 6. RESULT codes and texts

Texts come from `lib/core/result_texts.dart`. Bluetooth results use `receiverResultText`, which covers codes 0 to 12 and defers to `resultText` for 0 to 8. The server command API uses `resultText` for its own results.

| Code | Text on Bluetooth (`receiverResultText`) | Notes |
| --- | --- | --- |
| 0 | OK. For Wi-Fi: "Wi-Fi settings saved on the receiver." | |
| 1 | No fresh level data | |
| 2 | Tank is full | On a Receiver, 2 is FULL |
| 3 | Depends on command: for restart, "The Receiver is busy: the pump is running or in stop hold. Restart when it is idle."; for settings, "The Receiver is busy: the pump is running or in stop hold. Try again shortly."; otherwise "Pump is in stop hold, try later" | |
| 4, 5 | Security check failed, try again | Retried once by the signing flow |
| 6 | Pump is not running | |
| 7 | Command was not understood | |
| 8 | Wrong receiver | |
| 9 | Settings out of range | |
| 10 | The Receiver could not save. Try again. | |
| 11 | Settings out of range (for Wi-Fi: "The receiver refused the Wi-Fi settings. Check the name, password and addresses.") | On a Receiver, 11 is BAD_SETTINGS (comment in `receiverResultText`). The `resultText` text for 11 ("Command expired, or the device clock is not set") applies to server results only |
| 12 | This Receiver firmware does not support that command. | |
| other | "Unknown result (n)" | Code 13 is not in `receiverResultText`, so it shows as "Unknown result (13)" on Bluetooth. `resultText` has a text for 13 ("The command values are not accepted."), but the Bluetooth path does not reach it. Code this as a finding if 13 is used by firmware. |

Notes:

- The comment in `receiverResultText` says codes 12 and 13 are not sent by firmware v1.2.1. Code 12 is handled; code 13 is not.
- Gateway result codes (`gatewayResultText`) are defined in `lib/core/result_texts.dart` but no caller uses them in the app (see section 11).

## 7. Connect rules and lost link

Receiver link (`RxLink.connect`, `lib/ble/rx_link.dart`):

- Connects with `device.connect(..., mtu: null, timeout: 20 s)`.
- On Android it asks for MTU 247 once; a failure is ignored ("frames also go as long writes and reads at the default size").
- A `FrameException` (not an AQUA Receiver) stops at once without a second try.
- Any other failure drops the link, waits 1 second and tries once more. Each try has a 20-second timeout.
- `disconnect()` sets a flag so no further connect attempt runs after the screen closes.

Configuration link (`BluePort.connect` and `ConfigLink._connect`, `lib/ble/config_link.dart`):

- Connects with a 20-second timeout, twice in total, with a 1-second wait and a drop before the retry. A `MappingException` is not retried. After the second failure the text is "Could not reach <name>. Stand close to it and try again." A configured transmitter (name `SILTX...`) adds a note about the 2-minute window or holding SW1 for 3 seconds.
- On Android, `BluePort` asks for MTU 247 up to twice and needs at least 162 bytes (`configReplyMtu`). A smaller agreed size stops with "Stand closer and try again" or "Turn Bluetooth off and on, then try again".
- Missing configuration service or characteristics raise a `MappingException` ("This device has no configuration service").

Lost link:

- `RxLink.lost` fires when the connection state becomes disconnected. `RxControlScreen` and the config screens listen to it and show `bleLostText` ("The Bluetooth link to the receiver was lost. Move closer and reconnect.") with a Reconnect button.
- The Reconnect action calls `_connect` again, which cancels the old listeners first.
- Connect failures on screen are shown with `bleConnectError` (`lib/features/common/widgets.dart`): a `FrameException` shows its own message; anything else shows "Could not connect to the receiver. Move closer, check that it has power, and try again."
- Command failures on screen use `bleErrorText` in the same file.

## 8. Nearby scan and advertisement classes

`lib/ble/tx_scanner.dart` classifies each scan result:

- Manufacturer data for company `0x2ED0` (Origin24, `companyAqua`) is decoded with `Origin24.fromBytes` from the `aqua_codec` package. A decode error keeps the device with an error message.
- Manufacturer data for company `0x01D9` (`companyLegacy`) marks an old transmitter (`legacy`), decoded by the previous app only.
- Other devices are kept only when their name is a Receiver name (`SILRX`, `AQRX-` or `AQUA-RX`).

The Nearby screen (`lib/features/ble/nearby_screen.dart`) waits for the adapter to be on (3 seconds) and scans for 20 seconds. Tapping a Receiver opens `RxControlScreen`.

`ConfigLink.scan` (`lib/ble/config_link.dart`) scans for 8 seconds and keeps devices whose name starts with the type's Bluetooth name (`bleNameMatches`). It sorts nothing; the screen sorts by signal strength.

## 9. Production identity link (Give Life, Reset, Replace)

### 9.1 Activation link selection

`activationLinkProvider` and `deviceLinkProvider` in `lib/data/providers.dart`:

- With the demo login (`USE_FAKE_DATA` and `USE_FAKE_AUTH`): `DummyActivationLink` (never talks to a device; it is demo data).
- Otherwise, when `AppConfig.bleConfig` is true (`BLE_CONFIG`, default true): `ConfigLink()`.
- Otherwise: `UnavailableActivationLink`, which throws a `MappingException` on scan and every other call.

`--dart-define=BLE_CONFIG=false` makes the Give Life screen stop at the scan. The server must send `enc_uid`, a 16-character serial and a 9-character Bluetooth name before a create is made. Otherwise a create uses up a number that cannot be sent (comment in `lib/core/config.dart`).

### 9.2 Configuration text frames

Service and characteristics (`lib/ble/config_frames.dart`):

- Service `843c5052-f215-4e9f-8ac9-a019bba5bb9b`.
- Write `843c3001-...` (text frames out, ASCII).
- Reply `843c3002-...` (notify, one reply per notify, trimmed).

Frames:

- Check: `$0,config_check#`.
- Set: `$1,config,<enc_uid>,<serial>,<bluetooth name>,<secret>,<licence start>,<licence end>,<flag>,<set time>,<proof>,<CRC32C>#`. The licence start and end are UTC seconds. The proof is 24 capital hex digits from the server.
- Clear: `$2,config_clear,<uid>,<serial>,<CRC32C>#`.

The checksum is CRC32C (Castagnoli, polynomial 0x82F63B78 reflected) over the text up to and including the comma before it, written as 8 capital hex digits (`crcHex`). `configured` and `cleared` replies carry the same checksum as their last field; `ConfigReply.checksumOk` is false when it does not match, and the command is asked again once.

`enc_uid` is the UID XOR the first 4 bytes of HMAC-SHA-256 keyed with the secret bytes over the serial text (`encryptUid`). The app does not call `encryptUid`: the server sends `enc_uid`, and the app passes it on. `encryptUid` exists only in `config_frames.dart`.

Reply statuses by command:

- Check (`$0`): `not_configured`, `configured` (fields: uid, serial, name, secret, licence start, licence end, flag, set time), `mismatch`, `store_failed`, `format_error`.
- Set (`$1`): `saved` (must echo the UID and serial), `already_configured`, `checksum_error`, `format_error`, `store_failed`, `busy`.
- Clear (`$2`): `cleared` (must echo the UID and serial), `not_configured`, `wrong_device`, `format_error`, `store_failed`, `checksum_error`, `busy`.

Reply timeouts (`timeoutFor`): 3 seconds for transmitter and Receiver, 6 seconds for repeater and Gateway, chosen by the Bluetooth name. A configured repeater answers configuration only for 3 minutes after power-on (`FR2_PC_CONFIG_WINDOW_MS`); the app says so. A lost or damaged reply is asked once more with the same frame. A `busy` reply waits 1 second and is asked once more.

### 9.3 Field rules before a set is sent

`ConfigLink._setFrame` checks every field and sends nothing when one is wrong:

- Device type maps to a code: transmitter `TX`, repeater (and `repeater_l1`, `repeater_l2`) `RP`, gateway `GW`, receiver `RX`.
- `enc_uid` is present and 8 hex digits.
- Serial: 16 characters, `YYYYMM` then type code then 8 digits. Regex `^\d{4}(0[1-9]|1[0-2])(TX|RP|GW|RX)\d{8}$`. Characters 6 and 7 must match the type code.
- Bluetooth name: `SIL`, type code, 4 digits (9 characters). Characters 3 and 4 must match the type code.
- UID: 8 hex digits. The first digit must match the type: TX 1, RP 2, GW 4, RX 5.
- Secret: 64 hex digits, not all `0` and not all `F`.
- Licence start and end must be present, the end must not be before the start, and both must fit in 0 to 4294967295.
- Licence flag must be 0 or 1.
- Proof must be 24 hex digits.

Set time: the first try for a serial number stores the current UTC time. A retry for the same serial reuses it (A-12), so a Gateway whose second chip failed can repair itself.

### 9.4 Write, confirm and read back

`ConfigLink.writeIdentity` sends the set and handles the answers:

- `saved` is accepted only when the echoed UID and serial match.
- `already_configured` reads the device. A blank read stops with the support text (the device holds a record the check cannot read); a read of the same identity counts as done; a different identity asks the user to clear or use Reset Device.
- `store_failed` followed by a `mismatch` on a check: the same set is sent once more with the same set time (Gateway second-chip repair).
- A write whose answer was lost is marked "maybe saved" (`_maybeSaved`); the next try reads the device first and does not send the set again if it already holds it.
- After a successful write the link waits `settle` (2 seconds) for the device to restart.

`writeAndConfirm` in `lib/ble/device_activation.dart`:

1. Writes the identity.
2. Scans again by Bluetooth name (`_afterRestart`). The unit at the written address is taken when it is still there; otherwise a single device with that name is accepted. Two or more blank units with the same name and no address match fail with "cannot be told apart".
3. Reads the identity back and compares it with `CreatedDevice.matches`.

Once the device has confirmed the write, a later failure throws `WrittenNotVerified`, so the caller keeps the number (the device may hold it).

`ConfigLink.clearIdentity` checks first. It then sends `$2` for the identity it found; after a `mismatch` it uses the server's identity when one is given, and raises `DeviceMismatch` when none is given. It waits `settle` after `cleared`. A `wrong_device` answer is an error.

## 10. Give Life To Device

Files: `lib/features/devices/give_life_screen.dart`, `lib/ble/device_activation.dart`, `lib/ble/config_link.dart`, `lib/data/auth_repository.dart`, `lib/data/given_devices.dart`, `lib/data/label_printer.dart`.

Role: production (`canRegisterDevices`).

Steps as the screen runs them:

1. Choose a type. Types come from `apk/device-types/` through `ActivationType.fromJson`; an item without `device_type` or `default_bt_name` is dropped.
2. Scan (`_scan`): `activationLinkProvider.scan(type.bluetoothName)`, sorted by signal strength. A later scan replaces an earlier result.
3. Choose a device and read it (`readIdentity`). `_heldState` decides whether the device already holds details. A device with details is cleared before it gets a new number, after the user confirms the change.
4. Create (`authRepository.createDevice`): `POST apk/create-device/` for a new device, or `POST apk/recreate-device/` with the previous details when the device holds a number that the user confirmed. The screen keeps the created identity on the phone before the write (`_keepCreate`), so an app closed during the write still has the number. A create that may have reached the server is not sent again from the screen (`_createUncertain`).
5. Write and read back (`writeAndReadBack`), see section 9.4.
6. On a failure that is not `WrittenNotVerified`, the unused number is removed from the server (`_removeUnusedNumber`) and forgotten on the phone. A replaced device keeps its owner and tanks for the next hand-over.
7. Save the device on the phone (`givenDeviceStoreProvider`, secure storage). A reset of an earlier number is marked ended (`GivenEnd.reset`).
8. Report the registration to the server (`reportRegistration`). A report that fails is kept on the phone (`PendingReportStore`) and sent again the next time Give Life opens (`_resendPending`).
9. Print the label (section 12), when a printer is set up.

Demo: with the demo login the screen shows that connection and devices are simulated (`activationLinkProvider.simulated`).

## 11. Device mapping (add a Transmitter, Repeater, Gateway or Receiver to a site)

Files: `lib/ble/device_mapping.dart`, `lib/data/customers.dart`, `lib/features/customers/site_config_screen.dart`.

`DeviceMapping.run`:

1. `checkDevice(serial)`: `POST apk/check-device-serial/` (`lib/data/customers.dart`). The server says whether the serial is free and gives its details. A registered type that does not match the chosen type (FR#1 and FR#2 both count as "repeater") stops the mapping.
2. `SiteDeviceLink.sendDetails`: scans for the device's Bluetooth name, reads the identity of each unit with that exact name, and accepts the one whose serial matches. It does not write anything; the mapping only confirms that the device holds the serial. A unit that cannot be read is remembered as the problem; another nearby unit may still match. If none matches, it reports "The device was not found nearby."
3. Save: `api.assignDevice` (`POST /sites/{siteId}/devices`), or `api.replaceDevice` when an old unit is being replaced. A 404 or 409 answer, or an offline answer, is followed by `isSaved`, which asks the server whether the save went through.

Timeouts: `DeviceMapping.deviceTimeout` is 60 seconds for the Bluetooth step. A device that confirms after the timeout is remembered (`_confirmed`), so a retry only tells the server.

The mapping sends no Bluetooth command. The unfinished "Bluetooth command" item in `CLAUDE.md` refers to this part. The demo uses `DummyDeviceLink` (2-second delay) only with the demo login.

Reset Device and Replace device (`lib/features/devices/device_service_screen.dart`) use the same activation link:

- Reset clears the device (`clearIdentity`), checks it is blank, and then calls `resetDevice` (`apk/reset-device/`). A Gateway may keep its other number after its own copy is cleared; that is not an error (A-6). Replaced devices nearby are cleared first (`_clearOldDevices`).
- Replace writes the identity from `apk/device-details/` to a blank device (`writeAndConfirm`) and keeps the written address and the confirmed unit on the phone (`PendingReplaceStore`) until the server knows about the replacement (A-11). The device must be blank first; a device that already has a serial is refused.

## 12. Label printing

### 12.1 Dart side

`lib/data/label_printer.dart`:

- `LabelPrinter` is the interface. `BluetoothLabelPrinter` is the only implementation. `supported` is `Platform.isAndroid`; on iOS printing is not offered.
- Method channel `in.co.softland.aquacommunica/device`: `allowBluetooth`, `bluetoothOn`, `pair` (address), `print` (address and bytes).
- Event channel `in.co.softland.aquacommunica/printers`: the search stream of found printers. A `location_off` error is shown as a message.
- The chosen printer is kept in secure storage under the key `aqua.printer`.
- `labelBytes(GivenDevice)` builds ESC/POS bytes for a 2-inch (58 mm) label: 32 columns (`labelColumns`), reset (ESC @), centre alignment, the serial, and the current details; then the previous details when the device had any.
- `send` throws `PrinterException` on failure; its `refused` flag is set for a refused connection.
- A `location_off` error from the search stream is handled as its own case (the message shown is in `label_printer.dart`).

### 12.2 Android side

`android/app/src/main/kotlin/in/co/softland/aqua_communica/BluetoothPrinter.kt`, registered in `MainActivity.kt` on the two channels above:

- `paired()` lists bonded devices.
- `search` (event stream) starts classic Bluetooth discovery and sends found devices; discovery is stopped when the stream is cancelled.
- `pair(address)` starts bonding and reports whether it succeeded.
- `print(address, bytes)` opens an RFCOMM socket with the Serial Port Profile UUID `00001101-0000-1000-8000-00805F9B34FB` and writes the bytes.
- The Kotlin code is annotated `MissingPermission`: the Dart side asks for permission first.

Printing is Android only. The Give Life screen shows the label (`PrintLabel`) after a successful create. The printer is set up on `lib/features/devices/printer_screen.dart`; that file was not read in detail for this document.

## 13. Gateway

Facts from the code:

- There is no Gateway command, status, profile or Wi-Fi link. The Gateway has no pump or RESULT path. The Receiver's STATUS, COMMAND, RESULT, Profile and Wi-Fi characteristics are the only Receiver link (`lib/ble/rx_link.dart`).
- A Gateway is given its identity over the configuration link (section 9), like the other device types. That is the only Bluetooth work the app does for a Gateway: Give Life, Reset and Replace. Gateway identity is type `gateway` with code `GW` (`ConfigLink._typeCode`, `_uidDigit`).
- Gateway Wi-Fi is not built. The Receiver Wi-Fi screen (`receiver_wifi_screen.dart`) sets the Receiver's own address and the Gateway's address as the peer (`peerIp`, "Gateway address"), and the server returns the Gateway UID that the Receiver used. The app does not configure the Gateway's Wi-Fi.
- `gatewayResultText` in `lib/core/result_texts.dart` holds Gateway result texts. No code in `lib/` calls it, so it is unused in the current app.

## 14. Receiver Bluetooth status in the app

Summary of what the app reads from a Receiver over Bluetooth:

- STATUS (32 bytes): state, flags, relays, UIDs, data age, battery, pump seconds left, challenge.
- RESULT (12 bytes): command, result code, pump seconds left, and bytes 10-11 for CONFIG.
- Profile read (26 bytes): active run limit, pump mode and starter pulse.

The app writes, always with a server-signed frame: pump start and stop, restart, CONFIG, run limit (AQRP) and Wi-Fi (AQRW).

## 15. Facts not in code

- The layout of the AQRC frame beyond its magic and UID, the AQRP frame beyond its magic and UID, and the AQRW frame beyond its magic and UID (the server builds them; the firmware reads them).
- The layout of the 12-byte RESULT bytes 4, 7 and 10-11 except for the CONFIG read-back.
- The value of byte 4 of the RESULT frame.
- Firmware behaviour of Receiver code 13; the app shows "Unknown result (13)" on Bluetooth.
- The secret and the key used by the server to sign frames (the app holds neither).
- Whether any Gateway firmware exposes a Bluetooth link to the app (the app has none).
