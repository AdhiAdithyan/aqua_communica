# Code tree

Directory tree of `lib/`, `test/` and `integration_test/`. Each line says what the file does, taken from its top-level doc comment or its main declarations. Paths are relative to the repository root. The `packages/sil_license/` package (Softland license client) and `android/`, `ios/` are not listed here.

## lib/

```
lib/
├── main.dart                          Entry point: ProviderScope with retries off, runs AquaApp
├── app.dart                           Root widget: license gate, sign-in gate, then HomeShell
│
├── core/                              Shared plumbing, no screens
│   ├── config.dart                    AppConfig and AppFlavor: build-time defines, flavor rules
│   ├── api_client.dart                Dio client: Bearer token, single-flight refresh, safe retries
│   ├── api_error.dart                 ApiError: server error codes and weak-connection detection
│   ├── token_store.dart               Access and refresh tokens in secure storage (and memory store)
│   ├── app_settings.dart              Opens this app's page in the phone settings
│   └── result_texts.dart              Texts for Receiver, gateway and command result codes
│
├── data/                              Models, repositories, API clients, state
│   ├── models.dart                    Domain models; UserRole and its permission getters
│   ├── providers.dart                 Riverpod providers: auth, data sources, polling, flavor
│   ├── auth_repository.dart           Sign-in, OTP, registration, logout, device identity endpoints
│   ├── aqua_api.dart                  Data API client (sites, levels, devices, alerts, commands)
│   ├── fake_aqua_api.dart             Offline fake of the data API (spec v1.1 section 12 shapes)
│   ├── customers.dart                 Staff customers API client and fake; customer and site models
│   ├── pump_controller.dart           Internet pump command: POST, then poll until done or 70 s
│   ├── level_rules.dart               Screen rules for tank levels (spec v1.1 section 15)
│   ├── license.dart                   Staff Softland license: gateways, stores, LicenseNotifier
│   ├── given_devices.dart             Devices given an identity on this phone (GivenDevice, secure store)
│   ├── device_export.dart             CSV export of the completed devices list
│   └── label_printer.dart             Label printer access over the Android Bluetooth printer code
│
├── ble/                               Bluetooth: Receiver and device protocols (no screens)
│   ├── rx_frames.dart                 Receiver frames AQRS and AQRA (spec v1.1 section 16)
│   ├── rx_link.dart                   Receiver connection: connect, status frames, command replies
│   ├── rx_config.dart                 Receiver CONFIG frame (AQRC, pump mode bits)
│   ├── rx_profile.dart                Receiver profile write and read (run limit)
│   ├── wifi_setup.dart                Receiver Wi-Fi write (AQRW frame, command 0x11)
│   ├── config_frames.dart             Production configuration text frames ($0, $1, $2), CRC32C
│   ├── config_link.dart               Production configuration link over Bluetooth
│   ├── device_activation.dart         Give Life: device types, name matching, created and registered devices
│   ├── device_mapping.dart            Maps a free device to its details for the server
│   └── tx_scanner.dart                Scan of nearby AQUA transmitters (Origin24 adverts)
│
└── features/                          Screens, grouped by area
    ├── home/
    │   └── home_shell.dart            Bottom navigation; tabs chosen by role
    ├── auth/
    │   ├── splash_screen.dart         Shown while the stored session is restored
    │   ├── login_screen.dart          Email sign-in (customer: email only; staff: with password)
    │   ├── otp_screen.dart            4-digit OTP entry (customers, or staff if the server asks)
    │   ├── register_screen.dart       New customer account (parent_user), then sign-in
    │   └── transfer_code_screen.dart  Step 2 of an ownership transfer: 6-digit code entry
    ├── license/
    │   ├── license_screen.dart        Staff app: validates the Softland Customer ID before sign-in
    │   ├── license_register_form.dart Company registration form on the license page
    │   └── license_card.dart          License details on the Account tab (empty in customer app)
    ├── tank/
    │   └── tank_detail_screen.dart    Live tank view: level gauge, pump start and stop, device strip
    ├── history/
    │   └── history_screen.dart        Tank level history with chart and range choice
    ├── alerts/
    │   └── alerts_screen.dart         Alerts list, with acknowledge for roles that may do it
    ├── sites/
    │   └── sites_screen.dart          Customer's sites and their tanks (Tanks tab)
    ├── customers/
    │   ├── customers_screen.dart      Staff: the customers allocated to them (Customers tab)
    │   ├── customer_detail_screen.dart Staff: one customer's contact, sites and family users
    │   ├── site_config_screen.dart    Set up one customer site: name, devices, tank settings
    │   ├── tank_fields.dart           Tank fields shared by the Add site and Edit site dialogs
    │   ├── my_home_screen.dart        Customer Home tab: own sites, devices, settings, family
    │   ├── receiver_config_screen.dart Receiver configuration (pump mode) over Bluetooth
    │   └── receiver_wifi_screen.dart  Receiver Wi-Fi set-up over Bluetooth
    ├── devices/
    │   ├── register_device_screen.dart Production Register tab: device registration
    │   ├── give_life_screen.dart      Production: type, Bluetooth scan, create, write identity, read back
    │   ├── device_service_screen.dart Production: reset and replace a registered device by serial
    │   ├── given_devices_screen.dart  Devices set up on this phone, newest first
    │   ├── device_choice.dart         Device choice widget and error texts for device steps
    │   ├── print_label.dart           Label layout for a finished device
    │   └── printer_screen.dart        Find, pair and choose the label printer
    ├── ble/
    │   ├── nearby_screen.dart         Nearby tab: scans for transmitters and Receivers
    │   └── rx_control_screen.dart     Receiver pump start and stop over Bluetooth
    ├── account/
    │   └── account_screen.dart        Account tab: user details, license card, log out
    └── common/
        ├── theme.dart                 AQUA design system: colours, text styles, theme data
        ├── widgets.dart               Shared widgets and error texts (Bluetooth, permission, errors)
        └── app_footer.dart            Footer line with the device ID
```

