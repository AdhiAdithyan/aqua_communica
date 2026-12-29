# Server fixes, 29-12-2026

For the server (backend) developers. Each item says what the server code does, why it is a problem, the change to make, how to check it, and the trade-offs. Items that need a team outside the server are marked and are not in this document's scope, except where the server must change too.

Source: `Backend.zip` dated 29-12-2026 15:01 (13,618 entries, `venv/` excluded). Line numbers refer to that zip. Check them against the current server repository before editing, because the code may have moved.

## Summary

| ID | Item | Server change needed | Needs a decision or another team |
| --- | --- | --- | --- |
| SF-1 | Gateway commands the Gateway cannot run | Yes | Decision D-4 |
| SF-2 | Level fan-out to Receivers | Test only, probably no code change | No |
| SF-3 | Profile audit entry | Check, maybe add | No |
| SF-4 | `.env` in the zip sent to developers | Process change | No |
| SF-5 | `old_unit` required on site replace | Yes, later | Must wait for app release |
| SF-6 | Pump control flag | No code change | Product approval |

---

## SF-1. Gateway commands the Gateway cannot run

**What the code does.** `apps/mqtt/services/commands.py` lists six commands in `COMMANDS` (line 33):

```python
COMMANDS = (STATUS_NOW, REBOOT, RESEND, ADD_SOURCE, REMOVE_SOURCE, FW_UPDATE)
```

`ADD_SOURCE`, `REMOVE_SOURCE` and `FW_UPDATE` are validated (lines 84 to 94) and published to the Gateway.

**Why it is a problem.** The Gateway firmware does not implement these three. It answers `12 UNKNOWN_CMD`. The result is shown to the user as a failed command, and the server has already published it.

**Example.** A parent user sends this to the gateway endpoint:

```
POST /AQUACOMMUNICA/apk/tank-gateway-command/12/
{"cmd": "ADD_SOURCE", "args": {"srcUid": "10000001", "srcCls": 1}}
```

The server accepts it (`apps/apk/views/apk/customer/gateway_command.py:88` returns `COMMANDS` as the allowed list, and `publish_command` validates the arguments). The Gateway replies `12`. The user sees a failure with no way to fix it.

**Change (option A: stop offering them).**
1. Remove `ADD_SOURCE`, `REMOVE_SOURCE` and `FW_UPDATE` from `COMMANDS`.
2. Remove the matching branches in `publish_command` (lines 84 to 94), or leave them unreachable and mark them with a comment that names the firmware item.
3. Update the test that lists the allowed commands, if one exists.
4. Update `docs/API.md` (the gateway command section) so it lists only `STATUS_NOW`, `REBOOT`, `RESEND`.

**Change (option B: keep them).** Keep the code. The Gateway team must implement the three commands first (see `docs/FIX_REQUESTS_29-12-2026.md` section 2.2 and decision D-4). Until then, the endpoint still accepts them, so option B needs a server guard that refuses them with a clear error code.

**Pros and cons.**

| Option | Pros | Cons |
| --- | --- | --- |
| A, remove | Fixes the false promise today. No firmware work needed. Small change. | The feature (adding a second sender to a Gateway) waits for a later release. Tanks that share a Gateway cannot be changed from the app. |
| B, keep and guard | Feature stays available for when the firmware is ready. | Users still see a feature that does not work until the firmware ships. Needs a guard and a message. |

**Check.** Send each command to the endpoint in a test. With option A, the response must be `400` with a validation error. With option B, the response must be the guard error, and nothing must be published (assert on the MQTT publish mock).

**Decision needed.** D-4 in `docs/FIX_REQUESTS_29-12-2026.md`. The server team can do option A alone once the decision is made.

---

## SF-2. Level fan-out to Receivers

**What the code does.** `apps/mqtt/services/ingest.py` (lines 437 to 446) sends each level record to every Receiver of the tanks that are linked to the transmitter:

```python
tanks = Tank.objects.filter(Q(transmitter=r["tx_device"]) | Q(tank_devices__device=r["tx_device"]))
uids = set(TankDevice.objects.filter(
    tank__in=tanks, device__device_type=DeviceType.RECEIVER, ...
).values_list("device__uid32", flat=True))
for uid32 in sorted(uids):
    ...
```

The Receiver list comes from the tanks linked to that transmitter, so a Receiver should only get levels for its own tanks. The earlier comparison marked this as "no path check in the code read". The code now shows the link check, so this item is probably resolved.

**Why it still needs work.** The link check is implied by the query, not tested. A regression would send one tank's level to another tank's Receiver.

**Example of the case to test.** Transmitter `TX-1` is linked to tank A, which has Receiver `RX-1`. Transmitter `TX-2` is linked to tank B, which has Receiver `RX-2`. A level from `TX-1` must publish only to `RX-1`.

**Change.** No code change expected. Add a test in `apps/mqtt` that:
1. Creates two tanks with separate transmitters and Receivers.
2. Sends one level record from `TX-1`.
3. Asserts that only the topic for `RX-1` is published.
4. Repeats with a Gateway shared by both tanks, and asserts no duplicate per Receiver.

