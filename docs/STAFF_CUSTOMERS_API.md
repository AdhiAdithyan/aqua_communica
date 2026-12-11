# Staff customers API (for the server team)

The AQUA Staff app has a **My customers** tab for dealers and company executives. It lists the customers allocated to the signed-in staff member and lets them set up each customer site on site. None of these endpoints exist on the server yet. Until they do, the app uses `FakeStaffApi` (`lib/data/customers.dart`), which returns exactly these shapes (`USE_FAKE_DATA=true`, the default).

- **Base path:** `DATA_API_PATH` (default `/api/v1`), the same as the tank data API.
- **Auth:** `Authorization: Bearer <access>`, the same as the rest of the API.
- **Roles:**
  - `dealer` and `executive` only.
  - Every other role gets 403.
  - A customer or site that is not allocated to the caller returns 403 (or 404, so its existence is not revealed).
- **Errors:** `{"detail": "..."}`, or field errors in DRF style: `{"email": ["..."]}`. The app shows the message as it is.

## Allocation

The app does not choose who is allocated to whom; it only reads it. The server needs a link from each customer (`parent_user`) to the staff members it is allocated to. How that link is stored (for example, a `dealer` foreign key on the customer, plus executives seeing all customers or a region) is the server's decision.

## Shapes

```jsonc
// Customer
{
  "id": "C1",
  "name": "Anil Kumar",
  "email": "anil.k@example.in",
  "phone": "+91 98470 11111",        // optional
  "address": "Thrissur, Kerala",     // optional
  "sites": [CustomerSite],
  "users": [CustomerUser]
}

// CustomerSite: the same siteId as GET /sites and /sites/{id}/level
{
  "siteId": "S1",
  "name": "Home – overhead tank",
  "location": "Thrissur",            // optional
  "devices": [{"uid": "10000001", "cls": "TX", "type": "transmitter", "name": "SN-TX-1001"}],
  "settings": SiteSettings
}

// SiteSettings
{
  "pumpMaxRunMin": 30,   // 5–120: the server stops the pump after this many minutes
  "lowAlarmPct": 25,     // 0 (off), 25 or 50: raise LOW_WATER at or below this level
  "offlineAlertMin": 15  // 10–120: raise DEVICE_OFFLINE after this many minutes without data
}

// CustomerUser
{"id": 11, "email": "anil.k@example.in", "name": "Anil Kumar", "role": "parent_user"}  // or child_user
```

`cls` is one of `TX`, `GW`, `RX`, `FR` (both repeater types), or `PC` (pump controller).

## Endpoints

| Method and path | Body | Returns | Notes |
|---|---|---|---|
| `GET /customers` | | `{"items": [Customer]}` or `[Customer]` | Only the caller's allocated customers |
| `GET /customers/{id}` | | `Customer` | |
| `POST /customers/{id}/sites` | `{"name", "location"?}` | `CustomerSite` (201) | Name is required |
| `PATCH /sites/{siteId}` | `{"name", "location"}` | `CustomerSite` | `location: null` clears it |
| `POST /sites/{siteId}/devices` | `{"serial_number", "device_type"}` | `SiteDevice` (201) | See the device rules below |
| `DELETE /sites/{siteId}/devices/{uid}` | | 204 | Unlinks the device from the site; the registration stays |
| `PUT /sites/{siteId}/settings` | `SiteSettings` | `SiteSettings` | 400 if a value is out of range |
| `POST /customers/{id}/users` | `{"email", "first_name", "last_name"}` | `CustomerUser` (201) | Creates a `child_user` and emails them a link to set a password |
| `DELETE /customers/{id}/users/{userId}` | | 204 | 403 for the account holder (`parent_user`) |

**Device assignment rules** (the app shows the server's message):
- The serial number must belong to a device that production registered through `apk-1/register-device/`. Otherwise return 404: "No registered device has this serial number."
- The `device_type` must match the registered type. Otherwise return 400.
- A device already on another site returns 409 with `code: device_assigned`.
- A site holds one TX, one GW and one RX. A second one returns 409 with `code: class_taken`: "This site already has a RX. Remove it first." Repeaters (FR) and pump controllers are not limited.
- `device_type` values are the same as in register-device: `transmitter`, `receiver`, `gateway`, `repeater_l1`, `repeater_l2`, `pump_controller`.

## Receiver pump mode over Bluetooth

There is no new endpoint for this. The app signs the change through the existing `POST /devices/{rx}/ble-command` with:
- `cmd: 3` (CONFIG)
- `arg1`: mode bits (b0 START_HOLD, b1 STOP_UNTIL_START)
- `arg2`: pulse length, 1–10 s

This follows `AQUA_PHONE_DEVICE_INTERFACE_v0.9.md` section 2.2. The server must:
- put `arg1` into frame byte [6] and `arg2` into byte [7];
- allow CONFIG for `dealer` and `executive` only;
- keep `parent_user` and `child_user` to START and STOP (Phase 2a brief, section 9).

The app checks the AQRA read-back ([10] mode, [11] pulse) against what it sent.
