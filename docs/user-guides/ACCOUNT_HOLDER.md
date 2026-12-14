# Account holder guide (AQUA COMMUNICA app)

For the customer who owns the AQUA account (role `parent_user`). You can see your tanks, start and stop the pump, and manage your sites, devices, settings and family members.

## 1. Sign in
1. Open **AQUA COMMUNICA**.
2. Enter your email and password, then tap **Continue & send OTP**.
3. Enter the 4-digit code from your email. It is valid for 5 minutes; tap **Send a new code** if it runs out.
4. If you are signed in on another phone, the app asks whether to sign that phone out.

You stay signed in until you log out. If the app says "This account is for AQUA staff", use the **AQUA Staff** app instead.

## 2. The tabs

| Tab | What it is for |
|---|---|
| Tanks | Your tanks: level, pump, live view |
| Home | Your account: sites, devices, settings, family |
| Alerts | Low water, offline devices, low battery |
| Nearby | Bluetooth: find transmitters and Receivers near you |
| Account | Your profile and Log out |

## 3. Check a tank
1. **Tanks** lists each tank with its level band and pump state.
2. Tap a tank for the live view: level band, inflow, battery and how old the data is ("Live · 30 s ago").
3. **No data** (grey) means the last report is older than 10 minutes or the tank is not reporting. Check the transmitter and gateway power.
4. Tap **Level history** for the last 24 hours or 7 days.

The app refreshes every 30 seconds. With a weak signal it keeps the last reading and shows **No connection**; it updates when the signal is back.

## 4. Start or stop the pump
1. Open the tank and tap **Start pump** or **Stop pump**.
2. Wait for the result. "Waiting for the connection…" means the signal is weak; the app keeps trying for up to 70 seconds.
3. Start is not available when the tank is full, when the data is old, or during stop hold.

If the result does not come in time, check the pump state before pressing again.

## 5. Manage your sites (Home tab)

### Add a site
1. **Home** → **Add site**.
2. Enter a name (for example "Garden tank") and a place, then **Save**.

### Rename a site
Open the site → **Edit** in Site details.

### Add devices to a site
A site needs a Transmitter (TX), a Gateway (GW) and a Receiver (RX).
1. Open the site → **Assign device**.
2. Choose the device type and enter the serial number from the carton label.
3. Tap **Assign**. Repeat for each device. The site shows **Devices complete** when all three are there.

Messages you may see:
- *Not registered*: check the serial number, or ask your dealer.
- *On another site*: the device is already in use.

### Remove a device
Open the site → the bin icon next to the device → confirm.

### Pump and alarm settings
On the site page:
- **Pump run limit** (5–120 min): the server stops the pump after this long.
- **Low-water alert**: Off, 25 % or 50 %.
- **Offline alert after** (10–120 min): warn when a device stops reporting.

Tap **Save settings**. If a setting shows as out of range, change it and save.

### Receiver pump mode (next to the Receiver)
1. Stand next to the Receiver. Open the site → **Find receiver nearby**, or use **Nearby** → **Scan**.
2. Tap the Receiver → **Receiver settings**.
3. Set the start hold, stop-until-start and starter pulse (1–10 s), then **Send to receiver** and confirm.
4. Stay next to the Receiver until the result shows. The Receiver reads the values back.

The internet is needed: the server signs every change.

## 6. Family members
Family members can see your account and start or stop the pump. They cannot change anything else.

- **Add**: **Home** → **Add family member** → first name, last name (optional) and email → **Save**. They get an email to set their password, then sign in to AQUA COMMUNICA with the OTP like you.
- **Remove**: the bin icon next to their name → confirm.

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

| Message | What to do |
|---|---|
| No connection | Move to better signal; the app updates by itself |
| No answer from the receiver. Move closer and try again. | Stand closer to the Receiver |
| No internet. Bluetooth control still needs the internet… | Turn on mobile data or Wi-Fi |
| Allow Nearby devices for this app… | Allow the permission, or turn it on in the phone's Settings → Apps |
| Security check failed, try again | Press again; the Receiver's code changed |
| Tank is full / Pump is in stop hold | Wait; the pump cannot start now |