**Check.** The test passes. If it fails, the fan-out needs the link check added to the query.

**Pros and cons.** A test is cheap and protects against a silent data leak. The cost is writing the test fixtures.

---

## SF-3. Profile audit entry

**What the code does.** `apps/data_api/ble.py` (lines 105 to 111) repairs the CRC of a profile the app has edited. The module docstring says each request is audited (line 13: "each request is audited").

**Why it needs checking.** The CRC repair is present. The audit entry for a profile written by the app was not found in the code read.

**Change.** Confirm that the profile-write endpoint (`BleProfileView`, `apps/data_api/views.py` around line 243) writes an audit record. If it does not, add one with `record_audit` in the same way as `DeviceCommandsView` does (`apps/data_api/views.py` around line 169):

```python
record_audit(request, AuditLog.Action.OTHER, user=request.user, instance=device,
             description=f"profile written by the app on receiver {uid}")
```

**Check.** A test that posts a profile and then reads `AuditLog` for the new entry.

**Pros and cons.** An audit entry lets the team trace a changed profile. The cost is one more row per write.

---

## SF-4. `.env` in the zip sent to developers

**What happened.** `Backend.zip` (29-12-2026) contains `Backend/.env`. A file with that name normally holds secrets. The file was not read for this review. Its contents are unknown.

**Why it is a problem.** Anyone who receives the zip can read the file. If it holds a database password, a signing key or a token, those secrets are exposed.

**Change now.**
1. Check which team received `Backend.zip`. Tell them to delete it.
2. If the file was sent outside the team, rotate every secret in `.env`: database password, `SECRET_KEY` and any API or device keys.
3. Build future zips only with `deploy/make_source_zip.sh`. The script uses `git archive` on the last commit and refuses to write a zip that contains `.env`, `backups/` or database dumps (script lines 9 to 11).

**Check.** Run `sh deploy/make_source_zip.sh` and then `unzip -Z1 <zip> | grep -E '(^|/)\.env$'`. The grep must find nothing.

**Warning.** Do not paste the contents of `.env` into an issue, a document or a chat.

---

## SF-5. `old_unit` required on site replace

**What the code does.** `ReplaceInput.old_unit` in `apps/data_api/customer_views.py` (line 78 area) is optional, with default `None`. A replace without `old_unit` is accepted unless the server already knows the old unit was not cleared, in which case it returns 409 `old_unit_not_cleared`.

**Why it is a problem.** An old app build does not send `old_unit`. The server then accepts a replace that leaves the old unit in an unknown state. The app shipped with `old_unit` in PR #161.

**Change, later.** Make `old_unit` required (`required=True`, no default) once every app in use sends it. Until then, keep it optional.

**Order (important).**
1. Release the app build that sends `old_unit` (PR #161 is merged).
2. Wait until the old builds are no longer used.
3. Change the serializer.

Changing the serializer before step 2 makes every site replace from an old app fail with 409.

**Check.** A test that posts a replace without `old_unit` returns 400 after the change, and 200 with `old_unit: "cleared"` or `"released"`.

**Pros and cons.** Required `old_unit` removes the unknown state. The cost is that old app builds stop working for replace until upgraded.

---

## SF-6. Pump control flag

**What the code does.** `PUMP_COMMANDS_ENABLED` defaults to `False` (`backend/settings.py:109`). With the default, `DeviceCommandsView` returns 503 `pump_control_disabled` (`apps/data_api/views.py` around line 161). Bluetooth control returns 503 `ble_signing_disabled` until `ble.app_key()` returns a key (`apps/data_api/views.py` around line 233).

**Why it is not a code bug.** The flag is off on purpose. The Receiver does not yet refuse commands without an expiry (BE-2 in the firmware items). Turning the flag on before that is a safety risk.

**Change.** None in code. When the product owner approves internet pump control and the Receiver item BE-2 is done, set `PUMP_COMMANDS_ENABLED=True` in the deployment environment. Do not change the default in code.

**Check.** After enabling in a test environment, a `PUMP_START` to a Receiver on a test site returns 202, and the command reaches the Receiver.

---

## Items that are not server code

- BE-2 (Receiver refuses commands without `exp`) and BE-3 (Receiver certificate and password): firmware work. See `docs/FIX_REQUESTS_29-12-2026.md` section 2.1.
- BE-9 (firmware document omits `pump_limit_out_of_range`): update the firmware document. See `docs/FIX_REQUESTS_29-12-2026.md` section 2.1.
- S1 to S28 (configuration answers): the file `SERVER_ANSWERS_CONFIGURATION_29-12-2026.md` was not provided. Check each answer against the code once the file is available.

## Closed items

- BE-6, battery warning: the server now uses 3000 mV and 3200 mV thresholds, the same as the app, and `< 20 %` only when no voltage is sent (`apps/data_api/alerts.py` lines 26 to 41). No change needed. Decision D-3 can be closed.
- BE-7 (app side): the app shows "could not be sent" for a 503 on send (PR #165). Server check still open: a retry with the same `Idempotency-Key` must deliver the command once (see `retry_undelivered`, `apps/data_api/views.py` around line 170).
