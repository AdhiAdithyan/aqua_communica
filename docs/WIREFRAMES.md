# Wireframes

Low-fidelity layouts of the app as built on `main`. They show structure, order and wording, not exact styling: colours, type and spacing come from `lib/features/common/theme.dart` (AQUA design system).

Legend:
- `[Text]` is a button.
- `( )` is a choice chip or segment.
- `▭` is a text field.
- `━━●━━` is a slider.
- `⟨Pill⟩` is a status pill.
- `[on]` / `[off]` is a switch.

Quoted text is what the screen shows. Phone width is about 36 characters here.

## Contents
1. [Sign-in, customer app](#1-sign-in-customer-app)
2. [Sign-in, staff app](#2-sign-in-staff-app)
3. [OTP](#3-otp)
4. [Tanks tab](#4-tanks-tab)
5. [Live tank](#5-live-tank)
6. [Level history](#6-level-history)
7. [Alerts](#7-alerts)
8. [Home tab, account holder](#8-home-tab-account-holder)
9. [Home tab, family member](#9-home-tab-family-member)
10. [Site page](#10-site-page)
11. [Customers tab (staff)](#11-customers-tab-staff)
12. [Register device (production)](#12-register-device-production)
13. [Nearby](#13-nearby)
14. [Receiver control over Bluetooth](#14-receiver-control-over-bluetooth)
15. [Receiver settings (pump mode)](#15-receiver-settings-pump-mode)
16. [Account](#16-account)
17. [Common states](#17-common-states)

## 1. Sign-in, customer app

```
┌────────────────────────────────────┐
│ (◉)            STEP 1 OF 2 · SIGN IN│
│                                    │
│ Sign in to AQUA COMMUNICA          │
│ Enter your email and password,     │
│ then verify with a single-use code.│
│ ┌────────────────────────────────┐ │
│ │ Email address                  │ │
│ │ ✉ ▭ name@example.com           │ │
│ │ Password                       │ │
│ │ 🔒 ▭ Your password          👁 │ │
│ │ Continue to verify with a      │ │
│ │ single-use email OTP.          │ │
│ │ ┌ ! error message ───────────┐ │ │
│ │ [     Continue & send OTP     ]│ │
│ └────────────────────────────────┘ │
│    New customer? Create account    │
│ 🔒 Device keys stay inside factory-│
│    provisioned hardware. Your      │
│    account only stores who may see │
│    and control your tanks.         │
│ Demo mode: customer@ or family@…,  │
│ any password, OTP 1234.            │
└────────────────────────────────────┘
```
- The demo line shows only with `USE_FAKE_AUTH=true`.
- **Create account screen:** First name, Last name, Email address, Phone number, Address, District, State, Pincode, GST number (optional), Password, Confirm password, [Create account]. All but the GST number are required. A field outside its length limits shows its own message, and "Check the marked fields." shows above the button. Afterwards sign-in shows "Account created. Sign in with your email and the password you just chose." with the email filled in.
- A staff account gets: "This account is for AQUA staff. Please use the AQUA Staff app."
- If the server reports a session on another phone, a dialog asks whether to sign that phone out.

## 2. Sign-in, staff app

```
┌────────────────────────────────────┐
│ (◉) ⟨STAFF⟩                 SIGN IN│
│ Sign in to AQUA Staff              │
│ Enter your work email and password.│
│ ┌────────────────────────────────┐ │
│ │ Email address  ✉ ▭             │ │
│ │ Password       🔒 ▭         👁 │ │
│ │ Staff accounts sign in with a  │ │
│ │ password. No code is needed.   │ │
│ │ ┌ ! This is a customer account.│ │
│ │ │   Please use the AQUA        │ │
│ │ │   COMMUNICA app.             │ │
│ │ [            Sign in          ]│ │
│ └────────────────────────────────┘ │
│ 🔒 Device keys stay inside factory-│
│    provisioned hardware…           │
│ Demo mode: production@, dealer@ or │
│ executive@…, any password.         │
└────────────────────────────────────┘
```
If a staff response asks for a code, Sign in continues to the OTP screen. The server sends none to staff.

### License (staff app, before sign-in)

```
┌────────────────────────────────────┐
│ License                            │
│ AQUA Staff                         │
│   [Customer ID]   |    Register    │
│ Already registered? Enter your     │
│ company's Softland Customer ID…    │
│ Customer ID  ▭                     │
│ ┌ ! The license has expired…       │
│ [        Validate license        ] │
└────────────────────────────────────┘
```
Register tab: company name, contact person, contact phone, email, phone, GST number, address 1, address 2 (optional), city, state, pincode. It returns a Customer ID, which is filled in on the Customer ID tab and validated at once. Typed text stays when switching tabs.

## 3. OTP

```
┌────────────────────────────────────┐
│ ← Verify login                     │
│                STEP 2 OF 2 · VERIFY │
│ Enter your code                    │
│ We sent a 4-digit code to          │
│ anil.k@example.in                  │
│ Single-use code                    │
│ ┌────────────────────────────────┐ │
│ │             ••••               │ │
│ └────────────────────────────────┘ │
│ Code valid for 04:59               │
│ [            Verify             ]  │
│ [ Send a new code ]                │
└────────────────────────────────────┘
```
- One 4-digit field. The fourth digit verifies on its own.
- When the 5 minutes run out: "The code has expired. Send a new one."
- After a resend: "A new code was sent to your email."

## 4. Tanks tab

```
┌────────────────────────────────────┐
│ My tanks                           │
│ Anil Kumar                         │
│ Your tanks                  2 tanks│
│ ┌────────────────────────────────┐ │
│ │ ┌──┐ Home – overhead tank    › │ │
│ │ │▓▓│ 📍 Thrissur               │ │
│ │ └──┘ Overhead tank · 150 cm    │ │
│ │      high · 1000 litres · 4    │ │
│ │      sensors                   │ │
│ │      50 %                      │ │
│ │      50% to <75% ⟨Pump ON⟩     │ │
│ │      ⟨Inflow⟩                  │ │
│ └────────────────────────────────┘ │
│ ┌────────────────────────────────┐ │
│ │ ┌──┐ Garden tank             › │ │
│ │ │  │ No connection · last      │ │
│ │ └──┘ update shown              │ │
│ │      No data      ⟨Stale⟩      │ │
│ └────────────────────────────────┘ │
├────────────────────────────────────┤
│ Tanks  Home  Alerts  Nearby  Account│
└────────────────────────────────────┘
```
- Each card has a gauge, name, place, then the level ("50 %", "No data" or "Sensor fault – check probes"), the band, and pills: Pump ON, Inflow, Stale ("No Transmitter" when the tank has none).
- "No connection · last update shown" appears inside a card whose last refresh failed.
- Empty: "No tanks yet. Ask your installer to add your devices."

## 5. Live tank

```
┌────────────────────────────────────┐
│ ← Home – overhead tank             │
│ ⚠ No connection. Showing the last  │
│   update; it refreshes when the    │
│   connection is back. (poll failed)│
│ ┌ ⟨Live · 30 s ago⟩   GW-30000001 ┐│
│ ┌ Reported water level ──────────┐ │
│ │  ┌──────┐   50 %               │ │
│ │  │      │   50% to <75%        │ │
│ │  │▓▓▓▓▓▓│   No inflow          │ │
│ │  │▓▓▓▓▓▓│   (Low water)        │ │
│ │  └──────┘                      │ │
│ │ TX-10000001 · Updated 30 s ago │ │
│ └────────────────────────────────┘ │
│ ┌ Pump controller ── RX-50000001 ┐ │
│ │ State     Time left  Last cmd  │ │
│ │ RUNNING   9:44       OK        │ │
│ │ [ Start pump ]  [ Stop pump ]  │ │
│ │ Start not available: Tank is   │ │
│ │ full                           │ │
│ │ Waiting for the connection…    │ │
│ └────────────────────────────────┘ │
│ ┌ Device health ─────────────────┐ │
│ │ Transmitter battery   3.05 V   │ │
│ │ Connection  Online · GW …      │ │
│ │ Receiver state  RUNNING  9:44  │ │
│ └────────────────────────────────┘ │
│ [ 📈 Level history ]               │
└────────────────────────────────────┘
```
- **Live strip:** "Live · 30 s ago" when the data is fresh, else "Stale · …", or "No Transmitter" when the tank has none. It also shows the Gateway, or the Receiver when there is no Gateway.
- **Level card:** "Water flowing in" or "No inflow". "Low water" shows when the low alarm is on.
- **Pump card:** shown only when the site has a Receiver.
  - Last command is "Sending", "OK" or "Failed".
  - "Start not available: <reason>" gives the reason Start is off: Sensor fault – check probes, No fresh level data, Tank is full, Pump is in stop hold, try later.
  - The result line sits below the buttons.
- **Device health:**
  - Battery: "Low – plan a replacement" or "Critical – replace the battery".
  - Connection: Online or Offline, "Last seen …", for the GW, or the RX when there is no Gateway.
  - Receiver state: NORMAL, RUNNING or STOPPING (stop hold).
- **Level history:** shown only when the site has a Transmitter.

## 6. Level history

```
┌────────────────────────────────────┐
│ ← History – Home – overhead tank   │
│ ( 24 hours )( 7 days )             │
│ 100%┤      ┌┐      ┌┐       ┌┐     │
│  75%┤ ┌┐   ││   ┌──┘└┐ ┌┐ ┌─┘└┐    │
│  50%┤┌┘└┐ ┌┘└┐  │    │┌┘└┐│   │    │
│  25%┼┘  └─┘  └──┘    └┘  └┘   │    │
│   0%┴──────────────────────────    │
│     14:22  20:20  02:19  08:18     │
└────────────────────────────────────┘
```
- 24 hours shows times on the axis; 7 days shows weekdays.
- Empty: "No readings in this period."

## 7. Alerts

```
┌────────────────────────────────────┐
│ Alerts                             │
│ Active alerts first                │
│ Alerts                      1 open │
│ ┌────────────────────────────────┐ │
│ │ ⚠ Low battery           [Ack]  │ │
│ │ Home – overhead tank           │ │
│ │ TX battery 3.05 V · Raised 3 h │ │
│ │ ago                            │ │
│ └────────────────────────────────┘ │
│ ┌────────────────────────────────┐ │
│ │ ✓ Low water                    │ │
│ │ Raised 1 d ago · cleared 20 h  │ │
│ │ ago · acknowledged: Pump fixed │ │
│ └────────────────────────────────┘ │
└────────────────────────────────────┘
```
- **Titles:** Device offline, Low water, Low battery, Sensor fault, No data from transmitter. A cleared alert has the same title with a check icon.
- **Site line:** for staff, the site line also names the customer.
- **Ack dialog:** "Acknowledge alert", field "Note (optional)", buttons [Cancel] [Acknowledge].
- **Empty:** "No alerts."

## 8. Home tab, account holder

```
┌────────────────────────────────────┐
│ My home                            │
│ Anil Kumar                         │
│ ┌────────────────────────────────┐ │
│ │ Anil Kumar                     │ │
│ │ anil.k@example.in              │ │
│ │ +91 98470 11111 · Thrissur     │ │
│ └────────────────────────────────┘ │
│ Sites                       2 sites│
│ ┌ Home – overhead tank ────────› ┐ │
│ │ Thrissur · TX · GW · RX        │ │
│ │ ⟨Devices complete⟩             │ │
│ └────────────────────────────────┘ │
│ ┌ Garden tank ─────────────────› ┐ │
│ │ ⟨Needs TX, RX⟩                 │ │
│ └────────────────────────────────┘ │
│ [ + Add site ]                     │
│ App users                   2 users│
│  Anil Kumar                        │
│  Account holder · anil.k@…         │
│  Devi Kumar                   [👤−]│
│  Family member · devi.k@…          │
│ [ + Add family member ]            │
│ Ownership                          │
│ [ ⇄ Transfer ownership ]           │
└────────────────────────────────────┘
```
- `[👤−]` is the remove-person button (tooltip "Remove Devi Kumar"). The account holder has none.
- A site is complete once it has a TX and an RX; the Gateway is optional.
- **Add site dialog:** "Tank or site name", "Place (optional)", "Tank type" (required; Other adds "Enter the tank type", required), "Tank height (optional)" (cm), "Capacity" (litres, required), "Number of sensors" (1–4, required), [Cancel] [Add].
- **Locations:** sites are grouped under their place ("Thrissur · 2 tanks"); those without one come last under "No place set". With edit rights, **Add tank** on a place opens the same dialog with the place filled in.
- **Add family member dialog:** "First name", "Last name (optional)", "Email address", [Cancel] [Add].
- **Transfer ownership** (account holder with at least one site): opens the Create account form without the passwords, titled "Transfer ownership". The button asks "Transfer ownership?" with the new owner's name, email and phone, [Cancel] [Transfer]; then "Ownership transferred" [OK] on Home, which now has no sites.
- **Staff:** they open the same page from the Customers tab. It is titled with the customer's name, subtitle "Customer".

## 9. Home tab, family member

```
┌────────────────────────────────────┐
│ My home                            │
│ Anil Kumar                         │
│ 🔒 You can see this account. Only  │
│    the account holder can add      │
│    sites, change devices and       │
│    settings, or add family members.│
│ (contact card)                     │
│ Sites                       1 site │
│ ┌ Home – overhead tank ────────› ┐ │
│ App users                   2 users│
│  Anil Kumar · Account holder …     │
│  Devi Kumar · Family member …      │
│        (no Add or remove buttons)  │
└────────────────────────────────────┘
```

## 10. Site page

Account holder and staff:
```
┌────────────────────────────────────┐
│ ← Garden tank                      │
│   Anil Kumar                       │
│ ┌ 📍 Site details ──────── [Edit] ┐│
│ │ Garden tank · Thrissur         │ │
│ └────────────────────────────────┘ │
│ ┌ ▦ Devices ─────────────────────┐ │
│ │ Add Receiver to finish this    │ │
│ │ site.                          │ │
│ │ ((•)) TX-60000001         [⛓̸] │ │
│ │       Transmitter · SN-TX-88   │ │
│ │ [ + Assign device ]            │ │
│ └────────────────────────────────┘ │
│ ┌ ☰ Pump & alarm settings ───────┐ │
│ │ ⚠ The saved settings are out of│ │
│ │   range: … Change them here and│ │
│ │   save. (only when out of range)│ │
│ │ Pump run limit          30 min │ │
│ │ The server stops the pump after│ │
│ │ this long.                     │ │
│ │ ━━━━●━━━━━━━━━━━━━━━━          │ │
│ │ Low-water alert                │ │
│ │ ( Off )(✓ 25 % )( 50 % )       │ │
│ │ Offline alert after     15 min │ │
│ │ ━●━━━━━━━━━━━━━━━━━━━          │ │
│ │ [ Save settings ] / Saved      │ │
│ └────────────────────────────────┘ │
│ ┌ Receiver pump mode ────────────┐ │
│ │ Assign a Receiver to this site │ │
│ │ first.                         │ │
│ │ [ Find receiver nearby ] (off) │ │
│ └────────────────────────────────┘ │
│ [ 💧 Open live tank ] (off until   │
│                     TX and RX)     │
└────────────────────────────────────┘
```
- `[⛓̸]` is the unlink button (tooltip "Remove TX-60000001").
- **Ranges:** run limit 5–120 min, offline alert 10–120 min.
- **Once a Receiver is assigned:** the Receiver card says "Stand next to RX-… Find it in Nearby…", and **Find receiver nearby** opens Nearby, where the user taps Scan.
- **Edit dialog:** "Tank or site name", "Place (optional)", "Tank type" (required; Other adds "Enter the tank type", required), "Tank height (optional)" (cm), "Capacity" (litres, required), "Number of sensors" (1–4, required), [Cancel] [Save].
- **Shared devices:** with edit rights, **Use another tank's device** shows when another of the customer's tanks has a Gateway or repeater this one can use. Its dialog lists them; tapping one adds it. A shared device reads "Gateway · Shared with Garden sump", and removing it keeps it on the other tanks.
- **Device rows:** with edit rights, each has Replace (⇄) and Remove icons. **Replace dialog:** names the old device and any other tanks that share it, "New serial number", [Cancel] [Replace]. A repeater also has the type list.
- **Assign device dialog:**
  ```
  ┌ Assign device ─────────────────┐
  │ Device type  [Transmitter (TX)▾]│
  │ Serial number ▭                │
  │ As registered by production    │
  │          [Cancel]  [Assign]    │
  └────────────────────────────────┘
  ```
  While mapping it lists three steps: Checking the device with the server, Sending details to the device, Recording it as mapped. Then "Device mapped successfully." If only the last step failed, the button becomes [Try again].

  Errors: "No registered device has this serial number.", "This device is already assigned to another site.", "This site already has a TX. Remove it first."

**Family member:**
- A note at the top: "Only the account holder can change devices and settings."
- The Devices card says "This site still needs Receiver." while incomplete.
- No Edit, Assign or remove buttons.
- Sliders and choices are greyed; no Save; no Receiver card.

## 11. Customers tab (staff)

```
┌────────────────────────────────────┐
│ My customers                       │
│ Demo Dealer                        │
│ 🔍 ▭ Search name, email, phone or  │
│      place                         │
│ Allocated to you        4 customers│
│ ┌ Anil Kumar ──────────────────› ┐ │
│ │ anil.k@example.in · Thrissur,  │ │
│ │ Kerala                         │ │
│ │ ⟨1 site⟩ ⟨3 devices⟩ ⟨Ready⟩   │ │
│ └────────────────────────────────┘ │
│ ┌ Joseph Varghese ─────────────› ┐ │
│ │ ⟨1 site⟩ ⟨0 devices⟩           │ │
│ │ ⟨Set-up pending⟩               │ │
│ └────────────────────────────────┘ │
├────────────────────────────────────┤
│ Customers  Alerts  Nearby  Account │
└────────────────────────────────────┘
```
- "Ready" means no site is waiting for devices; "Set-up pending" means one is.
- No match: "No customer matches."
- None allocated: "No customers are allocated to you yet. Ask your administrator to allocate them."

## 12. Register device (production)

```
┌────────────────────────────────────┐
│ (◉) Register device                │
│     production@demo.in             │
│ Add AQUA products                  │
│ Switch on the blank device and keep│
│ the phone close to it…             │
│ [      ⚡ Give Life To Device     ] │
│ [      ⟲ Reset Device            ] │
│ [      ⇄ Replace device          ] │
│ [      ↺ Completed devices       ] │
├────────────────────────────────────┤
│   Register     Nearby     Account  │
└────────────────────────────────────┘
```
- **Give Life To Device** opens its own screen: 1. Device type; 2. Nearby devices (Bluetooth name, address, signal), Scan again; [Create new device]; 3. New device (serial number, UID, secret code, Bluetooth name, valid until). A device that already has details shows them under "3. Details on the device", and the button reads [Change details]; a box then asks [Keep] / [Reset and create new]. For a replaced device the button is off and a note points to Reset Device. After a failed write the button reads [Send again]. After success: the details read from the device (Current details and Previous details after a change), [Print label], [Print on another printer], [Next device].
- **Reset Device / Replace device:** 1. serial number, [Find device], then its details; 2. nearby devices, Scan again; [Reset device] (asks first) or [Send details to device]. After a replacement, Reset marks the devices "Old device" and "In use"; the old one gets [Clear old device]. Resetting "In use" clears the old one too. If the server cannot be told: [Tell the server again]. Replace ends with the details and [Print label].
- **Completed devices:** search box, type filter chips with counts (All, Transmitter, Repeater FR#1, Repeater FR#2, Gateway, Receiver), list (serial number, type, time, and ⟨Reset⟩ or ⟨Replaced⟩), [Export N devices (CSV)] for the devices shown, which opens the phone's share sheet, then a details page with [Print label].
- **Printer** (printer icon on the Register tab; opens by itself before the first print): Paired [Use], Found nearby [Pair], Search again. Pairing also chooses the printer.
- **2-inch label:** AQUA COMMUNICA, large serial number, type, UID, UUID (once the server sends it), Bluetooth name, validity, time. The secret code is not printed; it stays on the screen. After a change also PREVIOUS DETAILS (NOT VALID).

## 13. Nearby

```
┌────────────────────────────────────┐
│ Nearby devices                     │
│ Bluetooth · transmitters and       │
│ receivers                          │
│ ┌ ! Allow Nearby devices for this ┐│
│ │   app… (scan error, when any)   ││
│ ━━━━━━━━━ (progress while scanning)│
│ Found · 2 devices                  │
│ ┌ TX 10000001                     ┐│
│ │ Level 50 % · Inflow no ·        ││
│ │ Battery 3.05 V          -62 dBm ││
│ ┌ SILRX0001                 › ┐│
│ │ Receiver · -70 dBm              ││
│                     [ ⦿ Scan ]     │
└────────────────────────────────────┘
```
- **Empty list:** "Stand near the tank or receiver and tap Scan." While scanning: "Looking for AQUA devices…".
- **Scan button:** becomes [Stop] while scanning. A scan runs 20 s.
- **Tapping a Receiver:** production cannot open it (no arrow). For family members it opens Pump control. Staff and the account holder first choose "Pump control" (Start or stop the pump) or "Receiver settings" (Start-hold, stop-until-start, starter pulse).

## 14. Receiver control over Bluetooth

```
┌────────────────────────────────────┐
│ ← SILRX0001                    │
│ ┌────────────────────────────────┐ │
│ │ Receiver      50000001         │ │
│ │ State         NORMAL           │ │
│ │ Level         50 %             │ │
│ │ Inflow        No   (when fresh)│ │
│ │ Pump          RUNNING 9:44     │ │
│ │ Transmitter   10000001         │ │
│ │ Data age      12 s             │ │
│ └────────────────────────────────┘ │
│ [ ▶ START ]        [ ■ STOP ]      │
│ ━━━━━━━ (while sending)            │
│ ✓ OK                               │
│ Bluetooth control needs an internet│
│ connection: the server signs each  │
│ command.                           │
└────────────────────────────────────┘
```
- START is off on old data, at 100 % and in stop hold.
- Connecting shows a spinner. A failed connect or a lost link shows a full-screen message with [Reconnect].

## 15. Receiver settings (pump mode)

```
┌────────────────────────────────────┐
│ ← Receiver settings                │
│   RX-50000001                      │
│ ┌────────────────────────────────┐ │
│ │ Pump mode                      │ │
│ │ Match the customer's starter   │ │
│ │ panel. The receiver reads the  │ │
│ │ values back after saving.      │ │
│ │ ⚠ Could not read the receiver's│ │
│ │   current settings… (only when │ │
│ │   the read failed)             │ │
│ │ Start-hold               [on]  │ │
│ │ Keep the start contact closed  │ │
│ │ while the pump runs            │ │
│ │ Stop-until-start         [off] │ │
│ │ Keep the stop contact closed   │ │
│ │ until the next start           │ │
│ │ Starter pulse             3 s  │ │
│ │ ━━●━━━━━━━━━ (1–10 s)          │ │
│ │ [ ✱ Send to receiver ]         │ │
│ │ ✓ Saved on the receiver: …     │ │
│ └────────────────────────────────┘ │
│ ℹ Stay next to the receiver until  │
│   the result shows. Internet is    │
│   needed: the server signs every   │
│   change.                          │
└────────────────────────────────────┘
```
- The switches and the pulse start from the Receiver's current settings.
- Send asks first: "Send to receiver?" [Cancel] [Send].

## 16. Account

```
┌────────────────────────────────────┐
│ Account                            │
│ Profile and session                │
│ ┌ Anil Kumar · anil.k@example.in ┐ │
│ ┌ Role    Customer               ┐ │
│ │ Server  https://aqua.example.in│ │
│ ┌ Demo data ─────────────────────┐ │
│ │ Tanks, alerts, history and pump│ │
│ │ use demo data until the server │ │
│ │ endpoints are ready.           │ │
│ [ ⎋ Log out ]                      │
└────────────────────────────────────┘
        ┌ Log out? ─────────────────┐
        │ You will need your password│
        │ and a new email code to    │
        │ sign in again.             │
        │        [Cancel] [Log out]  │
        └────────────────────────────┘
```
- **Role labels:** Customer, Customer (family member), Dealer, Dealer executive, Company executive, Production.
- **License card (staff only):** status pill (Active, or days left in the last 10 days), company, Customer ID, valid until, Check license.
- **Demo data card:** shows only when `USE_FAKE_DATA` is on (off by default, so live builds do not show it).
- **Staff log-out text:** "You will need your password to sign in again."

## 17. Common states

| State                                | Shows                                                                                                                                              |
| ------------------------------------ | -------------------------------------------------------------------------------------------------------------------------------------------------- |
| Loading                              | Centred spinner                                                                                                                                    |
| First load failed                    | Cloud icon, message, [Try again]                                                                                                                   |
| Refresh failed, data shown           | Last data + "No connection. Showing the last update; it refreshes when the connection is back." (Tanks cards: "No connection · last update shown") |
| Read-only (family)                   | Lock note at top, greyed controls                                                                                                                  |
| Bluetooth link lost / connect failed | Message + [Reconnect]                                                                                                                              |
| Empty list                           | One-line hint (for example "No customer matches.")                                                                                                 |
