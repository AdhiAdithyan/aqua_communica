# Firmware request: answers needed for the app (30-12-2026)

For: the firmware team.
Reference: `QUESTIONS_FIRMWARE.md` (questions Q1 to Q8), `FIRMWARE.md` (FIRMWARE-1 to FIRMWARE-8), `COMMAND_MATRIX.md`.
Checked against: `Firmware codes.zip` (29-12-2026 builds) and app `main` `1c54f5f`.

Please answer each question in writing. For code answers give the file and line. Do not send any key value, secret, or `.env` content.

Priority: Q1 first (critical for production). Q3 and Q6 decide which app screens are built. Q2 is a bench measurement.

---

## Q1. Factory record: check, set and clear (critical)

**What we see.** With a factory record present, the Receiver answers:
- check: `$0,not_configured#` (`components/aqua_config/src/aqua_config.c` line 310, when `!rec->configured`);
- set: `$1,already_configured#` (line 348, when `rec->configured || factory_present`);
- clear: `$2,not_configured#` (line 429, when `!rec->configured`).

So the check says "not configured" while the set says "already configured". The app cannot clear such a device, because it reads the check first and stops when the check says blank.

**Example.** A Receiver that was flashed at the factory with a stored record. Check answers `not_configured`. Set answers `already_configured`. The app stops and shows an error; production cannot finish that unit.

**Options.**

| Option                                                              | Example reply                                           | Pros                                                | Cons                                                             |
| ------------------------------------------------------------------- | ------------------------------------------------------- | --------------------------------------------------- | ---------------------------------------------------------------- |
| A. Check reports `already_configured` when `factory_present` is set | `$0,already_configured#`                                | Check and set agree; app can read the state and act | Changes a reply the app already reads; app needs the new case    |
| B. Keep check as is; app treats `$1,already_configured#` as a stop  | none                                                    | No firmware change                                  | Two replies still disagree; the app must guess                   |
| C. Clear removes the factory record                                 | `$2,cleared#` (example; reply text not in firmware yet) | A production unit can be reset to blank             | Erases factory data; needs a written decision and a safety check |

**Recommendation.** A now, because it is correct and changes nothing else. C only with a written decision that factory data may be erased.

**Please answer.**
- Should check report `already_configured` when `factory_present` is set? (A or B)
- Is clearing a factory record safe? Should clear remove it? (C, with the reason)

**Done when.** Check, set and clear agree on one state for a factory record. Bench unit with a factory record shows one consistent result.

---

## Q2. Gateway reply length (bench measurement)

**What we see.** The app reads configuration replies into a 162-byte buffer (`lib/ble/config_link.dart`, `configReplyMtu = 162`). The Receiver reply is 159 bytes. The Gateway reply length is not measured.

**Example.** `$1,saved#` is 9 bytes and `$0,mismatch#` is 12 bytes. Those are short. The risk is a long reply, such as a Gateway settings echo, which is not measured yet.

**Options.**

| Option                                                                    | Pros                | Cons                                       |
| ------------------------------------------------------------------------- | ------------------- | ------------------------------------------ |
| A. Measure the length of each Gateway `$0`, `$1`, `$2` reply on the bench | Exact; small effort | Needs a Gateway on the bench               |
| B. Read the reply length from the code                                    | No bench needed     | Code may not match the build; less certain |
| C. Raise the buffer to 256                                                | No measurement      | Uses more memory; hides the real answer    |

**Recommendation.** A. B to check A.

**Please answer.** The byte length of each Gateway reply, and the longest one.

**Done when.** The longest Gateway reply is recorded and fits the app buffer.

---

## Q3. Interface version and scope of Wi-Fi (0x11) and OTA (0x20)

**What we see.** Firmware has `AM_CMD_WIFI_WRITE = 0x11` on characteristic 843c0007 (64-byte frame) and OTA enter `0x20` on 843c0005 and 843c0006. The app sends neither. The server refuses OTA by design. The interface document says v0.9; the firmware is 1.2.1.

**Example.** Wi-Fi: a site needs its Receiver on a network. Today only a separate tool can do it. OTA: a Receiver needs new firmware. Only the firmware team can start it.

**Options.**

| Option                                          | Pros                                       | Cons                                            |
| ----------------------------------------------- | ------------------------------------------ | ----------------------------------------------- |
| Wi-Fi A. Give the 64-byte frame layout for 0x11 | App can be built (product decided yes, D1) | Needs the layout and a bench check              |
| Wi-Fi B. Keep Wi-Fi firmware-only               | No app work                                | Conflicts with D1                               |
| OTA A. Out of scope for the app                 | Simple; server refuses it anyway           | OTA stays a manual tool                         |
| OTA B. Give the frame and server flow           | Field updates from the app                 | Large; security review needed; server must sign |

**Recommendation.** Wi-Fi A. OTA A unless the product owner asks otherwise.

**Please answer.**
- Which interface version ships: v0.9 or 1.2.1?
- Frame layout for 0x11 (Wi-Fi), field by field.
- OTA: out of scope for the app, or give the spec.

**Done when.** Version recorded. Wi-Fi frame layout written. OTA decision recorded.

---

## Q4. Repeater FR1 phone Bluetooth

**What we see.** No `843c` phone service was found in the FR1 firmware tree.

**Example.** If FR1 has no phone service, staff cannot configure FR1 from the app. If it has one, the app needs a screen for it.

**Options.**

