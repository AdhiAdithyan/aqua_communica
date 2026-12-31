# Account holder guide (AQUA COMMUNICA app)

For the customer who owns the AQUA account (role `parent_user`). You can see your tanks, start and stop the pump, and manage your sites, devices, settings and family members.

## 1. Create your account and sign in
**New customer:** open **AQUA COMMUNICA**, tap **New customer? Create account**, fill in every field (the GST number is optional) and tap **Create account**. Then sign in with that email and the code sent to it:

1. Open **AQUA COMMUNICA**.
2. Enter your email, then tap **Continue & send OTP**.
3. Enter the 4-digit code from your email. It is valid for 5 minutes; tap **Send a new code** if it runs out.
4. If you are signed in on another phone, the app asks whether to sign that phone out.

You stay signed in until you log out. If the app says "This account is for AQUA staff", use the **AQUA Staff** app instead.

## 2. The tabs

| Tab     | What it is for                                                      |
| ------- | ------------------------------------------------------------------- |
| Tanks   | Your tanks: type, height, capacity, sensors, level, pump, live view |
| Home    | Your account: sites, devices, settings, family                      |
| Alerts  | Low water, offline devices, low battery                             |
| Nearby  | Bluetooth: find transmitters and Receivers near you                 |
| Account | Your profile and Log out                                            |

## 3. Check a tank
1. **Tanks** lists each tank with its level band and pump state.
2. Tap a tank for the live view: level band, inflow, battery and how old the data is ("Live · 30 s ago").
3. **No data** (grey) means the last report is older than 10 minutes or the tank is not reporting. Check the transmitter and gateway power.
4. Tap **Level history** for the last 24 hours or 7 days.

The app refreshes every 30 seconds. With a weak signal it keeps the last reading and shows **No connection**; it updates when the signal is back.

## 4. Start or stop the pump
1. Open the tank and tap **Start pump** or **Stop pump**.
2. Wait for the result. "Waiting for the connection…" means the signal is weak; the app keeps trying for up to 70 seconds.
3. Start is not available when the tank is full, when the data is old, on a sensor fault, or during stop hold. The pump card says why ("Start not available: …").

If the result does not come in time, check the pump state before pressing again.

## 5. Manage your sites (Home tab)

### Add a site
1. **Home** → **Add site**.
2. Enter a tank or site name (for example "Garden tank") and a place (optional).
3. Choose the tank type (for **Other**, type what kind of tank it is), enter the capacity in litres and choose the number of sensors (1–4). All three are required. If you know it, also enter the height (cm). Then tap **Add**.

For another tank at the same place, tap **Add tank** next to the place name. Each tank needs its own Transmitter and Receiver. Tanks can share a Gateway or repeater: open the second tank and tap **Use another tank's device**. A tank that shares a Gateway does not get its readings yet: its Receiver cannot reach the server (F-10).

### Rename a site or change tank details
Open the site → **Edit** in Site details → change the name, place or tank details → **Save**.

### Add devices to a site
A site needs a Transmitter (TX) and a Receiver (RX). A Gateway (GW) and repeaters are optional: without a Gateway the Receiver takes the Transmitter's data directly.
1. Open the site → **Assign device**.
2. Choose the device type and enter the serial number from the carton label.
3. Tap **Assign**. Repeat for each device. Until the site is complete, the Devices card says what is missing (for example "Add Receiver to finish this site.").
4. Once the TX and RX are there, the site card on **Home** shows **Devices complete**, and **Open live tank** works.

Messages you may see:
- "No registered device has this serial number.": check the serial number, or ask your dealer.
- "This device is already assigned to another site.": the device is already in use.
- "This site already has a TX. Remove it first.": a site takes one TX, one GW and one RX.

### Replace a device
Open the site → the ⇄ icon next to the device (tooltip "Replace TX-…") → enter the serial number of the new device → **Replace**. The new device must be the same type and not in use on any tank. If other tanks share the device, it changes on all of them. After a new Transmitter, level history starts again.

### Remove a device
Open the site → the unlink icon next to the device (tooltip "Remove TX-…") → **Remove**.

### Pump and alarm settings
On the site page:
- **Pump run limit** (5–60 min): the server stops the pump after this long.
- **Low-water alert**: Off, 25 % or 50 %.
- **Offline alert after** (10–120 min): warn when a device stops reporting.

Tap **Save settings**. If a setting shows as out of range, change it and save.

### Receiver pump mode (next to the Receiver)
1. Stand next to the Receiver. Open the site → **Find receiver nearby** (works once the site has a Receiver), or use the **Nearby** tab.
2. Tap **Scan**, then tap the Receiver → **Receiver settings**.
3. The app reads the Receiver's current settings. If it cannot, a warning says the values shown are defaults: check each one before sending.
4. Set **Start-hold**, **Stop-until-start** and the **Starter pulse** (1–10 s), then **Send to receiver** → **Send**.
5. Stay next to the Receiver until the result shows ("Saved on the receiver: …"). The Receiver reads the values back.

The internet is needed: the server signs every change.

## 6. Family members
Family members can see your account and start or stop the pump. They cannot change anything else.

- **Add**: **Home** → **Add family member** → first name, last name (optional) and email address → **Add**. They sign in to AQUA COMMUNICA with their email address and the 4-digit code, like you.
- **Remove**: the remove-person icon next to their name (tooltip "Remove <name>") → **Remove**.

### Transfer ownership
Use this when someone else takes over your tanks, for example when you sell the house.

1. **Home** → **Transfer ownership**.
2. Enter the new owner's details. Use an email address that has no AQUA account yet.
3. Tap **Transfer ownership**. AQUA COMMUNICA emails a 6-digit code to you. Enter it on the next screen and tap **Confirm**. Nothing moves until the code is right.

All your tanks and devices move to the new owner, who gets the username and password by email. You and your family members can no longer see or control them. You cannot undo this.

## 7. Alerts
- **Alerts** shows open alerts first.
- Tap **Ack** to acknowledge one, with a note if you like (for example "Gateway power checked").
- An alert clears on its own when the cause is fixed.

## 8. Pump control over Bluetooth
When you are next to the Receiver:
1. **Nearby** → **Scan** (allow Nearby devices / Bluetooth when asked).
2. Tap the Receiver → **Pump control**.
3. Tap **START** or **STOP** and wait for the result.

Bluetooth control still needs the internet for each command. If the link drops, tap **Reconnect**.

## 9. Problems

| Message                                                  | What to do                                                         |
| -------------------------------------------------------- | ------------------------------------------------------------------ |
| No connection                                            | Move to better signal; the app updates by itself                   |
| No answer from the receiver. Move closer and try again.  | Stand closer to the Receiver                                       |
| No internet. Bluetooth control still needs the internet… | Turn on mobile data or Wi-Fi                                       |
| Allow Nearby devices for this app…                       | Allow the permission, or turn it on in the phone's Settings → Apps |
| Security check failed, try again                         | Press again; the Receiver's code changed                           |
| Tank is full / Pump is in stop hold                      | Wait; the pump cannot start now                                    |
