# Firmware and server open items: check, 30-12-2026

Checked against: app `main` 98da793; firmware sources in `Firmware codes.zip`.

## Firmware

- **Gateway two-copy reset (A6, decision 6).** Code confirms it: `gw_prodcfg.c:240-241` clears both copies before `$2,cleared#`. Hardware test still needed.
- **Clear on blank check (A4 full fix).** Confirmed for Receiver (`aqua_config.c:429`) and transmitter (`tx_config_cmd.c:176`): both answer `$2,not_configured#`.
  - Correction, Gateway: it answers `not_configured` only when neither copy holds a number (`gw_prodcfg.c:231`, "nothing anywhere").
  - Repeater FR#2 allows the clear when FR#1 holds the record (`fr2_prodcfg.c:384`).
- **Receiver check reply returns the secret (decision 13).** Confirmed: `aqua_config.c:318`, no condition on the check.
- **Gateway reply length (A8).** Not measured. Saved and cleared replies use a 160-byte buffer (`gw_prodcfg.c:94`). The configured reply is built in `gw_idcfg.c:311`; its length was not computed. Measure on bench.
- **Scope, repeater FR#1 and Gateway FR.** Confirmed: neither tree has `config_check` or any configuration frame.

## Server (cannot verify here)

- **A7, app side.** Confirmed: `auth_repository.dart` `deviceReplaced` sends no proof. Whether the server's replace answer carries proof or licence seconds is for the server team.
- **S9.** `REPLY_TO_FIRMWARE_DEVELOPERS` is not in the firmware zip or the repo. Lines 58–59 not checked.
- **A12 JSON keys, D1–D6, S1–S3, S8–S11.** Need the current server tree.
