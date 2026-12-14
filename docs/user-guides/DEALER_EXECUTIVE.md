# Dealer and executive guide (AQUA Staff app)

For dealers and company executives (roles `dealer`, `executive`). You set up and look after the customers allocated to you: their sites, devices, pump and alarm settings, Receiver pump mode and family members.

## 1. Sign in
1. Open **AQUA Staff** (not AQUA COMMUNICA).
2. Enter your work email and password and tap **Sign in**. Staff need no code. (Until the server stops sending codes to staff, you may still be asked for the emailed code.)

A customer account is turned away with "This is a customer account. Please use the AQUA COMMUNICA app."

## 2. The tabs

| Tab | What it is for |
|---|---|
| My customers | Customers allocated to you; search; set-up |
| Alerts | Alerts of all your customers, with the customer name |
| Nearby | Bluetooth: transmitters and Receivers near you |
| Account | Profile, role and Log out |

## 3. Find a customer
- **My customers** lists everyone allocated to you, with sites and device count. **Set-up pending** marks customers with an unfinished site.
- Search by name, email, phone or place.
- No customers? Ask your administrator to allocate them.

## 4. Set up a customer at their place

### 4.1 Add the site
Customer → **Add site** → tank or site name, place (optional) → **Save**.

### 4.2 Assign the devices
Open the site → **Assign device** → type and serial number (as registered by production) → **Assign**. Assign a Transmitter, a Gateway and a Receiver; the site then shows **Devices complete**.

- *Not registered*: production has not registered that serial.
- *On another site*: the device is in use elsewhere; remove it there first.

### 4.3 Pump and alarm settings
On the site page, set:
- **Pump run limit**, 5–120 min;
- **Low-water alert**, Off / 25 % / 50 %;
- **Offline alert after**, 10–120 min.

Then tap **Save settings**.

### 4.4 Receiver pump mode
Stand next to the Receiver:
1. **Find receiver nearby** (or Nearby → Scan) → tap the Receiver → **Receiver settings**.
2. The values shown are defaults, not what is on the Receiver: match the customer's starter wiring.
3. Set start hold, stop-until-start and starter pulse (1–10 s) → **Send to receiver** → confirm.
4. Wait for "Saved on the receiver…". The Receiver reads the values back; a mismatch is reported.

### 4.5 Check it works
**Open live tank**: the level should show within a few minutes. Try **Start pump** and **Stop pump** with the customer.

### 4.6 Family members
Customer page → **Add family member** → first name, last name (optional), email → **Save**. The person gets an email to set a password. Remove with the bin icon. The account holder cannot be removed.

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
