# AQUA COMMUNICA: account holder guide

This guide is for customers who use the **AQUA COMMUNICA** app (the `customer` flavor). It covers the parent_user role (the account holder) and, where it differs, the child_user role (a family member).

Button and label text below is the text shown on screen. Screen names come from the files in `lib/features/`.

## 1. Roles in this app

- **Account holder (parent_user)**: has all the tabs listed in section 3. Can edit sites, devices and settings, add and remove family members, and transfer ownership.
- **Family member (child_user)**: sees the **Home** tab only. Can start and stop the pump. Cannot change devices, settings or family members.

## 2. Create an account and sign in

### 2.1 Create an account

1. On the sign-in screen (`lib/features/auth/login_screen.dart`), tap **New customer? Create account**.
2. On the **Create account** screen (`lib/features/auth/register_screen.dart`), fill in the fields:
   - **First name**
   - **Last name**
   - **Email address**
   - **Phone number**
   - **Address**
   - **District**
   - **State**
   - **Pincode** (6 digits)
   - **GST number (optional)** (15 letters and digits, if you have one)
   - **Password**
   - **Confirm password**
3. Tap **Create account**.

All fields are required except the GST number. A field with a problem shows a message under it, for example "Enter a valid email address." or "The passwords do not match."

### 2.2 Sign in with the emailed code

1. On the sign-in screen, enter your **Email address**.
2. Tap **Continue & send OTP**.
3. On the **Verify login** screen (`lib/features/auth/otp_screen.dart`), enter the code from the email in the **Single-use code** field.
4. Tap **Verify**.

If the code does not arrive or has expired, tap **Send a new code**. The app confirms with "A new code was sent to your email."

Notes:

- The code is single-use.
- If the account is already signed in on another phone, the app asks "Already logged in". Tap **Log in here** to end the other session, or **Cancel** to stay signed out.
- Not in code: the exact text of the password step for customers. The sign-in screen for customers shows no password field, while the create-account screen says "You will sign in with this email and password." Check this with the product owner before publishing the guide.
- The demo build (`USE_FAKE_AUTH=true`) accepts any password and uses the code `1234`. The demo is for testing only.

## 3. Tabs

Which tabs you see depends on your role (`lib/features/home/home_shell.dart`):

| Role | Tabs |
|---|---|
| Account holder (parent_user) | **Tanks**, **Home**, **Alerts**, **Nearby**, **Account** |
| Family member (child_user) | **Home** only |

## 4. Tanks tab

Screen: `lib/features/sites/sites_screen.dart`, with the tank screen in `lib/features/tank/tank_detail_screen.dart`.

1. Tap **Tanks**. The screen title is **Your tanks**.
2. Each card shows one tank with its level, inflow and pump state. The labels that can appear on a card include **Pump ON**, **No Transmitter** and **Stale**.
3. If there is no data, the screen shows "No tanks yet. Ask your installer to add your devices."
4. The level updates about every 30 seconds. If the connection drops, the last data stays on screen with the note "No connection · last update shown".
5. Tap a card to open the tank. The tank screen shows these sections:
   - **Level data**: the reported water level, the state and the inflow.
   - **Level history**: the level over time.
   - **Device health**: the **Connection** and **Transmitter battery** status.
   - **Pump controller**: the pump state and the last command.

### 4.1 Start and stop the pump over the internet

1. On the tank screen, in the **Pump controller** section, tap **Start pump** or **Stop pump**.
2. The state shows **Sending** while the command is on its way. The app keeps checking until the command is done or the deadline passes. It does not fail a command only because one status check did not answer.
3. The state then shows the result, for example **RUNNING**, **IDLE** or **STOPPING (stop hold)**.

Pump control over the internet needs a connection, because the server signs each command.

## 5. Alerts tab

Screen: `lib/features/alerts/alerts_screen.dart`.

1. Tap **Alerts**. The list shows active alerts first.
2. Alert types shown on screen:
   - **Low water**
   - **Low battery**
   - **Sensor fault**
   - **No data from transmitter**
3. To acknowledge an alert, tap it, optionally type a **Note (optional)**, and tap **Acknowledge**. Tap **Cancel** to close without acknowledging.
4. If there are no alerts, the screen shows "No alerts."

## 6. Home tab (my home)

Screen: `lib/features/customers/my_home_screen.dart`, which shows the customer detail screen in `lib/features/customers/customer_detail_screen.dart`. The title is **My home**.

The Home tab has these parts:

- **Account holder** and contact details of the account.
- **Sites**: each site is a card. Tap a card to open the site.
- **Add site** (button): opens a dialog with the fields **Tank or site name** and **Place (optional)**. Tap **Add**.
- **Add family member** (button), in the family section.
- **Ownership** and **Transfer ownership** (button). See section 6.4.
- **Log out** (icon at the top of the screen, tooltip **Log out**). See section 9.

A family member (child_user) sees the same Home tab without the change buttons. From the Home tab, the family member taps **Open live tank** to open the pump control (section 4.1).

### 6.1 Sites, tanks and devices

Screen: `lib/features/customers/site_config_screen.dart`.

