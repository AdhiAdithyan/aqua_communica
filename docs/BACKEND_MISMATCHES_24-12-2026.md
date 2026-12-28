# Backend, app and firmware mismatches: report of 24-12-2026

Date: 24-12-2026. Audience: the firmware developer, the app developer and the web (server) developer.

## 1. What was checked

- **Server:** `Backend.zip`, modified 24-12-2026 16:53, sha256 starts `d7d742de`. Read from source only. The server was not run and its tests were not run. The zip is not a git repository, so the server team applies any change to its own repository.
- **App:** `main` at `c6075c4` (after PR #113).
- **Firmware:** the team answers in the `send now` folder, and the firmware source zip of 22-12 checked earlier (see `FIRMWARE_SERVER_APP_REPORT.md`).

Every app call in `API.md` was matched to a server URL pattern and HTTP method. Request field names were matched to the server serializers. Items marked **not re-checked** were not reread in this pass.

## 2. Summary

| No  | Item                                                                                  | Owner            | Severity | Status                                               |
| --- | ------------------------------------------------------------------------------------- | ---------------- | -------- | ---------------------------------------------------- |
| S-1 | Self-registered customers cannot sign in                                              | Web (server)     | High     | Fixed on server (zip 17:36); licence still needed    |
| S-2 | Sign-in codes do not reach Gmail                                                      | Web (server), IT | High     | Open, with IT                                        |
| S-3 | Customer login needs a password on the server                                         | Web (server)     | High     | Fixed on server (zip 17:36)                          |
| S-4 | `warning_text` and `warningText` spellings                                            | Web (server)     | Low      | Fixed on server (zip 17:36)                          |
| S-5 | Run limit range: site 5–60 on server and app; 1–60 is only the Receiver profile check | Web, app, spec   | Medium   | Not a mismatch for the site range (checked; see S-5) |
| A-1 | Customer login sends no password                                                      | App              | High     | Done in app; S-3 fixed on server                     |
| A-2 | Registration notice says "Sign in with your email"                                    | App              | Medium   | Fixed in app (PR #117)                               |
| A-3 | `device` key missing on reset and replace (server requires it)                        | App              | High     | Fix in PR #121 (open): sends `device.sl_no`          |
| F-1 | Gateway `status` off (F-9)                                                            | Firmware         | Medium   | Open, not re-checked                                 |
| F-2 | Receiver has no server CA, cannot connect (F-10)                                      | Firmware, IT     | High     | Open                                                 |
| F-3 | `rcv` null while the Gateway clock is unset (G-8)                                     | Firmware         | Medium   | Open, not re-checked on a device                     |
| F-4 | Profile read shows stored, not active, settings (F-3)                                 | Firmware         | Medium   | Open                                                 |

## 3. Web (server) developer

### S-1. Self-registered customers cannot sign in

- **Status (zip 17:36):** fixed on the server. The first correct code marks the account verified (`code_proves_email`). A customer still needs a licence: sign-in gives 403 until staff add it.

- **Evidence:** `ApkParentUserRegisterSerializer.create` (`apps/apk/serializers/auth.py`) creates the parent user without setting `is_verified`. The model default is `False` (`apps/core/models/customuser.py:78`). `LoginSerializer.validate_user` refuses an unverified account with `Your account is not verified.`. No code in the server sets `is_verified=True` for a self-registered user. The only places that do are the ownership-transfer services and staff-created family members.
- **Effect:** a new customer registers, the app says "Account created. Sign in with your email", and sign-in then fails.
- **Fix options:**
  1. Set `is_verified=True` at registration. Pros: the flow works at once, one line. Cons: the email address is never proven.
  2. Verify the email first: send a link or code at registration, and set `is_verified` when it is used. Pros: proves the address, matches the OTP design. Cons: a second email step, depends on S-2.
  3. An admin verifies each registration. Pros: control. Cons: manual work for every customer.
- **Recommendation:** option 2, after S-2 is fixed. If the business needs customers at once, option 1 now and option 2 later.

### S-2. Sign-in codes do not reach Gmail

- **Evidence:** `EMAIL_DELIVERY_ISSUE_FOR_IT.md` (24-12-2026). The server hands mail to `mail.palmtec.co.in`, the SMTP send succeeds, and no message reaches a Gmail inbox or spam folder. The settings default `EMAIL_BACKEND` is SMTP with `EMAIL_HOST` from the environment (`backend/settings.py`).
- **Effect:** the customer sign-in code is an email. Customers cannot finish sign-in if it does not arrive. New-user passwords and ownership codes are affected too.
- **Fix options:**
  1. IT fixes SPF, DKIM and DMARC for the sending domain and reads the mail log, as the IT note asks. Pros: no code change. Cons: depends on IT and DNS; slow.
  2. Send through a transactional mail provider. Pros: reliable delivery, reports. Cons: new account, cost, configuration.
- **Recommendation:** option 1 first, because it is in progress with IT. Keep option 2 ready.

### S-3. Customer login needs a password on the server

- **Status (zip 17:36):** fixed on the server. The app change (PR #109) matches it.

- **Evidence:** `LoginSerializer.password` is required (`apps/core/serializers/auth.py:40`). `ApkLoginSerializer` inherits it. The app now sends email only for parent and child users (PR #109). The server answers 400 for that request.
- **Decision (recorded):** email and OTP only for customers, no password field.
- **Patch:** `ApkLoginSerializer` makes `password` optional. Customers without a password get the OTP. Staff without a password get 401 `Invalid email or password.`. Three tests are added to `apps/apk/tests.py`. The patch is `email_only_login.patch` in the job folder; it is not applied to any repository.
- **Fix options:**
  1. Apply the patch in the server repository, run the APK tests, deploy. Pros: matches the decided flow. Cons: the mailbox becomes the only factor for customers (see section 6).
  2. Revert the app to send the password. Pros: works today. Cons: reverses the decided flow.
- **Recommendation:** option 1, with the security warning in section 6 accepted or mitigated.
- **Not run:** the tests. The server needs Python 3.10 and PostgreSQL.

### S-4. `warning_text` and `warningText` spellings

- **Status (zip 17:36):** fixed on the server. Gateway-command answers carry `warning_text` and `warningText`.

- **Evidence:** `apps/apk/views/apk/customer/gateway_command.py` returns `warning_text`. `apps/data_api/services.py` returns `warningText`. The app reads `warningText` (`lib/data/models.dart:436`).
- **Effect:** the app is not affected today. A future client reading the gateway-command response would miss the warning.
- **Fix:** use `warningText` in both (matches the data API). Pros: one spelling, one parser. Cons: a field rename for any client that already reads `warning_text`; none is known.

### S-5. Run limit range

- **Status (server reply):** no change needed. The site setting accepts 5 to 60 (`customer_views.py`). The 1 to 60 in `ble.py` only checks a profile read from the Receiver.

- **Evidence (corrected):** the site range is 5 to 60 minutes on the server (`apps/data_api/ble.py:63`, `PUMP_LIMIT_MIN, PUMP_LIMIT_MAX = 5, 60`; checked in `apps/data_api/views.py:287`) and in the app (`lib/data/customers.dart:34`, slider `lib/features/customers/site_config_screen.dart:1038-1039`). The 1 to 60 at `ble.py:62` (`AUTO_STOP_MIN, AUTO_STOP_MAX`) is the range the Receiver accepts in its profile check (`ble.py:94`, `ble.py:124`), not a site range. The docs record 5 to 60 (`docs/SRS.md` F-SITE-5 is the exception, see PRD-1). Open only in the spec: the product spec figure of 120 is not used by code.
- **Fix options:**
  1. Set 5 to 60 everywhere: server validation at 5, app and docs unchanged. Pros: matches the docs. Cons: the Receiver accepts 1; a value of 1 to 4 becomes unreachable.
  2. Keep 1 to 60 on the server and tell the product owner the spec figure of 120 is wrong. Pros: no change. Cons: the docs must say 1 to 60.
- **Decision needed:** product owner. Then align server, app and docs.

## 4. App developer

### A-1. Customer login sends no password

- **Status:** done in the app (PR #109). `AuthRepository.login` sends `password` only when given, and the login screen shows a password field for staff only.
- **Dependency:** S-3. Until the server patch is applied, customer sign-in fails with 400.
- **Fix:** none in the app. Check with the server once S-3 is deployed.

### A-2. Registration notice promises sign-in

- **Status:** fixed in the app (`fix/registration-notice`): the notice now says the account must be activated first.
- **Evidence (before the fix):** the app showed "Account created. Sign in with your email." after registration (`lib/features/auth/login_screen.dart`). With S-1 open, sign-in is refused.
- **Fix options:**
  1. Keep the notice, once S-1 is fixed. Pros: no change. Cons: wrong until S-1 is fixed.
  2. Change the notice to say the account needs verification, until S-1 is fixed. Pros: honest now. Cons: more text to change later.
- **Recommendation:** option 2 now; restore option 1 when S-1 is done.

### A-3. `device` key sent on reset and replace

- **Evidence:** `ResetDeviceSerializer` and `ReplaceDeviceSerializer` (`apps/apk/views/apk/production/device.py`) require `device` with `sl_no`. The app sent only `date_time` (and `bt_address` for replace), so every reset and replace returned 400.
- **Effect:** reset and replace failed; the new Bluetooth address was not stored.
- **Fix:** send `device: {"sl_no": <serial>}` (`lib/data/auth_repository.dart`). Done in PR #121, open. Contract test and `docs/API.md` updated in the same PR.

### A-4. Run limit range in the app

- **Status:** checked. `SiteSettings.validate()` and the slider both use 5 to 60, the same as the server site range (S-5). No change needed.

## 5. Firmware developer

The firmware items below come from the team answers and the firmware source checked earlier. The server does not change them. Items marked not re-checked were not reread.

### F-2. Receiver has no server CA

- **Evidence:** `srv_link.c:203-217`. The Receiver build uses a bench CA only (`bench_srv_ca.h`) and refuses to connect without `srv_ca.h`. The server side of the Receiver uplink is done.
- **Effect:** the Receiver's pump phase and online state never reach the server. The tank screen shows "Not reported" and "unknown".
- **Fix:** IT provides the site CA. Firmware adds `srv_ca.h` and builds. Pros: the uplink works, the tank screen gets the real state. Cons: a firmware build and a device test; the CA must be kept current.

### F-1, F-3, F-4

- **F-1 (Gateway `status` off):** the Gateway has `GWSRV_STATUS_ENABLED 0`. The clock warning never appears. Fix: the firmware sends `status` with `src none` when the clock is wrong. Pros: the server warning works. Cons: a Gateway firmware change and a test. Not re-checked on the server in this pass.
- **F-3 (`rcv` null while the clock is unset):** the source sends `rcv` as null only while the Gateway clock is not set (`gw_clock.h`, `gw_mqttmsg.c`). Fix: confirm on a clocked Gateway that `rcv` is set. Pros: the server can send levels. Cons: needs a device run.
- **F-4 (profile read):** the profile read returns the stored profile, not the active settings. The app now sends the pump mode and starter pulse with the run limit, so the run limit write is safe. Fix in firmware: read the active values. Pros: the app shows the true state. Cons: a profile layout check.

## 6. Security and trade-offs

- **Email-only customer login:** the mailbox is the only factor. Anyone who can read the email can sign in. Mitigations: the OTP is four digits, five minutes, with an attempt limit (`APK_LOGIN_OTP_MAX_ATTEMPTS`), and the login throttles apply.
- **Account existence:** after the patch, an existing customer email gets 200 with an OTP and an unknown email gets 401. The response reveals which customer emails exist. Mitigation: always answer 200 with the same OTP wording, and send mail only for real accounts. Decision for the server team.

## 7. Verified without a mismatch

- Every app path in `docs/API.md` exists on the server: login, verify-otp, logout, create-device, recreate-device, device-details, device-registration-status, reset-device, replace-device, device-types, check-device-serial, create-parent-user, token refresh, and the data API paths.
- HTTP methods of the data API match `docs/API.md`.
- Request field names match the serializers for create-parent-user (first_name, last_name, email, state, district, phone_number, address, pincode, gst_number, password, confirm_password), device-registration-status, create-device, recreate-device (`previous.sl_no`), reset-device, replace-device and check-device-serial.
- `create-child-user` is removed from the server (M-07 closed).
- The 409 `pump_running` response exists for a Receiver that is running (`apps/data_api/customers.py`).
- The server answers `WAIT_FRESH` when there is no reading yet, as the app expects.
- `check-device-serial` allows parent, dealer, executive and dealer executive. It refuses child users. The app calls it only from the staff and customer screens.

## 8. Not checked in this pass

- The server tests. They need Python 3.10 and PostgreSQL.
- The web dashboard (`apps/frontend`).
- The 23-12 items (S-1 to S-7, M-*) against this zip, beyond those above.
- The server's `downlink` handling for levels (the firmware team says it is switched off).
- The app range check for run limit (A-4).

## 9. Related documents

- `BACKEND_MISMATCHES.md`: the 23-12 comparison. Needs refresh to this zip.
- `OPEN_ITEMS_REPORT.md`, `FIRMWARE_SERVER_APP_REPORT.md`, `OPEN_ISSUES.md`: app and firmware tracking.
- `API.md`: the endpoint contract.
