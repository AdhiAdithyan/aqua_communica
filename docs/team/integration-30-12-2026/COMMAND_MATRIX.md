# Command matrix: app, server, firmware (30-12-2026)

Each row is one command or frame. "App" is `lib/`. "Server" is `Backend` (`apps/data_api/ble.py`, `apps/data_api/views.py`, `apps/apk/views/apk/production/device.py`). "FW" is the firmware zip. ✓ = present and matching. ✗ = missing. "by design" = missing on purpose, with the reason.

## 1. Receiver Bluetooth (service 843c86a9 base; phone uses 843c0001 to 843c0007)

Frames: AQRS status (32 B, read/notify, 843c0001), AQRC command (32 B, write, 843c0002), AQRA result (12 B, notify, 843c0003), AQRP profile (64 B, write, 843c0004 read/write per FW header), CONFIG 843c0004 read (see FW header).

| ID | Command / frame | Code | App | Server | FW | Status |
|---|---|---|---|---|---|---|
| R-1 | Pump start | AQRC 0x01 | `RxCmd.pumpStart` ✓ | `CMD_START` ✓ | `AM_CMD_PUMP_START` ✓ | Match |
| R-2 | Pump stop | AQRC 0x02 | `RxCmd.pumpStop` ✓ | `CMD_STOP` ✓ | `AM_CMD_PUMP_STOP` ✓ | Match |
| R-3 | Pump settings (mode bits, pulse s) | AQRC 0x03 | `rxCmdConfig` ✓ | `CMD_CONFIG` ✓ | `AM_CMD_PUMP_CONFIG` ✓ | Match |
| R-4 | Restart | AQRC 0x30 | `RxCmd.restart` ✓ | `CMD_RESTART` ✓ | `AM_CMD_RESTART` ✓ | Match. Firmware 1.2.1 and later; older answers BAD_FRAME. |
| R-5 | Site profile write | AQRP, answer AQRA cmd 0x10 | `rxCmdProfile` ✓ | `build_profile_frame` ✓ | `AM_CMD_PROFILE_WRITE` ✓ | Match. Body 24 B, CRC-32 zlib. |
| R-6 | Challenge read | AQRS [12..19] | ✓ | Uses latest AQRS challenge ✓ | ✓ | Match |
| R-7 | Wi-Fi write | AQRC 0x11, char 843c0007 (64 B) | ✗ | ✗ | `AM_CMD_WIFI_WRITE` ✓ | Firmware only. Owner decision (APP-4). |
| R-8 | Enter OTA | AQRC 0x20, chars 843c0005 / 843c0006 | ✗ | ✗ by design (`0x20` never signed) | `AM_CMD_OTA_ENTER` ✓ | Firmware only. Keep out of app unless OTA is in scope. |

AQRA result codes (FW `AM_R_*`): 0 OK, 1 NO_FRESH_DATA, 2 FULL, 3 BUSY, 4 BAD_AUTH, 5 BAD_CHALLENGE, 6 NOT_RUNNING, 7 BAD_FRAME, 8 WRONG_RECEIVER. App retries once on 4 and 5 (`rx_profile.dart:117`, `rx_config.dart:121`). ✓

Receiver states (AQRS byte 5, FW `aqc_state_t`): BOOT_SAFE, UNPROVISIONED, WAIT_FRESH, NORMAL, COMM_LOSS, SENSOR_FAULT, STORAGE_FAULT, OTA, RETIRED. App `rxStates` lists the same nine in the same order. ✓

Signing: server signs AQRC with `BLE_APP_KEY_HEX` (32 bytes). FW `AM_KEY_LEN` is 32. Lengths match. The key value must match on the Receiver. Not verified here (SERVER-5).

## 2. Configuration over Bluetooth (production service 843c5052)

Text frames on 843c3001 (write with response), replies on 843c3002 (notify, one whole reply).

| ID | Frame | App | Server | FW | Status |
|---|---|---|---|---|---|
| C-1 | `$0,config_check#` | `ConfigLink` ✓ | `device-details/` gives enc_uid, sl_no, bt_name, secret ✓ | Receiver `aqua_config.c`, TX `tx_config_cmd.c`, Gateway `gw_prodcfg.c`, FR2 `fr2_prodcfg.c` ✓ | Match |
| C-2 | `$1,config,...,<crc>#` (set) | ✓ | ✓ | ✓ | Match |
| C-3 | `$2,config_clear,...#` (clear) | ✓ | `reset-device/`, `replace-device/`, `release-device/` take `cleared` / `old_unit` ✓ | ✓ (clear gating per FW file) | Match. Open: A4 (clear a record the check reads blank). Needs firmware answer (APP-2). |
| C-4 | Replies: `$0,configured`, `$0,not_configured#`, `$1,saved`, `$1,already_configured#`, `$1,format_error#`, `$1,store_failed#`, `$2,cleared`, `$2,wrong_device#`, `$0,busy#`, `$x,checksum_error#`, `$0,mismatch#` | All handled ✓ (`mismatch` only Gateway and FR2) | n/a | Sent as listed ✓ | Match |
| C-5 | CRC32C on config frames; `enc_uid` = UID XOR first 4 bytes of HMAC-SHA-256(secret, serial) | ✓ | ✓ (`enc_uid` from server) | ✓ | Match |

