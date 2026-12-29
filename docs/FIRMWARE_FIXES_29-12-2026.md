# Firmware fixes, 29-12-2026

For the firmware developers (Receiver, Gateway ESP32, Gateway FR, Repeater FR#1, Repeater FR#2, Transmitter). Each item says what the firmware does, why it matters, what to change, how to check it, and the trade-offs. Item IDs match `docs/FIX_REQUESTS_29-12-2026.md` section 2, so the two documents can be read side by side.

Source: the firmware package `Firmware codes.zip` (28-12-2026), extracted and checked for the file and line references below on 29-12-2026. Line numbers are from that package. Check them against your own repository before editing.

Warning: this document contains no keys. Do not add key values, device secrets or bench keys to it or to any ticket about these items.

## Summary

| ID | Board | Priority | Blocked on | Short description |
| --- | --- | --- | --- | --- |
| FW-1 | Receiver | High | D-1 | Production unit cannot verify server-signed commands |
| FW-2 | Receiver | High (security) | D-2 | Device secret returned to any BLE client |
| FW-3 | Receiver | Low | No | Device name `AQUA-RX` not recognised by the app |
| X1, RX-D3 | Receiver | Medium | No | Bench UID used for blank units |
| X8 | Receiver | Medium | No | Start-up can erase the identity record |
| G3 | Gateway ESP32 | High | No | Identity set without proof is stored |
| G5, G-D5 | Gateway ESP32 | Medium | No | Bench Gateway UID in the build |
| G7 | Gateway ESP32 | Medium | No | Lost reply after a save leaves set-up unreported |
| D-4 items | Gateway FR and Gateway ESP32 | Medium | D-4 | `ADD_SOURCE`, `REMOVE_SOURCE`, `FW_UPDATE` not implemented |
| F1 | Gateway FR | Medium | No | Power cut during a save loses the record |
| R6 | Repeater FR#1 and FR#2 | High | Agree rule | Repeaters disagree on which number to send |
| R1, R2 | Repeater FR#1 | Medium | No | Factory number stays in use after a save |
| R4 | Repeater FR#1 | Medium | No | Lost reply after a save (same as G7) |
| TX | Transmitter | — | Not re-checked | See `REPLY_TO_FIRMWARE_DEVELOPERS_29-12-2026.md` |

---

## Receiver

### FW-1. Production Receiver cannot verify server-signed commands (High)

**What the firmware does.** The Receiver checks the MAC of each server-signed command (AQRC, AQRP, AQRW) with a key. The key is `s_app_key`, set from `BENCH_APP_KEY` in `RECEIVER/main/app_main.c:107`:

```c
static const uint8_t s_app_key[AM_KEY_LEN] = BENCH_APP_KEY;
```

`RECEIVER/components/aqua_mgmt/include/aqua_mgmt.h:15` says the key is used "bench builds only". The macro is defined in `bench_profile.h`, which is not in the package.

**Why it matters.** A production unit built from this package either fails to compile, or uses a bench key. In both cases it cannot verify a command the server signed with the real key. The server-side pump and Bluetooth commands then fail on the Receiver.

**Example.** The server sends a signed `PUMP_START` frame. The Receiver computes the MAC with its key. The MAC does not match, so the Receiver answers `4 BAD_AUTH` (AQRA result 4, "Security check failed" in the app).

**Change.** Decision D-1 first: how a production Receiver gets its verification key.
- Option (a): a per-device key, written at Give Life. The server then needs to send the key material, or the key must be derivable from data the server already has.
- Option (b): one production key compiled into the firmware. Simple. Every unit shares it, so one leaked build exposes all units.

After D-1:
1. Remove the dependency on `bench_profile.h` from the production build. Keep it only under a bench build flag.
2. Store the production key in the protected area chosen for D-1. Never in source.
3. Make a production build fail to compile if `BENCH_APP_KEY` is used.

**Check.** Build the production configuration. Send one signed command from the server to a test Receiver. It must answer `0 OK` or a valid refusal, not `4 BAD_AUTH`.

**Trade-offs.** Per-device key (a): a leaked key affects one unit; costs key management on the server and at Give Life. Shared key (b): no per-unit work; a leak affects every unit.

### FW-2. Device secret returned to any BLE client (High, security)

**What the firmware does.** `$0,config_check` returns the identity of a configured Receiver. The reply code is in `RECEIVER/components/aqua_config/src/aqua_config.c` lines 300 to 314. It puts the 64-character hex secret into the reply:

```c
for (unsigned i = 0; i < CFG_SECRET_LEN; i++) { put_hex_upper(t + n, rec->secret[i], 2u); n += 2u; }
```

The reply starts with `$0,configured,` and includes the serial, name and secret.

**Why it matters.** Any phone that can reach the Receiver over BLE can read the secret. The secret is what proves a device belongs to the server. With it, a person can copy the identity of a customer's Receiver.

**Example.** A BLE client writes `$0,config_check#` and reads back `$0,configured,<UID>,<serial>,<name>,<64 hex characters>,...`. The 64 hex characters are the secret.

**Change.** Decision D-2 first: may the secret be read over BLE at all?
- Option (a): no. Reply `$0,configured,<UID>,<serial>,<name>` without the secret fields. Keep the secret only in protected storage.
- Option (b): yes, only over an authenticated session.

After D-2:
1. Remove the secret bytes from the reply in `aqua_config.c` (lines 300 to 314 in the package).
2. Update the app's parser if it reads those bytes. The app currently keeps the secret from `config_check` for the Give Life flow. Check `lib/ble/config_link.dart` and `lib/data/given_devices.dart` before changing the firmware. Coordinate with the app team, because the app may need the secret for the label.
3. Add a host test that the reply contains no 64-hex run.

**Check.** A BLE client reads `config_check` and finds no secret. A configured Receiver still passes Give Life read-back.

**Trade-offs.** Option (a) closes the leak but may break a flow that uses the secret (label printing). Option (b) keeps the flow but needs a session design first.

### FW-3. Device name not recognised (Low)

**What the firmware does.** With management off, the GATT device name is `AQUA-RX`: `RECEIVER/components/aqua_ble/src/aqua_ble.c:607`.

```c
ble_svc_gap_device_name_set(s_mgmt_on ? s_name : "AQUA-RX");
```

**Why it matters.** The app finds Receivers by name. It recognises `SILRX` and `AQRX-`. A Receiver advertising `AQUA-RX` is not found in Nearby or in Give Life.

**Change.** Use the name the app expects, or agree a new prefix with the app team and change the app's list in `lib/ble/`. The firmware side change is one line.

**Check.** Scan with the app. The Receiver shows in the Nearby list.

**Trade-offs.** Changing the firmware name is quick. Changing the app's list is also quick but affects every app build in use.

### X1, RX-D3. Bench UID for blank units (Medium)

**What the firmware does.** `RECEIVER/components/aqua_mgmt/include/aqua_ident.h` line 9: with no identity block (all `0xFF`) or a damaged block, the firmware uses the bench UID `0x50000001`.

**Why it matters.** Two blank Receivers share one UID. Their identities collide on the server. A blank unit can also carry the number of a customer's device.

**Change.** A blank unit should report no UID. Option (a) of RX-D3: the firmware refuses to run the management functions until an identity is written. Remove the bench fallback from the production build.

**Check.** A blank Receiver reports no UID. Give Life writes an identity, then the UID is shown.

### X8. Start-up can erase the identity (Medium)

**What the firmware does.** `RECEIVER/main/app_main.c` line 1117 calls `nvs_flash_erase()` inside `ESP_ERROR_CHECK`. A start-up path can erase the whole flash partition.

```c
ESP_ERROR_CHECK(nvs_flash_erase());
```

**Why it matters.** The identity record is lost. The server still counts that number as in use, so the device cannot be re-issued.

**Change.** Erase only when the partition is invalid and the record is absent. Never erase a valid identity block. Log the erase and keep the old data if possible.

**Check.** Power-cycle a configured Receiver 20 times, and after a forced partition error. The identity survives every normal start.

---

## Gateway ESP32

### G3. Identity set without proof is stored (High)

**What the firmware does.** `GATEWAY_ESP32/main/gw_portable/gw_idcfg.h` lines 50 to 51 set `GWID_REQUIRE_PROOF` to 0. `gw_idcfg.c` line 170 only refuses a set when the macro is 1:

```c
} else if (GWID_REQUIRE_PROOF) {
```

**Why it matters.** Anyone with BLE access can write an identity. The server did not make it, so the Gateway's identity may not match the server's record.

**Change.** Set `GWID_REQUIRE_PROOF` to 1 in the production configuration. Refuse a set without proof with an error reply.

**Check.** A set without proof is refused. A set with the server's proof is accepted.

### G5, G-D5. Bench Gateway UID in the build (Medium)

**What the firmware does.** `GATEWAY_ESP32/main/gw_config.h` line 22 defines `GW_UID 0x40000001u` ("bench Gateway"). `gw_bench_settings.example.h` defines a bench Receiver UID `0x50000001u` (line 22).

**Why it matters.** A production Gateway can run with a bench UID. Two Gateways then share one UID.

**Change.** Read the UID from the identity block. Remove the constant from the production build. Option (a) of G-D5: blank units show no number.

**Check.** A blank Gateway reports no UID. After Give Life, the UID is the server's.

### G7. Lost reply leaves set-up unreported (Medium)

**What the firmware does.** The Gateway saves the identity and replies. If the reply is lost, the server never learns the set-up finished.

**Example.** The phone sends the set-up. The Gateway saves it. The reply is lost on the air. The phone shows a failure. The server has no report, so it refuses to assign the device.

**Change.** Send the reply only after the save is confirmed. Keep the report in the Gateway until the server answers, and resend it on the next connection.

**Check.** Cut the link during the reply. The next connection delivers the report once.

### D-4 items: unimplemented commands (Medium)

**What is wrong.** The server publishes `ADD_SOURCE`, `REMOVE_SOURCE` and `FW_UPDATE`. The Gateway answers `12 UNKNOWN_CMD`.

**Change.** Decision D-4: implement the three commands, or the server stops publishing them (server item SF-1 in `docs/SERVER_FIXES_29-12-2026.md`).

**Trade-offs.** Implementing them keeps the feature, but `FW_UPDATE` needs a signed, verified update path, which is significant work. Stopping publication is quick but the feature waits.

---

## Gateway FR

### F1. Power cut loses the record (Medium)

**What the firmware does.** A save writes the record in place. A power cut during the write loses it.

**Change.** Write the new record to a new slot, verify it, then switch the pointer to it. Keep the old record until the switch is done.

**Check.** Cut power at each step of the save in a test rig. After restart, the record is either the old one or the new one, never empty.

---

## Repeater FR#1 and FR#2

### R6. Repeaters send different numbers (High)

**What is wrong.** FR#1 expects the factory number. FR#2 sends the configured number. The server receives readings from only one of them, so the site from FR#1 gets no readings.

**Change.** Agree one rule. The configured number is the rule the server already uses for FR#2. FR#1 changes to match. Factory identity is in `REPEATER_FR1/fr1/repeater_fr1/include/fr1_identity.h` (line 53 defines the structure).

**Check.** Both repeaters send the same number for the same unit. Readings reach the server from each.

### R1, R2. Factory number stays in use (Medium)

**What is wrong.** After a save, the factory number is still used by FR#1. The server does not know factory numbers, so records under an unknown number are stored as unregistered.

**Change.** After the save, FR#1 uses the configured number only. Remove the factory number from the transmit path.

**Check.** The number in the transmitted frame is the configured one after a save.

### R4. Lost reply after a save (Medium)

Same as G7: send the reply and restart only after the save is confirmed.

---

## Transmitter

Not re-checked in this pass. The TX items are in `REPLY_TO_FIRMWARE_DEVELOPERS_29-12-2026.md`. The advert company ID `0x2ED0` matches the app.

---

## Decisions that block firmware work

These come from section 1 of `docs/FIX_REQUESTS_29-12-2026.md`. The firmware team cannot close FW-1, FW-2 and D-4 items without them.

- **D-1:** how a production Receiver gets its verification key (FW-1).
- **D-2:** whether the device secret may be read over BLE (FW-2). Also affects the app's label flow.
- **D-4:** implement or stop publishing `ADD_SOURCE`, `REMOVE_SOURCE`, `FW_UPDATE` (Gateway).

Decide D-1 and D-2 before code changes. Each choice changes the server and the app, so agree them with those teams first.

## Not firmware work

- BE-2 (Receiver refuses commands without `exp` and with `exp` more than 60 s after `t`): firmware work, needed before internet pump control is enabled. Server sets `exp` at 60 s after `t` (`apps/data_api/commands.py`).
- BE-3 (Receiver connection certificate `srv_ca.h` and password loading): firmware and server decision.
- BE-9 (firmware document omits `pump_limit_out_of_range`): documentation update.
