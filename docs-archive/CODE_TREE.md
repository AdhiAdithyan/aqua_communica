# Code tree

The app is about 18,400 lines of Dart in `lib/` (60 files) and 60 test files in `test/`. It depends on `../aqua_kit` (path dependency `aqua_codec`), which must be cloned next to this folder.

## Layers

```
features/  (screens, Flutter widgets)
   │  watch / read
   ▼
data/      (Riverpod providers, repositories, API clients, fakes, rules)
   │  calls
   ▼
core/      (config, HTTP client, errors, token store)      ble/ (Receiver Bluetooth frames and link)
```

- Screens never call HTTP directly. They watch providers in `lib/data/providers.dart`, or call a repository or API through a provider. Bluetooth screens drive a Receiver through `RxLink` (`lib/ble/`); the Nearby screen scans with `FlutterBluePlus` itself.
- Each server API has an interface, an HTTP implementation and a fake: `AuthRepository`, `AquaApi`, `StaffApi`. `USE_FAKE_AUTH` and `USE_FAKE_DATA` choose the fake.
- Screen rules (what level to show, when START is allowed) are plain Dart in `lib/data/level_rules.dart`, so they are tested without widgets.

## Tree

```
aqua_communica/
├── lib/
│   ├── main.dart                     Entry point: ProviderScope (Riverpod retries off) and AquaApp
│   ├── app.dart                      MaterialApp, theme, splash / login / home by auth state
│   │
│   ├── core/
│   │   ├── config.dart               AppConfig: API origin, data path, fake switches, flavor, poll interval
│   │   ├── api_client.dart           buildDio: AuthInterceptor (single-flight token refresh), RetryInterceptor
│   │   ├── api_error.dart            ApiError: one error type for the UI; reads every server envelope; offline flag
│   │   ├── token_store.dart          Access and refresh tokens in secure storage (Keychain / Keystore)
│   │   ├── result_texts.dart         Result codes 0–13 to user text: `resultText` (server commands), `receiverResultText` (Bluetooth AQRA)
│   │   └── app_settings.dart         Opens the phone's settings page when a permission was refused
│   │
│   ├── data/
│   │   ├── models.dart               AppUser, UserRole (permissions), Site, TankLevel, PumpState, alerts, commands
│   │   ├── providers.dart            All Riverpod providers: auth state, APIs, polled level and alerts, accounts
│   │   ├── license.dart              Staff license: gateway, store, state (client: packages/sil_license)
│   │   ├── device_export.dart        Completed devices as a CSV file, share sheet
│   │   ├── given_devices.dart        Devices completed on this phone (secure storage); unsent success reports (`PendingReportStore`)
│   │   ├── label_printer.dart        2-inch ESC/POS label, Bluetooth printer (Android)
│   │   ├── auth_repository.dart      Sign-in, OTP, logout, restore, device registration (live APK API) + fake
│   │   ├── aqua_api.dart             AquaApi: sites, level, history, alerts, pump commands, Bluetooth frame signing
│   │   ├── fake_aqua_api.dart        Demo server with the same shapes; scoped to the customer's account
│   │   ├── customers.dart            StaffApi: customers, sites, devices, settings, family users (HTTP + fake)
│   │   ├── pump_controller.dart      Internet pump START/STOP: send with Idempotency-Key, poll to the deadline
│   │   └── level_rules.dart          Spec section 15 screen rules: fresh data, bands, START allowed
│   │
│   ├── ble/
│   │   ├── rx_frames.dart            AQRS status (32 B), AQRA result (12 B), command frame checks, isResultFor
│   │   ├── rx_link.dart              RxLink: connect (2 tries), read status, write command, lost link; pump flow
│   │   ├── device_mapping.dart       Maps a device: server check, device confirmation, server record (dummy Bluetooth)
│   │   ├── device_activation.dart    Give Life To Device, Reset, Replace: identity over Bluetooth via ConfigLink (default); BLE_CONFIG=false stops at the scan
│   │   ├── config_link.dart          ConfigLink: production identity link (configuration of 17-12-2026): connect, send `$1`, read reply
│   │   ├── config_frames.dart        `$0/$1/$2` text frames, CRC32C, HMAC-SHA256; fields of a config set
│   │   ├── rx_config.dart            Receiver CONFIG 0x03: pump mode bits and starter pulse
│   │   ├── rx_profile.dart           Receiver profile write: stored-limit check, retry once on BAD_AUTH / BAD_CHALLENGE, restart
│   │   ├── wifi_setup.dart           Receiver Wi-Fi: signed AQRW frame, write 843c0007, result 0x11, one re-sign on BAD_CHALLENGE
│   │   └── tx_scanner.dart           Classifies Bluetooth adverts as AQUA transmitters and Receivers
│   │
│   └── features/
│       ├── auth/
│       │   ├── splash_screen.dart    Shown while the stored session is restored
│       │   ├── login_screen.dart     Email (password for staff only); flavor-specific text; wrong-app message
│       │   ├── register_screen.dart  New customer account (customer flavor); also the new owner of a transfer
│       │   └── otp_screen.dart       4-digit emailed code (customer flavor)
│       ├── home/home_shell.dart      Bottom tabs, chosen by role
│       ├── sites/sites_screen.dart   Tanks tab: one card per site with level and pump
│       ├── tank/tank_detail_screen.dart   Live tank: level, bands, inflow, battery, pump START/STOP
│       ├── history/history_screen.dart    Level history: 24 h or 7 days step chart
│       ├── alerts/alerts_screen.dart      Open and cleared alerts, acknowledge
│       ├── ble/
│       │   ├── nearby_screen.dart    Bluetooth scan for transmitters and Receivers
│       │   └── rx_control_screen.dart    Pump START/STOP next to a Receiver over Bluetooth
│       ├── customers/
│       │   ├── customers_screen.dart      Staff: allocated customers, search
│       │   ├── my_home_screen.dart        Customers: Home tab (own account)
│       │   ├── customer_detail_screen.dart  One account: contact, sites, family users; Transfer ownership on Home
│       │   ├── site_config_screen.dart    One site: details, devices, pump and alarm settings
│       │   ├── tank_fields.dart           Tank type, height, capacity, sensors (Add and Edit site)
│       │   ├── receiver_config_screen.dart  Receiver pump mode over Bluetooth (CONFIG 0x03)
│       │   └── receiver_wifi_screen.dart  Receiver Wi-Fi over Bluetooth (AQRW, 0x11); from Nearby
│       ├── devices/
│       │   ├── register_device_screen.dart  Production: Register tab, three buttons and the device list
│       │   ├── give_life_screen.dart   Read, create or change, write, read back
│       │   ├── device_service_screen.dart   Reset Device and Replace device
│       │   ├── given_devices_screen.dart   Completed devices: search, type filter, Export (CSV), Reset and Replaced marks
│       │   ├── print_label.dart        Details of a finished device, as on its printout
│       │   ├── printer_screen.dart     Finds, pairs and chooses the 2-inch printer
│       │   └── device_choice.dart      Choice row, signal and error texts
│       ├── license/
│       │   ├── license_screen.dart     Staff app, before sign-in: Customer ID, and company registration tab
│       │   ├── license_register_form.dart  Company registration form
│       │   └── license_card.dart       License details on the Account tab (staff only)
│       ├── account/account_screen.dart    Profile, role, server, license (staff), demo note, log out
│       └── common/
│           ├── theme.dart            AQUA design system: colours, type, component themes
│           ├── app_footer.dart       DeviceFooter: bottom line with the device ID (from the license) and app version
│           └── widgets.dart          Shared widgets (ErrorView, OfflineNote, NoteBox, cards) and message texts
│
├── test/                             Unit, widget and flow tests (see TESTING.md)
├── docs/                             These documents
├── android/                          Flavors customer and staff (app/build.gradle.kts)
├── ios/                              Schemes customer and staff; Debug-/Release-/Profile- configurations
├── assets/                           Fonts
├── pubspec.yaml                      Dependencies
└── CLAUDE.md                         Working notes for developers and AI assistants
```