## 3. Other Bluetooth services in firmware, not in the app

| ID | Device | Service / chars | Frames | App | FW | Status |
|---|---|---|---|---|---|---|
| G-1 | TX and FR2 | 843c504d: status 843c2001, command 843c2002, result 843c2003, config 843c2004 | AQXS 32 B, AQXC 32 / AQXP 72 / AQXL 106, AQXA 12, AQPT 36 + AQGA 96 (read) | ✗ | ✓ (`hal_ble_periph.h`, `fr2 hal_ble_periph.h`) | Not built in app. Owner decision (APP-5). |
| G-2 | Gateway | 843c4757 base: status 843c1001, settings 843c1007, senders 843c1009 | AQGS 32 (read/notify), AQGW 178 (write) / AQGI 64 (read), AQGL 106 (write) / AQGA 96 (read) | ✗ | ✓ (`gw_ble.h`) | Not built in app. Owner decision (APP-5). |
| G-3 | Repeater FR1 | No 843c service found in FR1 tree | n/a | n/a | none found | Nothing to match. Confirm with firmware team (FIRMWARE-4). |

## 4. HTTP commands (server, `Backend`)

| ID | Endpoint | App call | Server route | Status |
|---|---|---|---|---|
| H-1 | `/AQUACOMMUNICA/apk/login/` | ✓ | `apps/apk/urls.py` | Match |
| H-2 | `/AQUACOMMUNICA/apk/login/verify-otp/` | ✓ | ✓ | Match |
| H-3 | `/AQUACOMMUNICA/apk/logout/` | ✓ | ✓ | Match |
| H-4 | `/AQUACOMMUNICA/web/core/token/refresh/` | ✓ | `apps/core/urls.py` | Match |
| H-5 | `/AQUACOMMUNICA/apk/create-parent-user/` | ✓ | ✓ | Match |
| H-6 | `/AQUACOMMUNICA/apk/check-device-serial/` | ✓ | ✓ | Match |
| H-7 | `/AQUACOMMUNICA/apk/device-types/` | ✓ | ✓ | Match |
| H-8 | `/AQUACOMMUNICA/apk/create-device/` | ✓ | ✓ | Match |
| H-9 | `/AQUACOMMUNICA/apk/device-registration-status/` | ✓ | ✓ | Match |
| H-10 | `/AQUACOMMUNICA/apk/device-details/` | ✓ | ✓ | Match |
| H-11 | `/AQUACOMMUNICA/apk/recreate-device/` | ✓ | ✓ | Match |
| H-12 | `/AQUACOMMUNICA/apk/reset-device/` | ✓ | ✓ | Match |
| H-13 | `/AQUACOMMUNICA/apk/replace-device/` | ✓ | ✓ | Match |
| H-14 | `/AQUACOMMUNICA/apk/release-device/` | ✓ | ✓ | Match |
| H-15 | `/AQUACOMMUNICA/apk/device-delete/` | not called | ✓ | Server only. Owner decision (SERVER-7). |
| H-16 | `/api/v1/sites`, `sites/{id}`, `sites/{id}/level`, `sites/{id}/settings` | ✓ | `apps/data_api/urls.py` | Match |
| H-17 | `/api/v1/devices/{uid}`, `devices/{uid}/levels` | ✓ | ✓ | Match |
| H-18 | `/api/v1/devices/{uid}/commands` (pump start/stop) | ✓ | ✓ | Match. Refused with `pump_control_disabled` unless `PUMP_COMMANDS_ENABLED`, and `receiver_offline` without a fresh Receiver status. |
| H-19 | `/api/v1/devices/{uid}/ble-command` | ✓ | ✓ | Match. Refused with `ble_signing_disabled` unless `BLE_APP_KEY_HEX` is valid. Live test passes with a test key. |
| H-20 | `/api/v1/devices/{uid}/ble-profile` | ✓ | ✓ | Match |
| H-21 | `/api/v1/commands/{id}` (status poll) | ✓ | ✓ | Match |
| H-22 | `/api/v1/alerts`, `alerts/{id}/ack` | ✓ | ✓ | Match |
| H-23 | `/api/v1/customers`, `customers/me`, `customers/{id}`, `.../sites`, `.../users`, `.../transfer-ownership`, `sites/{id}/devices`, `sites/{id}/devices/{uid}` | ✓ | ✓ | Match. Staff customer write calls: not verified live (see APP-8). |
