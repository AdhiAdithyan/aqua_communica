# Gateway FR chip firmware (`gateway_fr`)

Package: `GATEWAY FR 28-12-2026.zip`. Source only (not built, not flashed). Application logic: `fr1/repeater_fr1/src/fr1_application.c`. Identity: `fr1` config store and the F1PI (saved set) and AFID (factory record) blocks. Restart helper: `fr1/hal/hal_reset.c`. The chip talks to the Gateway ESP32 over UART (`AQIA`, `AQIQ`, `AQIW`, `AQIX` frames), not to the app.

## 1. What changed since 22-12-2026

| Change                                                                                                                                                                                | Where                                            | Effect                                                                                           |
| ------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- | ------------------------------------------------ | ------------------------------------------------------------------------------------------------ |
| CFG item 9, option 1 (owner decision): a saved set (F1PI) wins over the factory record (AFID). The factory record is used only when nothing is saved, or when nothing saved is valid. | `fr1_application.c` start-up (around line 333)   | A set on a factory-only unit is accepted.                                                        |
| The factory refusal (owner decision 9) is removed: a set on an AFID unit with no saved record no longer answers `already_configured`                                                  | `fr1_application.c` (AQIW handler)               | Removes the A-29 case for gateways. The app's "tell support" text is still there (`APP.md` 2.5). |
| A unit whose identity comes from F1PI has no own key (`own_key_valid = 0`); signed maintenance is refused (`app_maint_intake`). This is the deferred owner decision 2.                | `fr1_application.c`                              | Such a unit cannot take signed maintenance. Check this before you ship item 9.                   |
| CFG fix 5: after an identity reply that changed the identity, the chip restarts about 1 s after the reply has left the UART (`fr1_app_ident_restart_tick`, called from the main loop) | `fr1_application.c`, `hal_reset.c`               | The ESP32 and app see a restart. The app expects one.                                            |
| CFG item 10: safe mode answers `AQIQ`, `AQIW`, `AQIX` (identity frames) and drops every other event                                                                                   | `fr1_application.c` (`fr1_app_service_identity`) | The app shows a clear fault instead of silence.                                                  |

## 2. Item 9, option 1: the decision and its cost

**Problem before:** an AFID (factory) unit refused a set with `already_configured` unless it had a configuration record. Technicians could not give it a number.

**Change:** the saved set wins. A unit that gets its identity from a set has no own key.

**Example:**
1. Gateway FR has an AFID record and no F1PI record.
2. The set arrives and is saved to F1PI.
3. Next boot: F1PI is valid, so it wins. `own_key_valid = 0`.
4. A signed maintenance command (for example a pump command) is refused by `app_maint_intake`.

**Options:**

| Option                                                            | Pros                                    | Cons                                                                        |
| ----------------------------------------------------------------- | --------------------------------------- | --------------------------------------------------------------------------- |
| A. Option 1 as in source: saved set wins; no own key on F1PI      | Gateways can be given numbers.          | Signed maintenance is refused on such units until owner decision 2 is made. |
| B. Keep the factory refusal (old behaviour)                       | Signed maintenance stays on every unit. | Gateways with a factory record can never be given a number.                 |
| C. Give the F1PI unit its own key derived from the saved identity | Signed maintenance works.               | Key design and provisioning decision; not in source.                        |

**Recommendation:** A is in source, so the owner must accept the maintenance limit or decide C before the next release. Record the decision in the status doc.

**Check:** host test for "factory only, set accepted" and "F1PI wins at boot"; board test for item 9 (`BOARD_QA.md`, test 10).

## 3. Restart after the identity reply (fix 5)

**Source:** `fr1_app_ident_restart_tick` arms when the identity reply has left the UART (`ident_tx_pending` and `tx_inflight` are clear), then restarts 1000 ms later.

**Question for the firmware owner:** "left the UART" is not the same as "left the radio". The Gateway ESP32 queues the reply and the BLE stack may hold it. If the restart happens first, the app gets no reply and reads back after its 2 s settle.

**Example:** set accepted, reply left the UART at t = 0, the ESP32 is slow to forward it, the chip restarts at t = 1 s, the ESP32 is still waiting. The app's read-back then fails.

**Options:**

| Option                                                       | Pros                    | Cons                                          |
| ------------------------------------------------------------ | ----------------------- | --------------------------------------------- |
| A. Keep "left the UART"                                      | No change.              | Reply can be lost if the ESP32 is slow.       |
| B. Wait for the ESP32 to acknowledge the reply, then restart | Reply always delivered. | Needs an acknowledgement frame, or a timeout. |
| C. Lengthen the delay to 2 s                                 | Simple.                 | Slower on every change.                       |

**Recommendation:** measure first (`BOARD_QA.md`, test 1, on the Gateway). Choose B if the reply is lost; C otherwise.

## 4. Safe mode (item 10)

Safe mode drops every event except the identity frames, so the app can read the fault. Check: a unit in safe mode answers `AQIQ` with the stored identity or with a clear fault, and never with silence.

## 5. Not yet checked

- The check reply (`AQIQ`) for an AFID-only unit after item 9: does it show "not configured" or the factory identity? The app's check handling depends on this.
- `hal_reset.c` changes (the restart helper): compare with the 22-12 package before you rely on the restart.
- The `fr1_target_runtime.c` changes: not diffed in this pass.

## 6. Host tests

- `fr1/repeater_fr1/tests/host/test_prodid.c` (changed in this package).
- Add a host test for item 9 (factory only, set accepted) and fix 5 (restart after the reply).

## 7. Do not share

The README says bench settings and keys were left out on purpose. But `code/fr1_bench_config.h` and `code/app_config.h` are present in this package. Before the package goes to anyone else, check both files for key material. Do not add them to any handover yourself.