| Option                                             | Pros                | Cons                              |
| -------------------------------------------------- | ------------------- | --------------------------------- |
| A. No phone service on FR1                         | Nothing to build    | FR1 is configured another way     |
| B. Phone service exists; send UUIDs and frame list | App can support FR1 | New screen and frames; more tests |

**Recommendation.** Answer which one. The product owner has not put FR1 in scope; no decision yet.

**Please answer.** Does FR1 have a phone Bluetooth service? If yes: UUIDs, frame list, file and line.

**Done when.** Answer recorded in `FIRMWARE.md` (FIRMWARE-4).

---

## Q5. TX company ID

**What we see.** The app reads the TX advertisement with company ID `0x2ED0` and an Origin24 frame. The app team found the definition in `TX/transmitter_fr/include/tx_advertising.h` lines 82–83 (`TX_ADV_MOBILE_MFG_ID_LO 0xD0`, `_HI 0x2E`), and the AD built in `src/tx_advertising.c` lines 254–258 (length 0x1B, type 0xFF, company ID, Origin24 24 bytes). Earlier notes said the value was not in `hal_ble_adv.c`; that file is not the one.

**Example.** If the app reads the wrong bytes, a TX is not shown in Nearby, and staff think it is missing.

**Options.**

| Option                                          | Pros                   | Cons                       |
| ----------------------------------------------- | ---------------------- | -------------------------- |
| A. Confirm the file and layout above            | Closes the item; quick | Needs a check of the build |
| B. Give a bench capture of one TX advertisement | Proves it on air       | Needs a TX and a scanner   |

**Recommendation.** A, plus B before release.

**Please answer.** Confirm the file and lines. Confirm the Origin24 layout the app reads. Give a capture if available.

**Done when.** FIRMWARE-5 is closed with the confirmed file and lines.

---

## Q6. Phone frame lists for TX, FR2 and Gateway (in scope, D2)

**What we see.** Firmware has phone services the app does not use:
- TX and FR2: service 843c504d; status 843c2001 (AQXS, 32 B); command 843c2002 (AQXC 32 B, AQXP 72 B, AQXL 106 B); result 843c2003 (AQXA, 12 B); config 843c2004 (AQPT 36 B, AQGA 96 B).
- Gateway: base 843c4757; status 843c1001 (AQGS, 32 B); settings 843c1007 (AQGW write 178 B, AQGI read 64 B); senders 843c1009 (AQGL 106 B, AQGA 96 B).

**Example.** Gateway settings: a staff member changes the pump time. The app needs AQGW (178 B) and its result. Today the app has no code for it.

**Options.**

| Option                                            | Pros                 | Cons                        |
| ------------------------------------------------- | -------------------- | --------------------------- |
| A. Confirm these lists are final, with each field | App can be built now | Needs a field-by-field spec |
| B. Give only the frames for TX first              | Smaller first step   | Gateway and FR2 wait longer |

**Recommendation.** A. Start with TX, then FR2, then Gateway.

**Please answer.** Are the lists final? For each frame: field, offset, size, meaning, and the file and line.

**Done when.** FIRMWARE-6 closed with a signed-off frame list per device.

---

## Q7. App key provisioning (no key value)

**What we see.** The server signs Receiver commands with a 32-byte key (`BLE_APP_KEY_HEX`). The Receiver firmware must hold the same key. The server team asks for a fingerprint match first.

**Example.** A new Receiver is made at production. It must get the same key as the server, or every command is refused.

**Options.**

| Option                                                  | Pros                                     | Cons                                          |
| ------------------------------------------------------- | ---------------------------------------- | --------------------------------------------- |
| A. Compare fingerprints (hash of the key) on both sides | Proves the match; no key leaves the team | Needs both sides to compute it                |
| B. Provision by a fixed production step, documented     | Repeatable                               | Steps must be written and checked             |
| C. Rotate the key                                       | Clean start                              | Every Receiver must be re-flashed; large risk |

**Recommendation.** A now, B written down. Do not do C alone.

**Warning.** Do not write the key or any part of it in writing, chat or tickets. Fingerprint only.

**Please answer.** Fingerprint of the firmware key (method and value only). How the key is loaded at production. How a replacement key is rolled out.

**Done when.** Fingerprints match. Production step written in the interface document.

---

## Q8. Wording of `$0,mismatch#`

**What we see.** The app handles `$0,mismatch#` (`lib/ble/config_link.dart`). The app comment says only Gateway and FR2 send it. The interface document does not say so.

**Example.** A Receiver sends `$0,mismatch#`. The app code path for it is written for a Gateway. The path is never used for a Receiver, so the code is extra.

**Options.**

| Option                                                   | Pros                                | Cons                                  |
| -------------------------------------------------------- | ----------------------------------- | ------------------------------------- |
| A. Confirm the devices and update the interface document | Documents the truth; app code stays | Document edit                         |
| B. Remove the mismatch branch from the app               | Less code                           | Breaks FR2 or Gateway if they send it |

**Recommendation.** A. B only after A confirms no device needs it.

**Please answer.** Which devices send `$0,mismatch#` (file and line). Confirm the interface document will say so.

**Done when.** Interface document updated (S9). App cleanup (APP-9) decided.

---

## What the app team does after the answers

- Q1 and Q2 unblock APP-2 and APP-3.
- Q3 unblocks APP-4 (Wi-Fi).
- Q5 closes FIRMWARE-5 and the Nearby detection check.
- Q6 unblocks APP-5 (TX, FR2, Gateway).
- Q7 is with SERVER-5 (key match).
- Q8 unblocks the APP-9 cleanup.
