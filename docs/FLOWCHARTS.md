# Flowcharts

Mermaid diagrams; GitHub and most Markdown viewers draw them. Each names the code that does the work.

## 1. App start

`lib/app.dart`, `AuthNotifier` in `lib/data/providers.dart`.

```mermaid
flowchart TD
  A[App opens] --> B[Splash screen]
  B --> K{Staff app without<br/>a valid license?}
  K -- yes --> M[License screen<br/>Customer ID] -- validated --> C
  K -- no --> C{Stored session?<br/>refresh token + user}
  C -- no --> L[Sign-in screen]
  C -- yes --> D{Role allowed<br/>in this flavor?}
  D -- no --> X[Log out<br/>message: use the other app] --> L
  D -- yes --> H[Home tabs for the role]
```

### Staff license

`lib/data/license.dart`, `lib/features/license/`, `packages/sil_license`. Staff app only; the customer app skips it. Runs on every start, return to the app and new day.

```mermaid
flowchart TD
  A[Check] --> B{Stored license?}
  B -- no --> S[License screen]
  B -- yes --> C{Expiry date<br/>passed or unreadable?}
  C -- yes --> D[Ask the license server again]
  D -- valid --> T
  D -- no --> S
  C -- no --> T{Phone clock<br/>automatic? Android}
  T -- no --> S
  T -- yes --> H[App opens]
  S --> V[Validate Customer ID:<br/>ProductAuthentication, DeviceRegistration,<br/>CheckDeviceStatus]
  V -- valid --> T
  V -- refused or no connection --> S
  S --> R[Register company:<br/>ProductRegistration] -- Customer ID --> V
```

## 2. Sign-in

`lib/features/auth/login_screen.dart`, `otp_screen.dart`, `lib/data/auth_repository.dart`.

```mermaid
flowchart TD
  N[New customer: Create account] --> C[POST apk/create-parent-user/]
  C -- 201, email filled in --> S
  C -- error --> N
  S[Email; password for staff only] --> P[POST apk/login/]
  P --> R{Answer}
  R -- 409 / session_active --> Q{Sign out the<br/>other phone?}
  Q -- yes --> P2[POST login/ with force: true] --> R
  Q -- no --> S
  R -- error --> E[Show server message] --> S
  R -- data.tokens --> T[Store tokens + user]
  R -- OTP sent --> W{Role in answer<br/>allowed here?}
  W -- no --> E2[This account is for the other app] --> S
  W -- yes or unknown --> O[OTP screen: 4 digits, 5 min]
  O --> V[POST login/verify-otp/]
  V -- wrong code --> O
  V -- ok --> T
  T --> F{Role allowed<br/>in this flavor?}
  F -- no --> X[Log out, message: use the other app] --> S
  F -- yes --> H[Home tabs]
```

## 3. Tabs by role

`lib/features/home/home_shell.dart`.

```mermaid
flowchart LR
  U{Role} -- parent_user --> C[Tanks · Home · Alerts · Nearby · Account]
  U -- child_user --> H[Home only]
  U -- dealer / executive / dealer_executive --> D[Customers · Alerts · Nearby · Account]
  U -- production --> P[Register · Nearby · Account]
```

## 4. Polling tank level and alerts

`_poll` in `lib/data/providers.dart`.

```mermaid
flowchart TD
  A[Screen opens] --> B[GET level or alerts]
  B --> C{Answer?}
  C -- yes --> D[Show data] --> W[Wait 30 s] --> B
  C -- no, data shown before --> E[Keep last data<br/>+ No connection note] --> W
  C -- no, nothing shown yet --> F[Error + Try again] --> W
  A2[Screen closes] --> G[Stop polling]
```

## 5. HTTP request on a weak connection

`RetryInterceptor`, `AuthInterceptor` in `lib/core/api_client.dart`.

```mermaid
flowchart TD
  A[Request] --> B[Send with Bearer token]
  B --> C{Answer}
  C -- 2xx --> OK[Done]
  C -- 401 --> X{Refresh token's<br/>own expiry passed?}
  X -- yes --> OUT
  X -- no --> R[Refresh token<br/>one at a time]
  R --> RR{Refresh answer}
  RR -- new tokens --> B
  RR -- server refused: JSON 401, or 400 / 403<br/>naming token_not_valid or refresh --> OUT[Clear tokens<br/>back to sign-in]
  RR -- anything else: no answer, timeout, portal,<br/>404, 407, 408, 429, 5xx, no token --> KEEP[Keep session<br/>report no connection]
  C -- no answer / timeout / 502 503 504 --> S{GET, HEAD or<br/>Idempotency-Key?}
  S -- no --> ERR[Show error]
  S -- yes --> N{Retries left?<br/>after 1 s, then 3 s}
  N -- yes --> B
  N -- no --> ERR
  C -- other error --> ERR
```

## 6. Pump START / STOP over the internet

`PumpController` in `lib/data/pump_controller.dart`.

```mermaid
flowchart TD
  A[Press Start / Stop] --> K[New Idempotency-Key]
  K --> P[POST /devices/rx/commands]
  P -- error --> E[Show error]
  P -- 202 cmdId --> W[Wait 2 s]
  W --> M{Screen still open?}
  M -- no --> Z[Stop]
  M -- yes --> D{Before 70 s<br/>deadline?}
  D -- no --> T[No answer in time:<br/>check pump status first]
  D -- yes --> G[GET /commands/cmdId]
  G -- no answer / 502 503 504 --> N[Waiting for the connection…] --> W
  G -- other error --> E
  G -- SENT --> W
  G -- DONE / EXPIRED --> R[Show result text]
```

