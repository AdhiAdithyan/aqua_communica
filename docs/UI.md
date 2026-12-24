# UI reference

How the AQUA COMMUNICA and AQUA Staff screens look and behave, as the code builds them. For layouts in ASCII, see [WIREFRAMES.md](WIREFRAMES.md). For what each role may do, see [SRS.md](SRS.md) and the [user guides](user-guides/). When the code and this document differ, the code is right: fix the document.

## 1. Look and feel

Theme: `lib/features/common/theme.dart` (`Aqua` tokens, `Aqua.theme()`), Material 3, light only.

### Colours

| Token                                       | Hex                               | Used for                        |
| ------------------------------------------- | --------------------------------- | ------------------------------- |
| `Aqua.primary`                              | `#006673`                         | Primary actions, selected state |
| `Aqua.primaryContainer`                     | `#008090`                         | Primary gradient and emphasis   |
| `Aqua.secondary`                            | `#1B4965`                         | Secondary accents               |
| `Aqua.secondaryContainer`                   | `#D3E7F3`                         | Primary status pill background  |
| `Aqua.tertiary`                             | `#8D4B0C`                         | Tertiary accent                 |
| `Aqua.error` / `errorContainer`             | `#BA1A1A` / `#FFDAD6`             | Errors, alert pills             |
| `Aqua.success` / `successContainer`         | `#127A4E` / `#D3F4E3`             | Running pump, good level        |
| `Aqua.warning` / `warningContainer`         | `#9A5B00` / `#FFE8C2`             | Low level, warnings             |
| `Aqua.background`                           | `#F4F8FA`                         | Page background                 |
| `Aqua.surfaceLowest` … `surfaceHighest`     | `#FFFFFF` … `#CADCE5`             | Card and surface layers         |
| `Aqua.outline` / `outlineVariant`           | `#627A84` / `#C2D4DC`             | Borders, dividers               |
| `Aqua.water` / `waterDeep` / `waterSurface` | `#1E7A89` / `#006673` / `#7FC3CE` | Tank water, level graphics      |

Status pills take one of five tones (`Tone` in `lib/features/common/widgets.dart`): `primary`, `success`, `warning`, `error`, `neutral`. Colour is never the only signal: every pill also carries a text label.

### Type

| Role         | Font           | Token                           |
| ------------ | -------------- | ------------------------------- |
| Headings     | Saira          | `Aqua.display`                  |
| Body and UI  | Be Vietnam Pro | `Aqua.body`                     |
| Numbers, IDs | Fragment Mono  | `Aqua.mono`, `monoSm`, `monoMd` |

### Shape

Corner radii: `rSm` 6, `r` 12, `rMd` 16, `rLg` 20, `rXl` 28 (`Aqua.rSm` … `Aqua.rXl`). Cards use `AquaCard`. Navigation bar height is 72.

## 2. Navigation

The bottom `NavigationBar` is built in `lib/features/home/home_shell.dart`. Tabs depend on the signed-in role. Hidden tabs keep their state but stop animating.

| Role                                | Tabs, left to right                  |
| ----------------------------------- | ------------------------------------ |
| parent_user (customer)              | Tanks, Home, Alerts, Nearby, Account |
| child_user (family member)          | Home only (logout button on Home)    |
| dealer, executive, dealer_executive | Customers, Alerts, Nearby, Account   |
| production                          | Register, Nearby, Account            |

Tab labels and icons:

| Tab       | Icon (outline / selected)                      | Screen                                |
| --------- | ---------------------------------------------- | ------------------------------------- |
| Tanks     | `water_drop_outlined` / `water_drop`           | `sites/sites_screen.dart`             |
| Home      | `home_outlined` / `home`                       | `customers/my_home_screen.dart`       |
| Customers | `people_outline` / `people`                    | `customers/customers_screen.dart`     |
| Register  | `add_box_outlined` / `add_box`                 | `devices/register_device_screen.dart` |
| Alerts    | `notifications_outlined` / `notifications`     | `alerts/alerts_screen.dart`           |
| Nearby    | `sensors_outlined` / `sensors`                 | `ble/nearby_screen.dart`              |
| Account   | `manage_accounts_outlined` / `manage_accounts` | `account/account_screen.dart`         |

The two apps differ only in which role can sign in (see [BUILD_AND_RELEASE.md](BUILD_AND_RELEASE.md)). The customer app never shows the Customers or Register tabs; the staff app never shows Tanks or Home.

## 3. Screens

Screen files are under `lib/features/`. Layouts are drawn in [WIREFRAMES.md](WIREFRAMES.md) (section number in the last column).

### 3.1 Before sign-in

