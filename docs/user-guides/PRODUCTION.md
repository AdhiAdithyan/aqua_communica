# Production guide (AQUA Staff app)

For production staff (role `production`). You register new AQUA devices so dealers and customers can assign them to sites.

## 1. Sign in
The first time, enter your company's Softland **Customer ID** and tap **Validate license**. The phone must set its date and time automatically. **Account** shows how long the license is valid.

Open **AQUA Staff**, enter your work email and password, tap **Sign in**. (Until the server stops sending codes to staff, you may still be asked for the 4-digit emailed code.)

Tabs: **Register**, **Nearby**, **Account**.

## 2. Register one device
1. **Register** tab.
2. Choose the **Product role**: Transmitter, Gateway, Receiver, Repeater FR#1, Repeater FR#2 or Pump ctrl.
3. Enter the **Serial number** and the **Secret code** (up to 10 characters) from the carton label.
4. Enter the **Device UUID** as 8-4-4-4-12 hex digits.
5. Enter the **Device UID**: the 8 hex digit ID the device uses on the air, for example `10000003`. Without it the device cannot be added to a site.
6. Tap **Register**.

The device appears under **Registered this session**, and a message "Registered <serial>" shows. The form clears for the next one. If the server refuses, a field message (for example "Device with this serial number already exists.") shows under that field; any other message shows in a red box above **Register**.

## 3. Register many devices from a sheet
1. **Register** tab → the import icon at the top right (tooltip "Import CSV / Excel"). It opens the **Import devices** screen.
2. Prepare a CSV or Excel (.xlsx) sheet. First row:

   ```
   serial_number, secret_code, device_type, uuid, device_uid
   ```
   - `device_type`: `transmitter`, `repeater_l1`, `repeater_l2`, `gateway`, `receiver`, `pump_controller`.
   - `uuid`: 8-4-4-4-12 hex digits.
   - `device_uid`: the 8 hex digit ID the device uses on the air.
   - Every column is required.
3. Tap **Choose .csv or .xlsx file** and pick the sheet.
4. Check the rows. Rows with an error show why and are not sent.
5. Tap **Register N devices**. Each row shows "Registered · id …" or the server's message.

**Excel tip:** format the `serial_number`, `secret_code` and `device_uid` columns as Text. A cell Excel stores as a number is flagged and not registered, because the value may already have changed (a lost leading zero, or `1000E004` read as a number).

## 4. Nearby
**Nearby** → **Scan** lists AQUA transmitters and Receivers around you. Use it to check that a device is powered and advertising. Receivers are listed only: production cannot open them or control pumps.

## 5. Problems

| Message | What to do |
|---|---|
| Device with this serial number already exists. | Already registered; skip it |
| Device with this UID already exists. | Another device has this UID; check the device |
| A field message under Secret code | Check the code on the label (up to 10 characters) |
| No connection / did not answer in time | Move to better signal and press Register again |
| Number cell flagged in a sheet | Format the column as Text, retype the values, import again |
