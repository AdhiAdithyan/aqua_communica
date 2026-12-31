# AQUA Staff: staff guide

This guide is for staff who use the **AQUA Staff** app (the `staff` flavor). It covers the roles dealer, dealer_executive, executive and production.

Button and label text below is the text shown on screen. Screen names come from the files in `lib/features/`.

## 1. Roles

| Role | What it is for | Tabs |
|---|---|---|
| dealer | Looks after the customers allocated to the dealer. | **Customers**, **Alerts**, **Nearby**, **Account** |
| dealer_executive | Same tabs and rights as a dealer, for the dealer's customers in their district. | **Customers**, **Alerts**, **Nearby**, **Account** |
| executive | Looks after allocated customers. | **Customers**, **Alerts**, **Nearby**, **Account** |
| production | Registers devices at the factory. | **Register**, **Nearby**, **Account** |

Source: `lib/features/home/home_shell.dart` (tab list) and `lib/data/models.dart` (role rights: `canManageCustomers`, `canRegisterDevices`, `canControlPumps`, `canEditSites`, `canManageFamily`).

Production has no **Alerts** tab. Production users see Receivers in **Nearby**, and the app does not open Receiver controls for them (`lib/features/ble/nearby_screen.dart`).

Staff do not sign in with an emailed code. Account holders (customers) cannot use this app.

## 2. License check (before sign-in)

Source: `lib/features/license/`, `lib/data/license.dart`.

The staff app checks a Softland license before the sign-in screen. The license is checked when the app starts, when it comes back to the front, and once each new day.

### 2.1 Validate with a Customer ID

1. Open the app. The **License** screen opens with two tabs: **Customer ID** and **Register**.
2. On the **Customer ID** tab, enter the **Customer ID** (1 to 9 digits).
3. Tap **Validate license**. The button shows **Validating…** while it works.
4. When the license is valid, the app shows "The license is valid." and continues to the sign-in screen.

If the check fails, the app shows "The license could not be checked. Please try again."

### 2.2 Register the company

Use this only if the company has no Customer ID yet. Open the **Register** tab and fill in:

- **Company name**
- **Contact person**
- **Email**
- **Contact phone**
- **Address 1**, **Address 2** (Address 2 is optional)
- **City**
- **State**
- **Pincode** (6 digits)
- **GST number** (15 letters and digits)

Tap **Register** (the button shows **Registering…**). The form says that these details go to Softland to create the license. When the company is registered, the app says "Company registered. Your Customer ID is ...". Use that Customer ID on the **Customer ID** tab.

If the registration fails, the app shows "The registration failed. Please try again."

### 2.3 License card

The **Account** tab shows a license card with these items: **License**, **Customer ID**, **Company**, **Valid until** and a status such as **Active**. It also shows **Ends today** on the last day. Tap **Check license** to check again.

## 3. Sign in

1. On the sign-in screen, enter the **Email address**.
2. Enter the **Password**. Tap the eye icon (tooltip **Show password** or **Hide password**) to show or hide it.
3. Tap **Sign in**.

There is no code step for staff. If the server ever asks for a code, the app shows the code screen.

The demo build (`USE_FAKE_AUTH=true`) accepts any password. Demo emails are `production@`, `dealer@` and `executive@`.

## 4. Customers tab (dealer, dealer_executive, executive)

Screen: `lib/features/customers/customers_screen.dart`.

1. Tap **Customers**. The screen title is **My customers**.
2. The list shows the customers allocated to you under **Allocated to you**.
3. Use the search box (hint "Search name, email, phone or place") to filter the list. If nothing matches, the screen says "No customer matches."
4. Each customer shows a status:
   - **Ready**: set up and complete.
   - **Set-up pending**: some devices or details are missing.
5. If no customer is allocated, the screen says "No customers are allocated to you yet. Ask your administrator to allocate them."

### 4.1 Customer detail

Screen: `lib/features/customers/customer_detail_screen.dart`. Tap a customer card to open it.

The customer screen shows:

