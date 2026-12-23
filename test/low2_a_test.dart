import 'package:aqua_communica/core/config.dart';
import 'package:aqua_communica/data/license.dart';
import 'package:aqua_communica/data/providers.dart';
import 'package:aqua_communica/features/common/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sil_license/sil_license.dart';

class _Gateway implements LicenseGateway {
  @override
  Future<LicenseValidationResult> validate(int customerId) async =>
      const LicenseValidationResult(
        valid: true,
        authStatus: 'approve',
        deviceStatus: 1,
        licenseActiveTo: '2027-12-16',
      );

  @override
  Future<CustomerRegistrationResult> register(
    CustomerRegistrationForm form,
  ) async => throw UnimplementedError();
}

/// Secure storage that refuses every write.
class _FailingStore extends MemoryLicenseStore {
  _FailingStore(super.info);

  @override
  Future<void> save(LicenseInfo info) async => throw StateError('locked');
}

void main() {
  test('the date is read as written, whatever the time zone', () {
    expect(
      parseLicenseDate('2026-12-31T00:00:00+05:30'),
      DateTime(2026, 12, 31),
    );
    expect(
      parseLicenseDate('2026-12-31T23:59:59-08:00'),
      DateTime(2026, 12, 31),
    );
    expect(parseLicenseDate('2026-09-30 00:00:00'), DateTime(2026, 9, 30));
    expect(parseLicenseDate(' 2026-09-30 '), DateTime(2026, 9, 30));
    expect(
      licenseDaysLeft(
        DateTime(2026, 12, 31, 10),
        parseLicenseDate('2026-12-31T00:00:00+05:30')!,
      ),
      0,
    );
  });

  test('an unreadable or impossible date is null', () {
    expect(parseLicenseDate(null), isNull);
    expect(parseLicenseDate('soon'), isNull);
    expect(parseLicenseDate('2026-02-31'), isNull);
  });

  test('a time ahead of the phone clock reads as just now', () {
    expect(ago(DateTime.now().add(const Duration(seconds: 42))), 'just now');
  });

  test('a license that cannot be saved does not unlock the app', () async {
    final c = ProviderContainer(
      overrides: [
        flavorProvider.overrideWithValue(AppFlavor.staff),
        licenseGatewayProvider.overrideWithValue(_Gateway()),
        licenseStoreProvider.overrideWithValue(
          _FailingStore(
            LicenseInfo(customerId: 1234, licenseActiveTo: '2026-12-01'),
          ),
        ),
        licenseClockProvider.overrideWithValue(
          () => DateTime(2026, 12, 16, 12),
        ),
        autoTimeProvider.overrideWithValue(() async => true),
      ],
    );
    addTearDown(c.dispose);
    await c.read(licenseProvider.notifier).check();
    final s = c.read(licenseProvider);
    expect(s, isA<LicenseRequired>());
    expect((s as LicenseRequired).message, contains('could not be saved'));
  });
}
