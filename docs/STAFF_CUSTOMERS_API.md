# Staff customers API (for the server team)

The AQUA Staff app has a **Customers** tab (screen title "My customers") for dealers and company executives. It lists the customers allocated to the signed-in staff member and lets them set up each customer site on site. The AQUA COMMUNICA app uses the same endpoints for its **Home** tab, where customers see and manage their own account (see Customer access). None of these endpoints exist on the server yet. Until they do, the app uses `FakeStaffApi` (`lib/data/customers.dart`), which returns exactly these shapes (`USE_FAKE_DATA=true`, the default).

- **Base path:** `DATA_API_PATH` (default `/api/v1`), the same as the tank data API.
- **Auth:** `Authorization: Bearer <access>`, the same as the rest of the API.
- **Roles:**
  - `dealer` and `executive`, for the customers allocated to them.
  - `dealer_executive`, with the same rights as a dealer, for the dealer's customers in their district.
  - `parent_user` and `child_user`, for their own account only (see Customer access).
  - Every other role gets 403.
  - A customer or site that is not allocated to the caller, or not the caller's own, returns 403 (or 404, so its existence is not revealed).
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
  "location": "Thrissur",            // optional; sites with the same location are shown together
  "tank": TankInfo,                  // null or missing on sites saved before it was required
  "devices": [{"uid": "10000001", "cls": "TX", "type": "transmitter", "name": "SN-TX-1001"}],
  "settings": SiteSettings
}

// TankInfo: information only; type, capacityL and sensorCount are required when a site is added or edited; heightCm may be null
{
  "type": "overhead",    // overhead, underground, ground or other
  "typeName": null,      // the user's own words, up to 40 characters; required when type is "other", else null
  "heightCm": 150,       // 10–3000
  "capacityL": 1000,     // 1–1000000
  "sensorCount": 4,      // 1–4 level probes (R1–R4)
  "material": "steel",   // plastic, concrete, aluminium, steel, fibreglass, brick or other; optional
  "materialName": null,  // the user's own words, up to 40 characters; required when material is "other", else null
  "shape": "cylindrical",// cylindrical, rectangular, square or other; optional
  "widthCm": 120         // 10–3000; optional; the diameter for a cylindrical tank
}

// SiteSettings
{
  "pumpMaxRunMin": 30,   // 5–60 (the Receiver holds at most 60)
  "lowAlarmPct": 25,     // 0 (off), 25 or 50: raise LOW_WATER at or below this level
  "offlineAlertMin": 15  // 10–120: stored; the server does not use it yet (COMM_LOSS is raised after a fixed 10 min)
}