## test/

Unit, widget and contract tests. Each file is named for its subject or for the review fix it covers. The tests run with `flutter test`.

```
test/
├── Core and HTTP
│   ├── api_client_test.dart           Token refresh: rotation, refusal, offline keeps session
│   ├── api_error_test.dart            ApiError codes and weak-connection detection
│   ├── http_contract_test.dart        Dummy HTTP server: request shapes of the HTTP auth and data clients
│   ├── session_resilience_test.dart   Closed screens, odd server replies, broken storage do not crash
│   ├── offline_test.dart              Connection lost after the first level request
│   ├── result_texts_test.dart         Texts for Receiver and command result codes
│   ├── gateway_result_text_test.dart  Gateway result codes and server texts
│   ├── a6_error_codes_test.dart       Texts for the server's pump and Bluetooth error codes
│   └── low2_a_test.dart               Secure storage that refuses every write
│
├── Auth and sessions
│   ├── login_flow_test.dart           Customer registration then sign-in; staff have no registration
│   ├── alerts_ack_role_test.dart      Family member sees alerts but has no Ack button
│   ├── customer_permissions_test.dart Demo customer data and role permissions
│   ├── fix_auth_review_test.dart      Refresh and sign-in review fixes
│   └── license_test.dart              Staff license: last valid day, new day, clock set by hand
│
├── Data and pump control
│   ├── pump_controller_test.dart      Pump command polling: drops, refusals, deadline
│   ├── fake_api_pump_test.dart        Fake data API pump rules and staff alert visibility
│   ├── fix_data_review_test.dart      Lost first POST reply, later POST, data review fixes
│   ├── level_rules_test.dart          Level screen rules and stale reading handling
│   ├── level_bands_test.dart          Band labels and running pump shown with old tank data
│   ├── tank_gauge_test.dart           Gauge movement while a level is shown
│   ├── open_points_31_12_test.dart    Slow phone clock allows START; running pump with COMM_LOSS
│   ├── device_info_test.dart          Device reporting flag read from the server
│   ├── device_mapping_test.dart       Repeater device kinds (FR#1 and FR#2) in the mapping
│   ├── device_export_test.dart        CSV export of devices and sharing
│   ├── customers_test.dart            Staff "My customers": fake rules, Receiver CONFIG over Bluetooth
│   ├── fix_customers_review_test.dart Customer and alerts review fixes (Ack in flight)
│   ├── low_c_test.dart                Customer screen fixes: trimmed names, related text
│   ├── low2_c_test.dart               Long-text wrapping in rows
│   ├── low2_e_test.dart               Staff site set-up: unconfirmed edit closes without retry
│   ├── medium_c_test.dart             Save that fails with a non-ApiError
│   ├── medium_fake_test.dart          Fake customer data: a customer sees only their own site
│   ├── receiver_site_match_test.dart  Only the Receiver registered at the site is accepted
│   ├── give_life_test.dart            Give Life: an in-memory number waiting for a device
│   └── a1_site_link_test.dart         Site link checks (A-1)
│
├── Bluetooth
│   ├── ble_config_test.dart           Production configuration worked examples
│   ├── ble_messages_test.dart         Bluetooth error messages; app errors are not "no internet"
│   ├── ble_name_alias_test.dart       Receiver 1.2.0 advert name refused by the scan (A-14)
│   ├── ble_profile_test.dart          Run-limit write and restart command
│   ├── ble_pump_flow_test.dart        Bluetooth pump flow against a fake Receiver and signer
│   ├── fix_ble_review_test.dart       RESULT with failed status read; CONFIG timeout message
│   ├── medium_ble_test.dart           Order of connect and disconnect calls
│   ├── medium_b_test.dart             Status poll failing once with an HTTP status
│   ├── low_d2_test.dart               Link whose write answers only when the test says so
│   ├── low2_d_test.dart               Bluetooth pump command whose answer never comes
│   ├── low_d1_test.dart               firstWithin: first event, listener cancelled
│   ├── rx_frames_test.dart            Receiver frame parsing and command matching
│   ├── rx_profile_pump_test.dart      Profile frames, CRC32 IEEE check value
│   ├── rx_uid_zero_test.dart          Blank Receiver (UID 0) refused for signed commands
│   ├── receiver_vectors_test.dart     Receiver test vectors from firmware answers
│   ├── tx_scanner_test.dart           Nearby scan classification with real Origin24 vectors
│   ├── a15_scan_test.dart             Nearby scan: an old Receiver nearby is reported to update (A-15)
│   ├── a5_replace_confirm_test.dart   Replace device: nearby units by address, confirmation
│   ├── a25_ios_replaced_test.dart     Replacement address from the phone that did the replace
│   ├── a4_a5_test.dart                Server answers for recreate and replace (A-4, A-5)
│   └── wifi_setup_test.dart           Receiver Wi-Fi set-up (AQRW, command 0x11)
│
├── Mobile, medium and low-severity fixes
│   ├── mobile_mismatches_test.dart    Configuration frame order and CRC on mobile
│   ├── medium_a_test.dart             Fixed status and raw body answers from a fake server
│   ├── medium_aqua_test.dart          Captive portal HTML on a 200 answer
│   ├── low_a1_test.dart               In-memory secure storage that fails on chosen keys
│   ├── low_a2_test.dart               Robustness fixes in models and the data API
│   ├── low_b_test.dart                Counts pump commands that reach the API
│   ├── low_e_test.dart                Long wait windows (300 s) run out
│   ├── low2_b_test.dart               Counts commands that reach the server
│   └── brand_mark_test.dart           Loading logo motion and reduced-motion setting
│
├── Live and end to end
│   ├── live_server_test.dart          Runs the HTTP API classes against a real server (needs LIVE_ORIGIN)
│   ├── e2e_app_test.dart              Walk through every screen against the dummy APIs
│   └── licensed.dart                  Helper (no tests): a staff phone whose license is already validated
```

## integration_test/

On-device tests run with `flutter test integration_test/...` on a device or emulator.

```
integration_test/
├── device_smoke_test.dart             Smoke test on a real Android or iOS device or emulator
├── device_roles_test.dart             Role matrix with demo data: every user type in both apps
├── production_flow_test.dart          Production user flow in the AQUA Staff app
├── live_app_test.dart                 Whole-app test on a device against a real server
└── screenshots_test.dart              Screenshots of each screen with demo data
```

## Counts

- `lib/`: 63 Dart files (app, main, core, data, ble, features).
- `test/`: 67 Dart files (including the helper `licensed.dart`, which has no test calls).
- `integration_test/`: 5 Dart files.
