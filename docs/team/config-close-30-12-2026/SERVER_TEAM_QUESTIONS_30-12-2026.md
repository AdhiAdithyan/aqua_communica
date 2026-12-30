# Server team questions: configuration close (29-12-2026)

Subject: Server answers needed for the configuration close (29-12-2026)

Status updated 30-12-2026. App `main` 98da793. Firmware checks done; see `Firmware and server open items check 30-12-2026.md`. Answered 30-12-2026 in `SERVER_TEAM_ANSWERS_30-12-2026.md`. Still open: question 9 (I13, I14, I19 text) and question 13 (server tree committed to `itsoftland/AquaCommunica` `master`, HEAD `0939c56`; repo still PUBLIC, SERVER-16). Question 2 is partly checked on the app side (`deviceReplaced` sends no proof). Question 12 cannot be checked: `REPLY_TO_FIRMWARE_DEVELOPERS` is not in the firmware zip or the repo.

1. **Details and create responses (A12).** Do `apk/create-device/`, `apk/recreate-device/` and `apk/device-details/` return these JSON keys exactly: `enc_uid`, `proof`, `lic_start`, `lic_end`, `secret_code`, `bluetooth_name`, `uid`, `serial_number`? If any name differs, which one?

2. **Replace proof (A7).** Does `apk/replace-device/` return `proof`, `enc_uid` or the licence seconds? If not, confirm the app must take them from `apk/device-details/` for the new unit. Please confirm that the proof for a replaced unit is made from the same seconds as `lic_start` and `lic_end` in the details.

3. **Release trusts the cleared flag (D1, S2).** Should `apk/release-device/` accept `cleared: true` from the app without a matching device reply? Options: A keep trusting the flag; B the app sends release only after the device's `$2,cleared` reply, and the server stores that result (our recommendation); C the server refuses release unless the record says it was cleared earlier (needs a new field).

4. **Reset of a never-cleared unit (D2, S3).** Should `apk/reset-device/` refuse a unit that was never cleared unless the technician confirms it is dead or gone? Options: A allow as now; B refuse unless cleared or confirmed dead (our recommendation); C allow with a warning.

5. **Replace of a registered, uncleared old unit (D3, S1).** Should `apk/replace-device/` refuse while the old unit is registered and not cleared? Please return a code such as `old_unit_not_cleared`. Our recommendation: refuse.

6. **Unreadable secret (D4, S4).** When the stored secret cannot be decrypted (`core/models/encrypted_fields.py`, `from_db_value`), please return HTTP 409 with `code: "secret_unreadable"` instead of an unhandled error. Our recommendation: yes. Please confirm the code name and status.

7. **Wrong enc_uid (D6, S5).** If the server created a record with a wrong `enc_uid`, will it reissue the details on request? The app stops on `$1,format_error#` and does not retry.

8. **Bluetooth name reuse after 9999 (D5, S6).** Never reuse a name. Stop at SILRX9999 and open a new series. Please confirm this is the server rule.

9. **Server-only rules and migration 0050 (S11).** Confirm rules I13, I14 and I19, and that migration 0050 makes the Bluetooth name unique. Report any gap.

10. **Registration, recreate and replace flow (S10).** Please review `apk/device-registration`, `recreate-device/` (around lines 508–606) and replace (662–704) against the firmware replies `$0,configured`, `$0,not_configured`, `$1,already_configured`, `$2,wrong_device`. Report any mismatch.

11. **Secret in responses (S7).** Confirm no endpoint returns the secret except the details the app needs.

12. **Reply wording (S9).** Update `REPLY_TO_FIRMWARE_DEVELOPERS_29-12-2026.md` lines 58–59: proof is required, and a reversed licence is refused.

13. **Which tree?** The line numbers in the close document match a newer server copy than the one we have. Please share or confirm the current branch so we check S1–S11 against it.