// CustomerUser
{"id": 11, "email": "anil.k@example.in", "name": "Anil Kumar", "role": "parent_user"}  // or child_user
```

`cls` is one of `TX`, `GW`, `RX`, `FR` (repeater).

## Endpoints

| Method and path                           | Body                                   | Returns                                 | Notes                                                                                                                                                                                                                                         |
| ----------------------------------------- | -------------------------------------- | --------------------------------------- | --------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| `GET /customers`                          |                                        | `{"items": [Customer]}` or `[Customer]` | Only the caller's allocated customers                                                                                                                                                                                                         |
| `GET /customers/{id}`                     |                                        | `Customer`                              |                                                                                                                                                                                                                                               |
| `GET /customers/me`                       |                                        | `Customer`                              | Customers only: the caller's own account. For a `child_user`, the account they belong to                                                                                                                                                      |
| `POST /customers/{id}/sites`              | `{"name", "location"?, "tank"}`        | `CustomerSite` (201)                    | Name is required. 400 if the tank type (or `typeName` for `other`), capacity or number of sensors is missing, or a tank value is out of range. One site is one tank: a location with several tanks has several sites with the same `location` |
| `PATCH /sites/{siteId}`                   | `{"name", "location", "tank"}`         | `CustomerSite`                          | `location: null` clears it; a null field in `tank` clears that field. 400 if the tank type (or `typeName` for `other`), capacity or number of sensors is missing, or a tank value is out of range                                             |
| `POST /sites/{siteId}/devices`            | `{"serial_number", "device_type"}`     | `SiteDevice` (201)                      | See the device rules below                                                                                                                                                                                                                    |
| `POST /sites/{siteId}/devices`            | `{"uid"}`                              | `SiteDevice` (201)                      | Shares a Gateway or repeater already on another of the same customer's sites. 404 if the customer has no such device                                                                                                                          |
| `PUT /sites/{siteId}/devices/{uid}`       | `{"serial_number", "device_type"}`     | `SiteDevice` (200)                      | Replaces device `uid` with a new one, see the replacement rules below                                                                                                                                                                         |
| `DELETE /sites/{siteId}/devices/{uid}`    |                                        | 204                                     | Unlinks the device from this site only; other sites sharing it keep it, and the registration stays                                                                                                                                            |
| `PUT /sites/{siteId}/settings`            | `SiteSettings`                         | `SiteSettings`                          | 400 if a value is out of range                                                                                                                                                                                                                |
| `POST /customers/{id}/users`              | `{"email", "first_name", "last_name"}` | `CustomerUser` (201)                    | Creates a `child_user` and emails them a link to set a password                                                                                                                                                                               |
| `DELETE /customers/{id}/users/{userId}`   |                                        | 204                                     | 403 for the account holder (`parent_user`)                                                                                                                                                                                                    |
| `POST /customers/{id}/transfer-ownership` | New owner, see below                   | 204                                     | `parent_user`, own account only. Sends an `Idempotency-Key`                                                                                                                                                                                   |

**Transfer ownership** (route on the server; not yet tested with the app). The account holder hands all tanks and devices to a new owner.

```jsonc
// body: as apk/create-parent-user/, without password, confirm_password and client_type
{"first_name": "Ravi", "last_name": "Menon", "email": "ravi@example.in", "phone_number": "9847022222",
 "address": "2 Lake Road", "district": "Ernakulam", "state": "Kerala", "pincode": "682001", "gst_number": "…"}   // gst_number optional