| Screen                               | Flavor   | What the user sees and does                                                                            | Wireframe |
| ------------------------------------ | -------- | ------------------------------------------------------------------------------------------------------ | --------- |
| `auth/splash_screen.dart`            | both     | Shown while the stored session is restored                                                             | 1, 2      |
| `auth/login_screen.dart`             | both     | Email (password for staff only); flavor-specific text; message if the account belongs to the other app | 1, 2      |
| `auth/register_screen.dart`          | customer | New parent_user account; also used to name the new owner in a transfer                                 | 1         |
| `auth/otp_screen.dart`               | both     | 4-digit emailed code (customer; staff only if a staff response asks for one)                           | 3         |
| `license/license_screen.dart`        | staff    | Customer ID, and company registration tab; runs before sign-in                                         | 2         |
| `license/license_card.dart`          | staff    | Licence card with "Check license" button; shows the result                                             | 2         |
| `license/license_register_form.dart` | staff    | Registration form with "Register" button                                                               | 2         |

### 3.2 Tanks and alerts (customers, Alerts tab for all but production)

| Screen                         | Where it is reached  | What the user sees and does                                           | Wireframe |
| ------------------------------ | -------------------- | --------------------------------------------------------------------- | --------- |
| `sites/sites_screen.dart`      | Tanks tab            | One card per site: level, pump state, "No connection" note when stale | 4         |
| `tank/tank_detail_screen.dart` | Tap a tank           | Live level, bands, inflow, battery, pump START/STOP                   | 5         |
| `history/history_screen.dart`  | Tank page, "History" | 24 h or 7 days step chart of the level                                | 6         |
| `alerts/alerts_screen.dart`    | Alerts tab           | Open and cleared alerts; acknowledge                                  | 7         |

### 3.3 Home, sites and family (customers and staff with a customer)

| Screen                                  | Where it is reached                                 | What the user sees and does                                                     | Wireframe |
| --------------------------------------- | --------------------------------------------------- | ------------------------------------------------------------------------------- | --------- |
| `customers/my_home_screen.dart`         | Home tab (parent_user, child_user)                  | Own account: sites, devices, settings, family; Transfer ownership (parent_user) | 8, 9      |
| `customers/customers_screen.dart`       | Customers tab (dealer, executive, dealer_executive) | Allocated customers; search                                                     | 11        |
| `customers/customer_detail_screen.dart` | Tap a customer                                      | Contact, sites, family users; Transfer ownership                                | 11        |
| `customers/site_config_screen.dart`     | Tap a site                                          | Site details, devices, pump and alarm settings                                  | 10        |
| `customers/receiver_config_screen.dart` | Site page, "Receiver settings"                      | Pump mode of a Receiver over Bluetooth (CONFIG 0x03)                            | 15        |
| `customers/tank_fields.dart`            | Site settings form                                  | Tank type and sensor count dropdowns (`TankFields`)                             | 10        |

Read-only family users (child_user) see a lock note at the top and greyed controls. Device, settings and family changes are not offered to them; pump START/STOP stays available.

### 3.4 Devices (production)

| Screen                                | Where it is reached          | What the user sees and does                                                          | Wireframe |
| ------------------------------------- | ---------------------------- | ------------------------------------------------------------------------------------ | --------- |
| `devices/register_device_screen.dart` | Register tab                 | Three buttons: Give Life To Device, Reset Device, Replace device; device list        | 12        |
| `devices/give_life_screen.dart`       | Give Life To Device          | Type, Bluetooth scan, read, create or change, write identity, read back, print label | 12        |
| `devices/device_service_screen.dart`  | Reset Device, Replace device | Reset clears the device; replace writes identity to a blank device                   | 12        |
| `devices/given_devices_screen.dart`   | From Register                | Completed devices: search, type filter, Export (CSV), Reset and Replaced marks       | 12        |
| `devices/device_choice.dart`          | Give Life, device type step  | Device type tiles with signal strength text (`DeviceChoice`)                         | 12        |
| `devices/printer_screen.dart`         | From Register                | Find, pair and choose the 2-inch printer (Android only)                              | 12        |
| `devices/print_label.dart`            | After a device is finished   | Identity details and label printing on the paired printer (`PrintLabel`)             | 12        |

### 3.5 Nearby and Bluetooth control (all but production)

| Screen                       | Where it is reached | What the user sees and does                                                                   | Wireframe |
| ---------------------------- | ------------------- | --------------------------------------------------------------------------------------------- | --------- |
| `ble/nearby_screen.dart`     | Nearby tab          | Bluetooth scan for transmitters and Receivers; production sees Receivers but cannot open them | 13        |
| `ble/rx_control_screen.dart` | Tap a Receiver      | Pump START/STOP over Bluetooth; Reconnect when the link is lost                               | 14        |

### 3.6 Account

