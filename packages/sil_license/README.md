# sil_license

Reusable **Softland Licence Management** client for Flutter apps.

## What it provides

| API                 | Purpose                                                                              |
| ------------------- | ------------------------------------------------------------------------------------ |
| `SilLicenseConfig`  | Per-app project name, version, QA/LIVE URLs, storage key prefix                      |
| `DeviceIdService`   | Persistent Softland `DeviceIdentifier1`                                              |
| `LicenseRepository` | ProductRegistration → ProductAuthentication → DeviceRegistration → CheckDeviceStatus |
| Models              | `CustomerRegistrationForm`, `LicenseInfo`, result DTOs                               |

UI, local login credentials, and navigation stay in the host app.

## Add to a host app

```yaml
dependencies:
  sil_license:
    path: ../sil_license   # or packages/sil_license from monorepo root
```

```dart
const config = SilLicenseConfig(
  projectName: 'My Softland Product',
  appVersion: '1.0.0',
  isLive: bool.fromEnvironment('IS_LIVE'),
  storageKeyPrefix: 'my_app', // unique per app
);

final deviceId = DeviceIdService(config: config, prefs: prefs);
final repo = LicenseRepository(config: config);

final device = await deviceId.resolve();
final result = await repo.validateMobileLicense(
  customerId: 1234,
  device: device,
);
```

## Android / iOS notes

- QA host `202.88.237.210` may need network security / ATS exceptions in the **host** app.
- Use the same Android signing key for debug/release so device id stays stable.