1. On the Home tab, tap a site card. The site screen shows **Site details**.
2. To rename or edit the site, tap **Edit site**, change the fields and tap **Save**.
3. To add a tank to a site, use **Add tank** on the site. The tank fields are **Tank type**, **Number of sensors**, **Capacity**, and the optional fields **Tank height (optional)**, **Width (optional)**, **Diameter (optional)**, **Tank shape (optional)** and **Tank material (optional)** (`lib/features/customers/tank_fields.dart`).
4. The **Devices** section lists the devices of the site. Each device can be:
   - Assigned with **Assign device**. The app asks for the serial number printed on the device.
   - Replaced with **Replace**. The app asks for the new serial number and then the old device is released.
   - Released with **Release**. The app asks "Release the old device?" before it changes the record.
5. Use **Find receiver nearby** to look for a Receiver over Bluetooth. A message says "Checking the device with the server" while the app checks the device.

Only the account holder can change devices and settings. Family members can see them.

### 6.2 Pump and alarm settings

On the site screen, the section **Pump & alarm settings** holds:

- **Low-water alert**
- **Offline alert after**
- **Pump run limit**. The Receiver stops the pump after this long.

Tap **Save settings** to store the changes. If the save cannot be confirmed, the list is refreshed and the message asks you to check it before saving again.

To change the Receiver's own pump settings (start-hold, stop-until-start, starter pulse), use Bluetooth from the **Nearby** tab (section 7.2).

### 6.3 Family members

Screen: `lib/features/customers/customer_detail_screen.dart`.

To add a family member:

1. On the Home tab, tap **Add family member**.
2. Fill in **First name**, **Last name (optional)** and **Email address**. A message says that the username and password are sent to that email address.
3. Tap **Add**.

To remove a family member:

1. In the **App users** list on the Home tab, tap the remove icon on the row of that person. The icon has the tooltip "Remove" followed by the name.
2. In the dialog **Remove family member?**, tap **Remove**. Tap **Cancel** to keep the person.

### 6.4 Transfer ownership

Only the account holder sees **Transfer ownership**, and only when the account has at least one site (`lib/data/models.dart`, `canTransferOwnership`). The process has two steps.

**Step 1: enter the new owner**

1. On the Home tab, under **Ownership**, tap **Transfer ownership**.
2. The **Transfer ownership** screen (the registration form in `lib/features/auth/register_screen.dart`) asks for the new owner's details. The fields are the same as in section 2.1.
3. Tap **Continue**.
4. The dialog **Transfer ownership?** shows the sites and the new owner's details. Read it carefully. It says that nothing moves until the code is entered. Tap **Cancel** to stop, or **Send code** to continue.

**Step 2: confirm with the 6-digit code**

1. The **Confirm transfer** screen (`lib/features/auth/transfer_code_screen.dart`) opens. It says that a 6-digit code was sent to your email.
2. Enter the code in the **Code** field. The code must be exactly 6 digits.
3. Tap **Transfer ownership**.
4. If the code did not arrive or has expired, tap **Send a new code**.

When the transfer is done, the dialog **Ownership transferred** appears. After the transfer, you and your family members no longer see or control the sites.

## 7. Nearby tab (Bluetooth)

Screen: `lib/features/ble/nearby_screen.dart`. Control screen: `lib/features/ble/rx_control_screen.dart`.

### 7.1 Find devices

1. Turn on Bluetooth on the phone and allow the app to use Bluetooth when it asks.
2. Stand near the tank or the Receiver and tap **Scan**.
3. The list shows **Found** devices. If none are found, the screen says "Looking for AQUA devices…" while it searches.

If the app says "Bluetooth permission refused" or "Bluetooth is not available on this device.", change the permission in the phone settings or use another phone.

### 7.2 Control the pump over Bluetooth

1. Tap the Receiver in the list.
2. Tap **Pump control** ("Start or stop the pump").
3. On the control screen, tap **START** or **STOP**. The state shows **IDLE**, **RUNNING** or **STOPPING (stop hold)**.
4. If the link drops, tap **Reconnect**.

Bluetooth control still needs an internet connection: the server signs each command. The screen says "Bluetooth control needs an internet connection: the server signs each command." If the Receiver is not the one registered at the site, the screen says so and does not send.

Family members see the same list and can start and stop the pump.

### 7.3 Receiver settings (account holder only)

For the account holder, the Receiver's menu in the Nearby tab also shows **Receiver settings** and **Receiver Wi-Fi**. The Receiver settings are described in the staff guide, in the section on Receiver settings. Family members do not see these two options.

## 8. Account tab

Screen: `lib/features/account/account_screen.dart`.

The Account tab shows:

- **Profile and session**: your name, email and role (the role label is **Customer** for the account holder and **Customer (family member)** for a family member).
- **Server**: the server the app uses.
- A license card (`lib/features/license/license_card.dart`). The license check belongs to the staff app; `lib/data/license.dart` says the customer app has none.

Demo builds also show the note "Tanks, alerts, history and pump use demo data until the server endpoints are ready."

## 9. Log out

There are two places to log out:

- **Account** tab: tap **Log out**. The dialog **Log out?** asks for confirmation. Tap **Cancel** to stay, or **Log out** to sign out.
- **Home** tab: tap the icon with the tooltip **Log out** at the top of the screen. The same dialog appears.

After you log out, sign in again with the steps in section 2.2.

## 10. Help

- If a screen shows an error, tap **Try again** where it appears. Tanks and alerts keep the last data and show "No connection" until the next update works.
- If the sign-in code does not arrive, tap **Send a new code** on the **Verify login** screen.
- If you cannot see a tab you expect, check your role on the **Account** tab. Family members see the Home tab only.