| Screen                        | Where it is reached | What the user sees and does                                | Wireframe |
| ----------------------------- | ------------------- | ---------------------------------------------------------- | --------- |
| `account/account_screen.dart` | Account tab         | Profile, role, server, licence (staff), demo note, log out | 16        |

## 4. Shared components

Defined in `lib/features/common/widgets.dart`:

| Component                                              | Purpose                                                                                                                                                                                             |
| ------------------------------------------------------ | --------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| `AquaCard`                                             | Standard card surface                                                                                                                                                                               |
| `StatusPill` (`Tone`)                                  | Small rounded status label, optional dot or icon                                                                                                                                                    |
| `SectionHeader`                                        | Section title inside a screen                                                                                                                                                                       |
| `FieldLabel`                                           | Label above a form field                                                                                                                                                                            |
| `NoteBox`, `OfflineNote`                               | Notes: informational, and "No connection" note                                                                                                                                                      |
| `ErrorView`                                            | Error with message and [Try again]                                                                                                                                                                  |
| `OpenSettingsButton`                                   | Opens system settings when a permission is blocked                                                                                                                                                  |
| `TankGauge`, `LevelBandLadder`                         | Tank level graphic and band ladder (spec section 15)                                                                                                                                                |
| `StatCell`, `IconTile`                                 | Figure with label; icon in a tile                                                                                                                                                                   |
| `BrandMark`, `AquaTitle`, `AnimatedBrandMark`          | Brand mark and title; animated mark on splash                                                                                                                                                       |
| `DeviceFooter` (`lib/features/common/app_footer.dart`) | Bottom line under every screen of both apps, added in `AquaApp` (`lib/app.dart`) through `MaterialApp.builder`: device ID (as sent through the license, fetched as in SIL WhatsApp) and app version |

Error and Bluetooth message wording: `errorText`, `bleErrorText`, `scanErrorText`, `bleConnectError` in the same file.

## 5. States