## 7. Pump command over Bluetooth

`runPumpCommand` in `lib/ble/rx_link.dart`, `lib/features/ble/rx_control_screen.dart`.

```mermaid
flowchart TD
  N[Nearby: Scan, tap Receiver] --> P{Role}
  P -- staff or<br/>account holder --> CH{Pump control or<br/>Receiver settings?}
  CH -- Receiver settings --> CFG[Receiver pump mode screen<br/>CONFIG 0x03, same signing path]
  CH -- Pump control --> C
  P -- family member --> C[Connect<br/>2 tries × 20 s]
  P -- production --> NO[Receiver listed,<br/>cannot be opened]
  C -- fail --> CE[Could not connect<br/>Reconnect]
  C -- ok --> S[Read status AQRS<br/>challenge bytes 24–31]
  S --> B[Press Start / Stop<br/>new Idempotency-Key]
  B --> Q[POST /devices/rx/ble-command<br/>challenge → signed 32-byte frame]
  Q -- no internet --> NI[Bluetooth control needs<br/>the internet for each command]
  Q -- ok --> W[Write AQRC, long write]
  W --> R{AQRA for this command,<br/>or a refusal naming no<br/>command, within 8 s?}
  R -- no --> TO[No answer from the receiver.<br/>Move closer]
  R -- result 4 or 5,<br/>first try --> S2[Read status again<br/>new key] --> Q
  R -- other result --> SH[Show result text<br/>read status again]
  L[Link lost at any time] --> LR[Link lost message<br/>Reconnect]
```

## 8. Site set-up (staff and account holder)

`lib/features/customers/`.

```mermaid
flowchart TD
  A[Customers tab → customer<br/>or Home tab] --> B[Add site, or Add tank on a place:<br/>name, place, tank details → Add]
  B --> C[Open site]
  C --> D[Assign device:<br/>type + serial]
  D -- 404 not registered / 409 on another site<br/>or class already on site --> DE[Show message] --> D
  D -- free: encrypted UUID --> M[Send details to the device<br/>over Bluetooth]
  M -- not found / refused / 60 s --> DE
  M -- device confirms --> W[Tell the server: mapped]
  W -- failed: Try again --> W
  W -- ok --> E{TX and RX assigned?<br/>GW, repeaters, pump<br/>controller optional}
  E -- no --> D
  E -- yes --> F[Site card: Devices complete]
  C --> G[Pump & alarm settings → Save settings]
  D -- RX assigned --> H[Find receiver nearby → Scan →<br/>Receiver pump mode over Bluetooth]
  F --> I[Open live tank<br/>enabled only now]
```

## 9. Family member access

```mermaid
flowchart LR
  A[child_user opens Home] --> B[Read-only:<br/>note + greyed controls, logout button]
  B --> C[Open live tank] --> D[Start / Stop pump allowed]
  B -.-> E[Add site, devices, settings,<br/>family: hidden]
```

## 10. Device registration (production)

`lib/features/devices/`.

```mermaid
flowchart TD
  A[Register tab] --> L[Give Life To Device] --> M[Choose type] --> N[Scan for its<br/>Bluetooth name] --> O[Choose device] --> X[Read the device<br/>over Bluetooth]
  X -- blank --> P[POST apk/create-device/]
  X -- has details --> X2{Replaced?<br/>POST apk/device-details/}
  X2 -- yes --> X3[Blocked: clear it<br/>with Reset Device]
  X2 -- no --> Y[Show them] --> Z{Reset and<br/>create new?}
  Z -- Keep --> O
  Z -- yes --> W[POST apk/recreate-device/<br/>with the previous details]
  W -- 201 --> Q
  W -- error --> Y
  P -- error --> O
  P -- 201 --> Q[Write identity over Bluetooth]
  Q -- no confirmation --> R[Send again, same number] --> Q
  Q -- confirmed --> V2[Read the device again] --> S[Save on the phone, show current<br/>and previous details] -- Print label --> T[Print 2-inch label]
  A --> U[Completed devices] --> V[Details] --> T
  U --> E[Export N devices CSV] --> F[Share sheet<br/>no secret codes]
```

Reset Device and Replace device (`device_service_screen.dart`):

```mermaid
flowchart TD
  A[Enter serial number] --> B[POST apk/device-details/]
  B -- Reset Device --> C[Scan for the device's<br/>own Bluetooth name] --> D[Confirm] --> E[Read it: same serial number?]
  E -- no --> F[Stop, nothing cleared]
  E -- yes --> R{Was it replaced?<br/>address is not bt_address}
  R -- yes --> T[Clear it, read it again:<br/>number stays registered]
  R -- no --> G0[Clear the old devices nearby,<br/>if it replaced any]
  G0 -- error --> F2[Stop, new device not cleared]
  G0 --> G[Clear it, read it again] --> H[POST apk/reset-device/]
  H -- error --> I[Tell the server again] --> H
  H -- 200 --> J[Cleared and unregistered]
  B -- Replace device --> K[Scan for the type's<br/>default Bluetooth name] --> L[Choose another device,<br/>read it: blank?]
  L -- no --> M[Refused: choose a blank one]
  L -- yes --> N[Write the same details,<br/>read it again] --> O[Save on the phone, show details,<br/>POST apk/replace-device/] -- Print label --> P[Print 2-inch label]
```
