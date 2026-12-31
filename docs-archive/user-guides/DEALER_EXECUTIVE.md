# Dealer and executive guide (AQUA Staff app)

For dealers and company executives (roles `dealer`, `executive`). You set up and look after the customers allocated to you: their sites, devices, pump and alarm settings, Receiver pump mode and family members.

**Dealer executives** (role `dealer_executive`) use the same tabs and can do everything a dealer can, for their dealer's customers in their district.

## 1. Sign in
The first time, enter your company's Softland **Customer ID** and tap **Validate license**. The phone must set its date and time automatically. **Account** shows how long the license is valid.

1. Open **AQUA Staff** (not AQUA COMMUNICA).
2. Enter your work email and password and tap **Sign in**. Staff need no code. (Until the server stops sending codes to staff, you may still be asked for the emailed code.)

A customer account is turned away with "This is a customer account. Please use the AQUA COMMUNICA app."

## 2. The tabs

| Tab       | What it is for                                                           |
| --------- | ------------------------------------------------------------------------ |
| Customers | Customers allocated to you (screen title "My customers"); search; set-up |
| Alerts    | Alerts of all your customers, with the customer name                     |
| Nearby    | Bluetooth: transmitters and Receivers near you                           |
| Account   | Profile, role and Log out                                                |

## 3. Find a customer
- The **Customers** tab lists everyone allocated to you, with site and device counts. **Set-up pending** marks a customer with an unfinished site; **Ready** means all sites are complete.
- Search by name, email, phone or place.
- No customers? Ask your administrator to allocate them.

## 4. Set up a customer at their place

### 4.1 Add the site
Customer → **Add site** → tank or site name, place (optional), tank type (for **Other**, type what kind of tank it is), capacity (litres), number of sensors (1–4) and height (cm, optional) → **Add**.

For another tank at the same place, tap **Add tank** next to the place name. Each tank needs its own Transmitter and Receiver. Tanks can share a Gateway or repeater: open the second tank and tap **Use another tank's device**. A tank that shares a Gateway does not get its readings yet: its Receiver cannot reach the server (F-10).

### 4.2 Assign the devices
Open the site → **Assign device** → type and serial number (as registered by production) → **Assign**. A site needs a Transmitter and a Receiver; a Gateway and repeaters are optional. Once the TX and RX are there, the site card on the customer page shows **Devices complete** and **Open live tank** works. Remove a device with the unlink icon next to it.

- "No registered device has this serial number.": production has not registered that serial.
- "This device is already assigned to another site.": the device is in use elsewhere; remove it there first.
- "This site already has a TX. Remove it first.": a site takes one TX, one GW and one RX.

To swap a faulty device, tap the ⇄ icon next to it, enter the new serial number and tap **Replace**. The new device must be the same type and not in use. A shared Gateway or repeater changes on every tank that uses it.

### 4.3 Pump and alarm settings
On the site page, set:
- **Pump run limit**, 5–60 min;
- **Low-water alert**, Off / 25 % / 50 %;
- **Offline alert after**, 10–120 min.

Then tap **Save settings**.

### 4.4 Receiver pump mode
Stand next to the Receiver:
1. **Find receiver nearby** (works once the site has a Receiver) or the Nearby tab → **Scan** → tap the Receiver → **Receiver settings**.
2. The app reads the Receiver's current settings. If it cannot, a warning says the values are defaults: check each one against the customer's starter panel.
3. Set start hold, stop-until-start and starter pulse (1–10 s) → **Send to receiver** → **Send**.
4. Wait for "Saved on the receiver…". The Receiver reads the values back; a mismatch is reported.

**Pump run limit** (opened from a site, through **Find receiver nearby**)

The screen also shows the limit the Receiver holds now.

1. Save the site's **Pump run limit** first (section 4.3, 5 to 60 min).
2. Stand next to the Receiver → **Write site limit to receiver** → **Write**.
3. Wait for "Stored on the receiver". The new limit is active only after a restart: tap **Restart receiver now** and confirm. The Bluetooth link drops; tap **Reconnect** after a few seconds. If the pump is running, the receiver refuses the restart: restart it when the pump is idle. Power-cycling the receiver does the same.

### 4.5 Check it works
**Open live tank**: the level should show within a few minutes. Try **Start pump** and **Stop pump** with the customer.

### 4.6 Family members
Customer page → **Add family member** → first name, last name (optional), email address → **Add**. The person signs in with their email address and the code sent to it. Remove with the remove-person icon next to their name. The account holder cannot be removed.

## 5. Day to day
- **Alerts**: open alerts first; **Ack** with a note when you have handled one.
- Live tank and pump control work as for customers (see the [account holder guide](ACCOUNT_HOLDER.md#3-check-a-tank)).
- Bluetooth pump control: Nearby → Receiver → **Pump control** → START / STOP. Each command needs the internet, because the server signs it.

## 6. Weak signal at the site
- Lists keep the last data with a **No connection** note and refresh when the signal returns.
- Changes (add site, assign device, save settings) are not repeated automatically. If one fails, check the page after the signal returns, then try again.
- Bluetooth: if the link drops, tap **Reconnect**; stand close to the Receiver.

## 7. Problems
See the table in the [account holder guide](ACCOUNT_HOLDER.md#9-problems).