Every data screen shows these states (wording from [WIREFRAMES.md section 17](WIREFRAMES.md#17-common-states)):

| State                                | Shows                                                                                             |
| ------------------------------------ | ------------------------------------------------------------------------------------------------- |
| Loading                              | Centred spinner                                                                                   |
| First load failed                    | Cloud icon, message, [Try again]                                                                  |
| Refresh failed, data shown           | Last data and "No connection. Showing the last update; it refreshes when the connection is back." |
| Read-only (family)                   | Lock note at top, greyed controls                                                                 |
| Bluetooth link lost / connect failed | Message and [Reconnect]                                                                           |
| Empty list                           | One-line hint, for example "No customer matches."                                                 |

Polling: tank level and alerts refresh 30 s after each answer. A failed poll keeps the last data (see [FLOWCHARTS.md](FLOWCHARTS.md)).

## 6. APIs per screen

Which server calls each screen makes. Endpoint shapes are in [API.md](API.md); the staff customers endpoints are in [STAFF_CUSTOMERS_API.md](STAFF_CUSTOMERS_API.md). Paths without `/AQUACOMMUNICA/` are under `DATA_API_PATH` (default `/api/v1`). `GET`, and writes sent with an `Idempotency-Key`, are retried on no answer (see [FLOWCHARTS.md](FLOWCHARTS.md)). Every call sends the bearer token; an expired token is refreshed with `POST /AQUACOMMUNICA/web/core/token/refresh/` before it is retried.

"Bluetooth" means the screen talks to the device over BLE and makes no server call for that step, except where the server signs a frame (`ble-command`).

| Screen                                                                             | Reads                                                                                                        | Writes                                                                                                                                                                                                                                                              | Bluetooth                                                      |
| ---------------------------------------------------------------------------------- | ------------------------------------------------------------------------------------------------------------ | ------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- | -------------------------------------------------------------- |
| Splash                                                                             | none (restores the stored session)                                                                           | none                                                                                                                                                                                                                                                                | none                                                           |
| Login (`login_screen.dart`)                                                        | none                                                                                                         | `POST /AQUACOMMUNICA/apk/login/`                                                                                                                                                                                                                                    | none                                                           |
| OTP (`otp_screen.dart`)                                                            | none                                                                                                         | `POST /AQUACOMMUNICA/apk/login/verify-otp/`                                                                                                                                                                                                                         | none                                                           |
| Register (`register_screen.dart`)                                                  | none                                                                                                         | `POST /AQUACOMMUNICA/apk/create-parent-user/`; transfer: `POST /customers/{id}/transfer-ownership`                                                                                                                                                                  | none                                                           |
| Licence (`license_screen.dart`, `license_card.dart`, `license_register_form.dart`) | none                                                                                                         | none                                                                                                                                                                                                                                                                | none. Validation is on the Softland licence server, not AQUA's |
| Account (`account_screen.dart`)                                                    | none                                                                                                         | `POST /AQUACOMMUNICA/apk/logout/`                                                                                                                                                                                                                                   | none                                                           |
| Tanks (`sites_screen.dart`)                                                        | `GET /sites`; `GET /sites/{id}/level` every 30 s                                                             | none                                                                                                                                                                                                                                                                | none                                                           |
| Live tank (`tank_detail_screen.dart`)                                              | `GET /devices/{uid}`; `GET /sites/{id}/level` every 30 s; `GET /commands/{cmdId}` while a pump command waits | `POST /devices/{rxUid}/commands` (pump START/STOP)                                                                                                                                                                                                                  | Receiver only: see Receiver control                            |
| Level history (`history_screen.dart`)                                              | `GET /devices/{txUid}/levels`                                                                                | none                                                                                                                                                                                                                                                                | none                                                           |
| Alerts (`alerts_screen.dart`)                                                      | `GET /alerts`; `GET /customers` and `GET /sites` for site names                                              | `POST /alerts/{id}/ack`                                                                                                                                                                                                                                             | none                                                           |
| Nearby (`nearby_screen.dart`)                                                      | none                                                                                                         | none                                                                                                                                                                                                                                                                | scan for transmitters and Receivers                            |
| Receiver control (`rx_control_screen.dart`)                                        | none                                                                                                         | `POST /devices/{rxUid}/ble-command` (signed frame, per command)                                                                                                                                                                                                     | connect, status, command                                       |
| Receiver settings (`receiver_config_screen.dart`)                                  | none                                                                                                         | `POST /devices/{rxUid}/ble-command` (CONFIG 0x03)                                                                                                                                                                                                                   | connect, status, command                                       |
| Home (`my_home_screen.dart`)                                                       | `GET /customers/me`                                                                                          | none                                                                                                                                                                                                                                                                | none                                                           |
| Customers (`customers_screen.dart`)                                                | `GET /customers`                                                                                             | none                                                                                                                                                                                                                                                                | none                                                           |
| Customer detail (`customer_detail_screen.dart`)                                    | `GET /customers/{id}`; `GET /sites`; `GET /alerts`                                                           | `POST /customers/{id}/sites`; `POST /customers/{id}/users`; `DELETE /customers/{id}/users/{userId}`; transfer: `POST /customers/{id}/transfer-ownership`                                                                                                            | none                                                           |
| Site page (`site_config_screen.dart`)                                              | `GET /customers/{id}`; `GET /sites`                                                                          | `POST /AQUACOMMUNICA/apk/check-device-serial/` (find device); `POST /sites/{id}/devices` (assign or share); `PUT /sites/{id}/devices/{uid}` (replace); `DELETE /sites/{id}/devices/{uid}` (remove); `PATCH /sites/{id}` (rename, place); `PUT /sites/{id}/settings` | the device is read over Bluetooth first (device mapping)       |
| Register (`register_device_screen.dart`)                                           | none                                                                                                         | none                                                                                                                                                                                                                                                                | label printer (Android, paired printer)                        |
| Give Life (`give_life_screen.dart`)                                                | `GET /AQUACOMMUNICA/apk/device-types/`                                                                       | `POST /AQUACOMMUNICA/apk/device-details/` (read the server's record); `POST /AQUACOMMUNICA/apk/create-device/`, or `POST /AQUACOMMUNICA/apk/recreate-device/` when it holds details                                                                                 | scan, read, clear, write, read back                            |
| Reset Device and Replace device (`device_service_screen.dart`)                     | `GET /AQUACOMMUNICA/apk/device-types/`; `POST /AQUACOMMUNICA/apk/device-details/`                            | `POST /AQUACOMMUNICA/apk/reset-device/`; `POST /AQUACOMMUNICA/apk/replace-device/`                                                                                                                                                                                  | scan, read, clear, write                                       |
| Completed devices (`given_devices_screen.dart`)                                    | none (phone storage)                                                                                         | none                                                                                                                                                                                                                                                                | none                                                           |
| Printer and print label (`printer_screen.dart`, `print_label.dart`)                | none                                                                                                         | none                                                                                                                                                                                                                                                                | printer search, pairing and printing                           |
| Device choice (`device_choice.dart`), tank fields (`tank_fields.dart`)             | none                                                                                                         | none                                                                                                                                                                                                                                                                | none                                                           |

The Receiver screens (`rx_control_screen.dart`, `receiver_config_screen.dart`) send each command to the server, which signs it: a command needs the internet, even over Bluetooth.

## 7. Change rules

- New screen: add a row to section 3, its calls to section 6, a wireframe to [WIREFRAMES.md](WIREFRAMES.md), and the role in section 2.
- New colour or size: add it to `theme.dart` and to section 1. Do not hard-code hex values in screens.
- Wording of errors: change in `widgets.dart` so every screen matches.
