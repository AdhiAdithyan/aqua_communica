# Wireframes

Low-fidelity layouts of the app as built. They show structure and content, not exact styling: colours, type and spacing come from `lib/features/common/theme.dart` (AQUA design system). Labels in `[brackets]` are buttons; `( )` are choices; `▭` is a text field; `━━●━━` is a slider.

Phone width is about 36 characters here.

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
11. [My customers (staff)](#11-my-customers-staff)
12. [Register device (production)](#12-register-device-production)
13. [Nearby](#13-nearby)
14. [Receiver control over Bluetooth](#14-receiver-control-over-bluetooth)
15. [Receiver pump mode](#15-receiver-pump-mode)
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
│ 🔒 Device keys stay inside factory-│
│    provisioned hardware…           │
│ Demo mode: customer@ or family@…,  │
│ any password, OTP 1234.  (demo only)│
└────────────────────────────────────┘
```

## 2. Sign-in, staff app

```
┌────────────────────────────────────┐
│ (◉) [STAFF]                 SIGN IN│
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
│ Demo mode: production@, dealer@ or │
│ executive@…, any password.         │
└────────────────────────────────────┘
```

## 3. OTP

```
┌────────────────────────────────────┐
│ ←              STEP 2 OF 2 · VERIFY │
│ Enter your code                    │
│ We sent a 4-digit code to          │
│ anil.k@example.in                  │
│      ┌──┐ ┌──┐ ┌──┐ ┌──┐           │
│      │ 1│ │ 2│ │ 3│ │ 4│           │
│      └──┘ └──┘ └──┘ └──┘           │
│ Code valid for 04:59               │
│ [            Verify             ]  │
│ [ Send a new code ]                │
└────────────────────────────────────┘
```
Four digits verify on their own.

## 4. Tanks tab

```
┌────────────────────────────────────┐
│ My tanks                           │
│ Your tanks                         │
│ ┌────────────────────────────────┐ │
│ │ 💧 Home – overhead tank        │ │
│ │    Thrissur                    │ │
│ │    50 %  ·  50% to <75%        │ │
│ │    [Pump ON]   30 s ago        │ │
│ └────────────────────────────────┘ │
│ ┌────────────────────────────────┐ │
│ │ 💧 Garden tank                 │ │
│ │    No data                     │ │
│ └────────────────────────────────┘ │
│ ⚠ No connection · last update shown│
├────────────────────────────────────┤
│ Tanks  Home  Alerts  Nearby  Account│
└────────────────────────────────────┘
```
Empty: "No tanks yet. Ask your installer to add your devices."

## 5. Live tank

```
┌────────────────────────────────────┐
│ ← Home – overhead tank             │
│ ┌ Live · 30 s ago ── RX-50000001 ┐ │
│ ┌────────────────────────────────┐ │
│ │ Reported water level           │ │
│ │  ┌──────┐   50 %               │ │
│ │  │      │   50% to <75%        │ │
│ │  │▓▓▓▓▓▓│   No inflow          │ │
│ │  │▓▓▓▓▓▓│   Battery 3.05 V     │ │
│ │  └──────┘                      │ │
│ └────────────────────────────────┘ │
│ ⚠ No connection. Showing the last  │
│   update… (only when a poll failed)│
│ ┌ Pump controller ───────────────┐ │
│ │ RX-50000001         RUNNING 9:44│ │
│ │ State RUNNING · Time left 9:44 │ │
│ │ Waiting for the connection…    │ │
│ │ [ Start pump ]  [ Stop pump ]  │ │
│ └────────────────────────────────┘ │
│ ┌ Devices ───────────────────────┐ │
│ │ TX · GW · RX  online / last seen│ │
│ └────────────────────────────────┘ │
│ [        Level history         ]   │
└────────────────────────────────────┘
```
Start is disabled at 100 %, on stale data and in stop hold.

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

## 7. Alerts

```
┌────────────────────────────────────┐
│ Alerts                             │
│ Active alerts first                │
│ Alerts                      2 open │
│ ┌────────────────────────────────┐ │
│ │ ⚠ Low battery           [Ack]  │ │
│ │ Home – overhead tank           │ │
│ │ TX battery 3.05 V · 3 h ago    │ │
│ └────────────────────────────────┘ │
│ ┌────────────────────────────────┐ │
│ │ ✓ Low water (cleared)          │ │
│ │ Raised 13 Dec · cleared 20 h   │ │
│ └────────────────────────────────┘ │
└────────────────────────────────────┘
```
Ack opens a dialog with an optional note. Staff see the customer name on each alert.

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
│ ┌ Home – overhead tank ──────────┐ │
│ │ Thrissur · TX · GW · RX        │ │
│ │ Devices complete             › │ │
│ └────────────────────────────────┘ │
│ ┌ Garden tank ───────────────────┐ │
│ │ Needs TX, RX                 › │ │
│ └────────────────────────────────┘ │
│ [ + Add site ]                     │
│ App users                   2 users│
│  Anil Kumar · Account holder       │
│  Devi Kumar · Family member    [🗑]│
│ [ + Add family member ]            │
└────────────────────────────────────┘
```
Staff open the same page from My customers, titled with the customer's name.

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
│  Anil Kumar · Account holder       │
│  Devi Kumar · Family member        │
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
│ │ Add Receiver to finish this site│ │
│ │ ((•)) TX-60000001          [🗑]│ │
│ │       Transmitter · SN-TX-88   │ │
│ │ [ + Assign device ]            │ │
│ └────────────────────────────────┘ │
│ ┌ ☰ Pump & alarm settings ───────┐ │
│ │ Pump run limit          30 min │ │
│ │ ━━━━●━━━━━━━━━━━━━━━━          │ │
│ │ Low-water alert                │ │
│ │ ( Off )(✓ 25 % )( 50 % )       │ │
│ │ Offline alert after     15 min │ │
│ │ ━●━━━━━━━━━━━━━━━━━━━          │ │
│ │ [ Save settings ] / Saved      │ │
│ └────────────────────────────────┘ │
│ ┌ Receiver pump mode ────────────┐ │
│ │ Stand next to RX-… Find it in  │ │
│ │ Nearby…                        │ │
│ │ [ Find receiver nearby ]       │ │
│ └────────────────────────────────┘ │
│ [ 💧 Open live tank ]              │
└────────────────────────────────────┘
```
Family member: a note "Only the account holder can change devices and settings." at the top; no Edit, Assign or remove buttons; sliders and choices greyed; no Save; no Receiver card.

Assign device dialog:
```
┌ Assign device ─────────────────┐
│ Device type  [Transmitter (TX)▾]│
│ Serial number ▭                │
│ As registered by production    │
│          [Cancel]  [Assign]    │
└────────────────────────────────┘
```

## 11. My customers (staff)

```
┌────────────────────────────────────┐
│ My customers                       │
│ Demo Dealer                        │
│ 🔍 ▭ Search name, email, phone or  │
│      place                         │
│ Allocated to you        4 customers│
│ ┌ Anil Kumar ────────────────────┐ │
│ │ anil.k@example.in · Thrissur   │ │
│ │ 1 site · 3 devices           › │ │
│ └────────────────────────────────┘ │
│ ┌ Joseph Varghese ───────────────┐ │
│ │ … · [Set-up pending]         › │ │
│ └────────────────────────────────┘ │
├────────────────────────────────────┤
│ Customers  Alerts  Nearby  Account │
└────────────────────────────────────┘
```

## 12. Register device (production)

```
┌────────────────────────────────────┐
│ (◉) Register device          [⇪]  │ ⇪ = Import CSV / Excel
│     production@demo.in             │
│ Add AQUA products                  │
│ Enter the serial number and secret │
│ code from the carton label.        │
│ ┌────────────────────────────────┐ │
│ │ Product role                   │ │
│ │ (Transmitter) ( Gateway )      │ │
│ │ ( Receiver )  ( Repeater FR#1 )│ │
│ │ (Repeater FR#2) ( Pump ctrl )  │ │
│ │ Serial number  # ▭ AQ-TX-2026-…│ │
│ │ Secret code    🔑 ▭ 10-char    │ │
│ │ Device UUID (optional) ▭       │ │
│ │ Leave empty to let the server  │ │
│ │ create one.                    │ │
│ │ [         🛡 Register         ]│ │
│ └────────────────────────────────┘ │
│ Registered this session          1 │
│ ┌ SN-RX-500 · id 42  [Registered]┐ │
├────────────────────────────────────┤
│   Register     Nearby     Account  │
└────────────────────────────────────┘
```

Import screen ("Import devices"): Sheet format note → [Choose .csv or .xlsx file] → rows with an error per bad row → [Register N devices] → per row "Registered · id …" or the server's message.

## 13. Nearby

```
┌────────────────────────────────────┐
│ Nearby devices                     │
│ Bluetooth · transmitters and       │
│ receivers                          │
│ ┌ ! Allow Nearby devices for this ┐│
│ │   app… (scan error, when any)   ││
│ ━━━━━━━━━ (progress while scanning)│
│ ┌ TX 10000001                     ┐│
│ │ Level 50 % · 3.05 V · -62 dBm   ││
│ ┌ RX-50000001                   › ┐│
│ │ Receiver · -70 dBm              ││
│ Stand near the tank or receiver    │
│ and tap Scan.                      │
│                        [ ⦿ Scan ] │
└────────────────────────────────────┘
```
Tapping a Receiver opens Pump control. Staff and the account holder first get a choice: "Pump control" (start or stop the pump) or "Receiver settings" (start-hold, stop-until-start, starter pulse).

## 14. Receiver control over Bluetooth

```
┌────────────────────────────────────┐
│ ← RX-50000001                      │
│ ┌────────────────────────────────┐ │
│ │ Receiver      50000001         │ │
│ │ Transmitter   10000001         │ │
│ │ Level         50 %             │ │
│ │ Inflow        No               │ │
│ │ Data age      12 s             │ │
│ │ Pump          RUNNING 9:44     │ │
│ └────────────────────────────────┘ │
│ ℹ Bluetooth control needs an       │
│   internet connection: the server  │
│   signs each command.              │
│ [  START  ]        [  STOP  ]      │
│ Result: OK                         │
└────────────────────────────────────┘
```
Lost link or failed connect: full-screen message with [Reconnect].

## 15. Receiver pump mode

```
┌────────────────────────────────────┐
│ ← Receiver settings                │
│   RX-50000001                      │
│ ℹ Internet is needed: the server   │
│   signs every change.              │
│ Pump mode                          │
│ [✓] Keep the start contact closed  │
│     while the pump runs            │
│ [ ] Keep the stop contact closed   │
│     until the next start           │
│ Starter pulse                 3 s  │
│ ━━━●━━━━━━━━━━ (1–10 s)            │
│ The receiver reads the values back │
│ after saving.                      │
│ [       Send to receiver       ]   │
│ Saved on the receiver: pulse 3 s.  │
└────────────────────────────────────┘
```
Send asks for confirmation first ("Send to receiver?").

## 16. Account

```
┌────────────────────────────────────┐
│ Account                            │
│ Profile and session                │
│ ┌ Anil Kumar · anil.k@example.in ┐ │
│ ┌ Role    Customer               ┐ │
│ │ Server  https://aqua.example.in│ │
│ ┌ Demo data (demo builds only)   ┐ │
│ │ Tanks, alerts, history and pump│ │
│ │ use demo data until the server…│ │
│ [ ⎋ Log out ]                      │
└────────────────────────────────────┘
        ┌ Log out? ─────────────────┐
        │ You will need your password│
        │ to sign in again.          │
        │        [Cancel] [Log out]  │
        └────────────────────────────┘
```

## 17. Common states

| State | Shows |
|---|---|
| Loading | Centred spinner |
| First load failed | Cloud icon, message, [Try again] |
| Refresh failed, data shown | Last data + "No connection. Showing the last update; it refreshes when the connection is back." |
| Read-only (family) | Lock note at top, greyed controls |
| Bluetooth link lost | Message + [Reconnect] |
| Empty list | One-line hint (for example "No customer matches.") |
