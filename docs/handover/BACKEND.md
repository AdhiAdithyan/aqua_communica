# Backend / server developer

Source: `apps/apk/views/apk/production/device.py` in the recovered copy of `Backend.zip`. The zip is truncated (no end-of-central-directory record); 455 files were recovered from the local headers. Line numbers below are from that recovered copy. **Check them against the live server code before you change anything.**

Endpoints the app uses (all in `device.py`): `create-device`, `recreate-device`, `reset-device`, `replace-device`, `device-details`, `device-registration-status`. The contract is in `docs/API.md`.

**Do not share** the recovered copy's `.env`. It was not read for this review and must not leave the server team.

## 1. Repeat re-issue of an old serial from another unit (A-1, server side) (OPEN, decision)

**Problem:** a second `recreate-device` with the same old serial returns the same new device (`device.py:482-488`). The app fix (PR #128) stops the app from sending it, but another client, or the same unit through a repeat, still gets the same number.

**Example:**
1. Unit A re-issues old `202611GW00000003`; the server returns new `...10`.
2. Unit B (or any client) sends `previous: {sl_no: "202611GW00000003"}`.
3. The server returns `...10` again.
4. Units A and B now hold the same identity.

**Options:**

| Option                                                                                                                 | Pros                                                | Cons                                                                        |
| ---------------------------------------------------------------------------------------------------------------------- | --------------------------------------------------- | --------------------------------------------------------------------------- |
| A. Refuse a repeat unless it comes from the same user and the same Bluetooth unit                                      | Stops the duplicate.                                | The call does not carry the Bluetooth address today; a new field is needed. |
| B. Refuse any repeat after the first success, but keep the same answer for a repeat within a short window (lost reply) | Keeps the lost-answer case that the app depends on. | The window length needs an owner decision.                                  |
| C. Keep as is; rely on the app                                                                                         | No change.                                          | Any other client can duplicate.                                             |

**Recommendation:** B, with the window set by the owner.

**Check:** a server test: second re-issue within the window → same answer; after the window → refused. A test of a different user → refused.

## 2. Stranded STOCK numbers (A-13, server side) (OPEN, decision)

**Problem:** `create-device` makes a number in STOCK. Only a `fail` report deletes it (`device.py:296-299`). A number that is never written and never reported stays STOCK forever.

**Example:** the app creates `...12`; the technician closes Give Life before writing. `...12` stays STOCK. No one holds it, and it is never given out again.

**Options:**

| Option                                                                        | Pros              | Cons                                                                                     |
| ----------------------------------------------------------------------------- | ----------------- | ---------------------------------------------------------------------------------------- |
| A. Expire unused STOCK numbers after N hours                                  | Cleans the stock. | A technician still writing could lose the number. Choose N with care (for example 24 h). |
| B. Keep as is; the app keeps the number on the phone and resumes it (PR #140) | No server change. | Only helps the same phone.                                                               |

**Recommendation:** B now (the app fix is merged). A is an owner policy decision for N.

**Check:** the expiry job never touches a number with a report in progress.

## 3. Reset refused for an assigned device (A-15, server side) (keep, app text done)

**Source:** `reset-device` refuses a device assigned to a user or dealer (`device.py:569-573`, `device_assigned`, 409). A tank-linked device has its own message (`device.py:574-578`, `device_on_tank`, 409: "Remove it from the tank first").

**Example:** a unit on a customer site. The app now says "Ask the server admin to remove it from that account, then reset it." (PR #142).

**Options:**

| Option                                                   | Pros                             | Cons                                                                                              |
| -------------------------------------------------------- | -------------------------------- | ------------------------------------------------------------------------------------------------- |
| A. Keep the refusal; the app says "ask the server admin" | Nothing changes on the server.   | Technician must call an admin.                                                                    |
| B. Admin unassign endpoint                               | Self-service for the right role. | New endpoint and a permission rule; a customer could lose a device silently if the rule is wrong. |

**Recommendation:** A. B only if the business asks for it.

## 4. `uuid` in device data (A-18, server side) (decision)

**Problem:** `device_data` (`device.py:31-52`) has no `uuid`. The app's model has the field and keeps it when present (PR #146). The label and export show no UUID while the server does not send it.

**Options:**

| Option                         | Pros                                 | Cons                                                    |
| ------------------------------ | ------------------------------------ | ------------------------------------------------------- |
| A. Add `uuid` to `device_data` | One source of truth; labels show it. | Server change; check the migration if the field is new. |
| B. Keep as is                  | No change.                           | Labels stay without a UUID.                             |

**Recommendation:** decide with the label owner. The app works without it.

## 5. Success report for a reset number (A-10, server side) (keep)

**Source:** a success report for a reset number returns 404 `device_reset` (`device.py:218-224`).

**Options:**

| Option                           | Pros                                                               | Cons                                                    |
| -------------------------------- | ------------------------------------------------------------------ | ------------------------------------------------------- |
| A. Keep 404                      | The number is dead; the report is wrong; other clients learn that. | The app must handle the special case (done in PR #137). |
| B. Return 200 with `reset: true` | Simpler client.                                                    | Hides a real error from other clients.                  |

**Recommendation:** A. The app handles it.

## 6. Reset message on device-details (A-14, server side) (optional)

**Source:** `device-details` on a reset device returns 404 with code `device_reset` and the message "Device not found." (`device.py:162-164`). The app builds its own text: "This number was reset. Give the device a new number with Give Life." (PR #141).

**Option:** put a clear message in the server reply, so every client can show it. Optional; the app text covers it.

## 7. Registration only on report (A-12, server side) (note)

**Source:** a number is registered only when the success report arrives (`device.py:229-268`). Before that the number is STOCK. The app now keeps the success report on the phone until the server answers (PR #139), so a lost report is sent again.

**Check:** a second success report for the same number answers as a repeat (`409 already_registered` in the demo; confirm the live server answers the same way).

## 8. Backend evidence and gaps

- `Backend.zip` is truncated; the recovered copy is partial. Confirm every path above in the live repository.
- The source list (`APP MISMATCHES ... 28-12-2026.md`) names "server item S-2" for A-31. That item is not in the document and is not in the recovered copy. Ask the owner what S-2 is.
