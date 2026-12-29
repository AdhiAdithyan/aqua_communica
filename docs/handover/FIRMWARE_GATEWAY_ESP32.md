# Firmware team: Gateway ESP32 (GATEWAY ESP32) (handover)

**Status as of 29-12-2026.** This file is a copy of `docs/team/FIRMWARE_GATEWAY_ESP32.md`, kept for the handover pack. Edit `docs/team/FIRMWARE_GATEWAY_ESP32.md` first, then copy it here (or regenerate the Word file).

For the Gateway ESP32 firmware team. Source: `GATEWAY ESP32 29-12-2026` in `Firmware codes.zip` (29-12-2026 16:50).

Decisions are in [DECISIONS.md](DECISIONS.md). Warning: no key values or bench keys in this document or in tickets.

---

## Open

### G5 / G-D5. Bench Gateway UID in the build (Medium)

- **Where:** `main/gw_config.h`, line 22: `#define GW_UID 0x40000001u /* bench Gateway */`. `main/gw_bench_settings.example.h` line 22 defines a bench Receiver UID `0x50000001u`.
- **Example:** a production Gateway runs with the bench UID. Two Gateways share one UID on the server.
- **Fix:** read the UID from the identity block. Remove the constant from the production build. Blank units report no number (option (a) of G-D5).
- **Check:** a blank Gateway reports no UID. After Give Life, the UID is the server's.

### G7. Lost reply leaves set-up unreported (Medium)

- **Where:** Gateway identity save and reply path.
- **Example:** the phone sends the set-up. The Gateway saves it. The reply is lost on the air. The phone shows a failure. The server never gets the report, so it refuses to assign the device.
- **Fix:** send the reply only after the save is confirmed. Keep the report in the Gateway until the server answers. Resend on the next connection.
- **Check:** cut the link during the reply. The next connection delivers the report once.

### D-4 commands (Medium, decision)

- **Where:** the Gateway answers `12 UNKNOWN_CMD` for `ADD_SOURCE`, `REMOVE_SOURCE`, `FW_UPDATE`. The server publishes them (server SF-1).
- **Example:** `{"cmd": "ADD_SOURCE", "args": {"srcUid": "10000001", "srcCls": 1}}` fails with `12`.
- **Fix:** decision D-4. Either implement the three commands, or the server stops publishing them.
- **Trade-off:** implementing them keeps the feature, but `FW_UPDATE` needs a signed, verified update path. Stopping is quick; the feature waits.
- **Blocked by:** D-4.

### Gateway reply codes (Trace, Medium)

- **Not yet traced:** `busy`, `wrong_device`, `store_failed`, `saved` on resend. The gateway's clear path: the ESP32 clear leaves the FR copy; confirm the reply to the second clear.
- **Why it matters:** the app treats these codes the same for every unit. A different code shows "The device answered ..." and stops the step.
- **Check:** trace in `test/host`; note any difference in the firmware check.

### Restart timing (Measure, Medium)

- **Facts in source:** restart 1 s after the reply (`gw_prodcfg`, source 28-12-2026).
- **Question:** is "reply has left the UART" reliable? Radio queuing can delay it.
- **Fix:** measure on the board.

### A-29 factory record accepted (Board test)

- The Gateway accepts a set on a unit with a factory record (item 9, option 1). The app text still says "tell support". Wait for the board test, then the app text changes.

---

## Done in the latest firmware (29-12-2026)

- G3: `GWID_REQUIRE_PROOF` is `1` in `main/gw_portable/gw_idcfg.h` line 51. A set without proof is refused.

## Still open, not Gateway ESP32 alone

- Nvs erase at `main/app_main.c` line 650 (`nvs_flash_erase()` on start-up path). Check that a valid identity is never erased (see Receiver X8 for the same rule).

## Decisions needed

| Decision | Question | Items |
|---|---|---|
| D-4 | Implement `ADD_SOURCE`, `REMOVE_SOURCE`, `FW_UPDATE`, or stop the server publishing them | D-4 commands |
| G-D5 | Blank Gateway reports no number (option a) | G5 |
