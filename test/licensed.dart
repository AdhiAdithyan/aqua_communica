import 'package:aqua_communica/data/license.dart';
import 'package:sil_license/sil_license.dart';

/// A staff phone whose license is already validated.
final licensed = [
  licenseStoreProvider.overrideWithValue(
    MemoryLicenseStore(
      const LicenseInfo(customerId: 1234, licenseActiveTo: '2099-12-31'),
    ),
  ),
  autoTimeProvider.overrideWithValue(() async => true),
  // The footer's device ID would wait on platform timers in tests.
  licenseDeviceIdProvider.overrideWith((ref) async => 'TEST-DEVICE-ID'),
];