- **Account holder**: the contact details of the customer.
- **Sites**: each site is a card. Tap a card to open the site (section 4.2).
- **Add site** (button): dialog with **Tank or site name** and **Place (optional)**. Tap **Add**.
- **App users** and **Add family member** (button): dialog with **First name**, **Last name (optional)** and **Email address**. Tap **Add**. The app says the username and password are sent to that email address.
- Remove a family member with the remove icon on the person's row (tooltip "Remove" and the name). Confirm in the dialog **Remove family member?** with **Remove**.

Staff cannot transfer ownership. **Transfer ownership** is for the account holder only.

### 4.2 Site configuration

Screen: `lib/features/customers/site_config_screen.dart`. The title is **Site details**.

1. To rename the site, tap **Edit site**. Enter the **Tank or site name** and optional **Place (optional)**. Tap **Save**.
2. **Devices** section: the devices of the site. For each device the screen shows its type and serial number.
   - **Assign device**: enter the **Serial number** printed on the device, choose the **Device type**, then tap **Assign**. The app checks the device with the server first ("Checking the device with the server"). If there is no device type to choose, the app says "No device types are available to choose from. Try again later."
   - **Replace**: enter the **New serial number** for the new device. The app asks **Release the old device?** before it releases the old one. Tap **Release** to confirm, or **Cancel**.
   - **Find receiver nearby**: looks for a Receiver over Bluetooth and records it as mapped ("Device mapped successfully.").
3. **Pump & alarm settings** section:
   - **Low-water alert**
   - **Offline alert after**
   - **Pump run limit**: "The Receiver stops the pump after this long."
   - Tap **Save settings**. If the save cannot be confirmed, the list is refreshed and you are asked to check it before saving again.
4. **Open live tank**: opens the tank screen with the pump controls.

Tanks can share a Gateway or a repeater. Each tank needs its own Transmitter.

### 4.3 Receiver settings and Wi-Fi (Bluetooth)

Receiver settings are changed over Bluetooth, from the **Nearby** tab (section 6). Only dealer, dealer_executive and executive see these options (`canEditSites`).

- **Receiver settings** (`lib/features/customers/receiver_config_screen.dart`): shows the values read from the Receiver and lets you set **Start-hold**, **Stop-until-start**, **Starter pulse** and **Pump mode**. The **Pump run limit** comes from the site settings. Tap **Send to receiver**, confirm in **Send to receiver?** with **Send**. The app says "Stay next to the receiver until the result shows." After saving, the Receiver reads the values back. A restart is needed for the change to take effect: tap **Restart receiver now** and confirm.
- **Receiver Wi-Fi** (`lib/features/customers/receiver_wifi_screen.dart`, title **Receiver Wi-Fi**): fields **Network name**, **Password** (with **Show password** and **Hide password**), **Gateway address**, **Subnet mask**, **Port** (1024 to 65535) and the Receiver address. Tap **Send Wi-Fi settings**, then **Send** in the dialog **Send Wi-Fi settings?**. The password is sent once and is not stored.

Bluetooth control needs an internet connection, because the server signs each change. If the Receiver is not the one registered at the site, the screen says so and does not send.

## 5. Alerts tab

Screen: `lib/features/alerts/alerts_screen.dart`. Shown to dealer, dealer_executive and executive.

1. Tap **Alerts**. Active alerts are listed first.
2. Alert types: **Low water**, **Low battery**, **Sensor fault**, **No data from transmitter**.
3. To acknowledge, tap an alert, optionally type a **Note (optional)**, and tap **Acknowledge**. Tap **Cancel** to close without acknowledging.
4. If there are no alerts, the screen says "No alerts."

## 6. Nearby tab (Bluetooth)

Screen: `lib/features/ble/nearby_screen.dart`.

1. Turn on Bluetooth and allow the app to use it.
2. Stand near the tank or the Receiver and tap **Scan**. The list shows **Found** devices. While searching it shows "Looking for AQUA devices…".
3. Tap a Receiver. Staff see a menu with:
   - **Pump control** ("Start or stop the pump"): opens the control screen with **START** and **STOP**.
   - **Receiver settings** ("Start-hold, stop-until-start, starter pulse"): section 4.3.
   - **Receiver Wi-Fi** ("Network name, password and addresses"): section 4.3.