```

The server does all of this in one transaction, or none of it:
1. Creates a `parent_user` account for the new owner with a generated password. An email that already has an account returns 400 with the message on `email`, and nothing moves.
2. Moves every site of the customer, with its devices, settings, history and alerts, and the dealer allocation.
3. Removes the previous owner's `child_user` accounts from the sites. The previous owner keeps an account with no sites, and `GET /customers/me` still answers for it.
4. From then on refuses pump commands and `ble-command` signing for these devices from the previous owner and their family.

Then it emails the username (the email address) and password to the new owner. Make the password temporary and ask for a new one at the first sign-in, because email is not private. If the email fails, keep the transfer and let support send it again. Never return the password to the app or write it in a log.

The same `Idempotency-Key` again returns the first result: the app resends after a lost answer. 400 when the customer has no sites.

**Device assignment rules** (the app shows the server's message):
- The serial number must belong to a device that production registered through `apk/register-device/`. Otherwise return 404: "No registered device has this serial number."
- The `device_type` must match the registered type. Otherwise return 400.
- Tanks (sites) of **one customer** may share a Gateway (GW) or a repeater (FR). Assigning it to a second site, by `serial_number` or by `uid`, adds the same device to that site, and `devices` lists it with the same `uid` on each.
- A TX, RX or PC already on another site, any device already on this site, and any device on another customer's site return 409 with `code: device_assigned`. A TX reads one tank, and a Receiver profile holds one TX UID.
- The server must match readings to a tank by the record's TX UID, never by the Gateway UID. An offline Gateway affects every site that shares it.
- **To confirm with the firmware team:** spec v1.1 section 2 says a Gateway collects from one TX or one FR#2 (`SET_SOURCE` takes one `srcUid`). A Gateway shared by several tanks therefore needs an FR#2 that carries all their TXs, or a firmware change.
- A site holds one TX, one GW and one RX. A second one returns 409 with `code: class_taken`: "This site already has a RX. Remove it first." Repeaters (FR) are not limited.
- `device_type` values are the same as in register-device: `transmitter`, `receiver`, `gateway`, `repeater`. Assign and replace also accept `repeater_l1` and `repeater_l2` (stored as `repeater`).

**Mapping a device** (Assign and Replace), in this order:
1. `POST /AQUACOMMUNICA/apk/check-device-serial/`: is the device free? The answer holds its `encrypted_uuid`.
2. Bluetooth: the app sends the serial number and `encrypted_uuid` to the device and waits up to 60 s for its confirmation. **Pending: the firmware's command is not documented yet.** Demo data uses a dummy that always confirms (`DummyDeviceLink`); with the real server the app stops here (`UnavailableDeviceLink`), so it never reports a device that did not confirm.
3. `POST /sites/{siteId}/devices` (or `PUT` to replace): the device is mapped. If this call fails, the app offers Try again, which repeats only this step.

Sharing a Gateway or repeater by `uid` skips these steps: it is already mapped to the customer.

Open on the server: `check-device-serial/` (`apps/apk/.../customer/device.py`). The 24-12 server audit says `parent_user`, `dealer`, `executive` and `dealer_executive` may call it. Not checked on a live server yet (see FIRMWARE_SERVER_APP_REPORT section 4.8). It answers 409 for every device that has an owner or a dealer. It must also accept a device allocated to the customer's own dealer, and one that was removed from a site of the same customer, or these can never be assigned again.

**Device replacement rules** (`PUT /sites/{siteId}/devices/{uid}`):
- The new device must be registered (else 404) and on no site at all (else 409 `device_assigned`), and must be the same class as the old one (else 400).
- Allowed for `dealer`, `executive`, `dealer_executive` (their customers) and `parent_user` (own sites). 403 for `child_user`.
- It is one transaction. If it fails, the old device stays.
- When other sites of the customer share the old device, the new one replaces it on all of them.
- The old device is only unlinked. Its registration and readings stay, and it can be assigned again.
- The server must send the new link to the hardware: a Receiver profile holds its TX UID, and a Gateway its `srcUid`. A new Receiver also needs the site's pump settings.
- Recommended: refuse replacing a Receiver with 409 while its pump is running, because the old Receiver can then no longer be stopped from the app.

## Customer access

|                                                | `parent_user` (account holder) | `child_user` (family member) |
| ---------------------------------------------- | ------------------------------ | ---------------------------- |
| `GET /customers/me`, `GET /customers/{own id}` | yes                            | yes                          |
| `GET /customers`                               | 403                            | 403                          |
| Add and rename sites                           | yes                            | 403                          |
| Assign, replace and remove devices             | yes                            | 403                          |
| `PUT /sites/{siteId}/settings`                 | yes                            | 403                          |
| Add and remove family members                  | yes                            | 403                          |
| Transfer ownership                             | yes                            | 403                          |
| Receiver pump mode (CONFIG)                    | yes                            | 403                          |
| Pump START and STOP                            | yes                            | yes                          |

Device registration (`apk/create-device/`) stays with `production`. The app hides what a role may not do, but the server must enforce this table itself.

## Receiver pump mode over Bluetooth

There is no new endpoint for this. The app signs the change through the existing `POST /devices/{rx}/ble-command` with:
- `cmd: 3` (CONFIG)
- `arg1`: mode bits (b0 START_HOLD, b1 STOP_UNTIL_START)
- `arg2`: pulse length, 1–10 s

This follows `AQUA_PHONE_DEVICE_INTERFACE_v0.9.md` section 2.2. The server must:
- put `arg1` into frame byte [6] and `arg2` into byte [7];
- allow CONFIG for `dealer`, `executive` and `dealer_executive`, and for `parent_user` on their own Receivers;
- keep `child_user` to START and STOP.

This changes the Phase 2a brief (section 9), which kept `parent_user` to START and STOP as well.

The app checks the AQRA read-back ([10] mode, [11] pulse) against what it sent.
