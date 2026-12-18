# Production guide (AQUA Staff app)

For production staff (role `production`). You give new AQUA devices their identity so dealers and customers can assign them to sites.

## 1. Sign in
The first time, enter your company's Softland **Customer ID** and tap **Validate license**. The phone must set its date and time automatically. **Account** shows how long the license is valid.

Open **AQUA Staff**, enter your work email and password, tap **Sign in**. (Until the server stops sending codes to staff, you may still be asked for the 4-digit emailed code.)

Tabs: **Register**, **Nearby**, **Account**.

## 2. Give life to a blank device
1. **Register** tab → **Give Life To Device**.
2. Choose the device type. The app lists the nearby devices of that type.
3. Choose the device and tap **Create new device**. Keep the phone close until it shows **On the device**.
4. If the device already has details, the app shows them and creates nothing. Check them. To give the device a new serial number, tap **Change details**, then **Reset and create new**. The app clears the device first, then asks for the new number and writes it. The old serial number is deleted.
5. If the device does not confirm, tap **Send again**. The serial number stays the same.
6. The app shows the details it read from the device. Tap **Print label**. If the details were changed, the label has the current and the previous ones. The first time, the **Printer** page opens: switch the printer on, tap it under **Found nearby** and enter its PIN if the phone asks. The printer icon on the **Register** tab opens the same page. If it does not print, check the printer and tap **Print label** again.

**Completed devices** on the **Register** tab lists every device set up on this phone. Choose a device type or search to shorten the list. Tap a device for its details, or to print it again. **Reset** means the serial number is not valid any more: the device was reset or its details were changed. **Replaced** means another device uses the number now. The list is on this phone only: uninstalling the app deletes it, and work done on another phone is not shown.

**Export** in **Completed devices** makes a file for Excel (CSV) of the devices shown, so search or choose a type first to export only some. Then choose where to send it, for example email or Drive. The file does not hold the secret codes.

## 3. Reset a device
Clears a device and unregisters it. This cannot be undone.
1. **Register** tab → **Reset Device**. Enter the serial number and tap **Find device**.
2. Check the details. Switch the device on and stand close to it. If several devices are listed, choose one.
3. Tap **Reset device**, then **Reset**.
4. If the device is cleared but the server did not answer, tap **Tell the server again**. Do not leave the page before that.

If the device was replaced, two devices have the same serial number. The list marks them **Old device** and **In use**. Choose **Old device** and tap **Clear old device**: it is cleared, and the serial number stays registered for the new one.

If you reset the **In use** device instead, the app clears the old one too. Both must be switched on and near the phone. If the old one is not nearby, the app says so before you confirm.

## 4. Replace a faulty device
Another device takes over the serial number and details of the faulty one.
1. **Register** tab → **Replace device**. Enter the serial number of the faulty device and tap **Find device**.
2. Choose a blank device of the same type and tap **Send details to device**.
3. If the server did not answer, tap **Tell the server again**.
4. Tap **Print label**.
5. Clear the faulty device: see section 3.

Reset and Replace work with demo data only for now.

## 5. Nearby
**Nearby** → **Scan** lists AQUA transmitters and Receivers around you. Use it to check that a device is powered and advertising. Receivers are listed only: production cannot open them or control pumps.

## 6. Problems

| Message                                        | What to do                                                                                         |
| ---------------------------------------------- | -------------------------------------------------------------------------------------------------- |
| No device named … found                        | Switch the device on, stand close to it and tap **Scan again**                                     |
| This device was replaced                       | Its serial number belongs to another device now. Clear it with **Reset Device**, then give it life |
| This device already has serial number …        | Replace needs a blank device. Choose another one, or reset this one first                          |
| This device has serial number …, not …         | Nothing was cleared. Choose the right device                                                       |
| The device did not confirm                     | Stand closer and tap **Send again**; the serial number stays the same                              |
| No UID left for this device class.             | Tell the server team                                                                               |
| Could not allocate a device number, try again. | Tap **Create new device** again                                                                    |
| The server may still have created a number     | The answer was lost. Trying again creates another number                                           |