4. Production users see Receivers in this list. The app does not open them for production.

If Bluetooth is off, the screen says "Turn Bluetooth on and try again." If the permission is refused, it says "Bluetooth permission refused".

## 7. Production: Register tab

Screen: `lib/features/devices/register_device_screen.dart`. Shown to the production role.

The screen title is **Register device**. Under the heading **Add AQUA products** it offers:

- **Give Life To Device** (button): registers a new device. See section 7.1.
- **Reset Device** and **Replace device**: service actions. See sections 7.2 and 7.3.
- **Completed devices** (button): the devices set up on this phone (`lib/features/devices/given_devices_screen.dart`). The filter **All** and a search field "Search serial number, UID or Bluetooth name" help find one.
- **Printer** (icon in the app bar, tooltip **Printer**): shows only on Android (`lib/features/devices/printer_screen.dart`). Use it to search for a paired 58 mm printer, tap **Pair**, or **Use** a paired printer.

### 7.1 Give Life To Device

Screen: `lib/features/devices/give_life_screen.dart`. The app bar title is **Give Life To Device**.

1. Choose the device type. To change it later, tap **Change type**.
2. Switch on the blank device and keep the phone close to it. The app scans for it over Bluetooth. If nothing is found, tap **Scan again**.
3. The app reads the device ("Reading the device…"), then creates the device record on the server with **Create new device**.
4. The app writes the identity to the device ("Sending to the device…") and reads it back.
5. The screen shows the result. Tap **Next device** for the next device.

Each create uses up a number on the server. Do not repeat a create for the same device. If the device already holds details, the app asks **Reset the current details?** and offers **Keep** or **Reset and create new**.

If the server did not receive the report, the app keeps it on the phone. Tap **Send report again** to send it again.

Bluetooth configuration is on by default. The build setting `BLE_CONFIG=false` turns it off (`lib/core/config.dart`). With it off, the screen stops at the scan.

Leaving the screen before the result is saved asks **Leave without sending?** with **Leave** or **Stay**.

### 7.2 Reset Device

Screen: `lib/features/devices/device_service_screen.dart`. Choose **Reset Device** on the Register tab.

1. Tap **Find device** and choose the device found over Bluetooth. Tap **Scan again** to search again.
2. Enter the serial number if asked. A serial number has 16 characters: the year and month (YYYYMM) and the rest.
3. Confirm **Reset this device?** with **Reset**.
4. The app clears the device over Bluetooth ("Clearing the device…") and then tells the server.
5. The result screen offers **Next device**. If the device is dead or lost, choose **The device is dead or lost**.

The Bluetooth steps of this flow are demo only in the current build. The server routes exist, but the app has not been verified against them.

### 7.3 Replace device

Screen: same as Reset Device, opened with **Replace device**.

1. Find the old device with **Find device**.
2. Write the identity of the old device to the new blank device with **Send details to device**.
3. The app then sends the new device's Bluetooth address to the server. If the old device is still working, choose **Clear old device** and then **Cleared** in **What happened to the old device?**. If the old device is dead or lost, choose **Dead or lost**.
4. Use **Re-issue in Give Life** if the new device must get its own number.

Notes:

- The replacement moves the owner and tanks to the new device on the server.
- A device that has been replaced shows the note "This device was replaced." in **Completed devices**.

## 8. Account tab

Screen: `lib/features/account/account_screen.dart`.

The Account tab shows **Profile and session** (your name, email and role label, such as **Dealer**, **Dealer executive**, **Company executive** or **Production**), the **Server** in use, and the license card (section 2.3).

To sign out, tap **Log out**. The dialog **Log out?** asks for confirmation. Tap **Cancel** to stay, or **Log out** to sign out.

## 9. Common messages

- "Something went wrong. Please try again." Tap **Try again** where it appears.
- "The list could not be exported." or "The saved devices could not be read." Tap **Try again** on the **Completed devices** screen.
- "Could not confirm the save. The list is refreshed; check it before saving again." Check the value on screen before you save again.
- "No connection · last update shown" on a tank: the data is old. Check the network before you act.