## Main dependencies

| Package                      | Used for                                                 |
| ---------------------------- | -------------------------------------------------------- |
| `flutter_riverpod` 3         | State and dependency injection (providers)               |
| `dio` 5                      | HTTP, with interceptors for tokens and retries           |
| `flutter_secure_storage`     | Tokens and the stored user                               |
| `flutter_blue_plus` 2        | Bluetooth Low Energy: scan, connect, read, write, notify |
| `fl_chart`                   | Level history chart                                      |
| `intl`                       | Date and number formatting                               |
| `crypto`                     | SHA-256 and HMAC (auth repository, Bluetooth config frames); CRC32C in config frames |
| `uuid`                       | Idempotency keys, install id                             |
| `share_plus`                 | Share sheet for the Completed devices CSV export         |
| `sil_license` (`packages/`)  | Staff license client, copied from SIL WhatsApp           |
| `material_ui`                | Material widgets                                         |
| `aqua_codec` (`../aqua_kit`) | Shared AQUA frame codec                                  |

## Where to change things

| To change                                       | Edit                                                                                             |
| ----------------------------------------------- | ------------------------------------------------------------------------------------------------ |
| Who may do what                                 | `UserRole` getters in `lib/data/models.dart`                                                     |
| Which tabs a role sees                          | `lib/features/home/home_shell.dart`                                                              |
| A server path or payload                        | `lib/data/aqua_api.dart`, `lib/data/customers.dart`, `lib/data/auth_repository.dart`             |
| Demo data                                       | `lib/data/fake_aqua_api.dart`, `FakeStaffApi` in `lib/data/customers.dart`, `FakeAuthRepository` |
| Retry and timeout behaviour                     | `RetryInterceptor` and `AuthInterceptor` in `lib/core/api_client.dart`                           |
| Level display rules                             | `lib/data/level_rules.dart`                                                                      |
| CSV export columns or the safety rules for them | `lib/data/device_export.dart`                                                                    |
| Printed label layout                            | `lib/data/label_printer.dart`                                                                    |
| Result code texts                               | `lib/core/result_texts.dart`                                                                     |
| Error and Bluetooth messages                    | `lib/features/common/widgets.dart`                                                               |
| Colours and fonts                               | `lib/features/common/theme.dart`                                                                 |
