// Server answers for A-4 (can_recreate / recreate_problem) and A-5 (warningText).
import 'package:aqua_communica/ble/device_activation.dart';
import 'package:aqua_communica/data/models.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('A-4 recreate refusal', () {
    test('a device that may get a new number has no refusal', () {
      const d = RegisteredDevice(null, canRecreate: true);
      expect(d.recreateRefusal, isNull);
    });

    test(
      'a device on a site is refused with the customer or dealer reason',
      () {
        const d = RegisteredDevice(
          null,
          canRecreate: false,
          recreateProblem: 'device_assigned',
        );
        expect(d.recreateRefusal, contains('customer or dealer'));
      },
    );

    test('a device on a tank is refused with the tank reason', () {
      const d = RegisteredDevice(
        null,
        canRecreate: false,
        recreateProblem: 'device_on_tank',
      );
      expect(d.recreateRefusal, contains('tank'));
    });

    test('an unknown reason still refuses', () {
      const d = RegisteredDevice(null, canRecreate: false);
      expect(
        d.recreateRefusal,
        'The server will not give this device a new number.',
      );
    });
  });

  group('A-5 device warning', () {
    test('warningText is read from the device info', () {
      final i = DeviceInfo.fromJson({
        'uid': '10000001',
        'cls': 'GW',
        'online': true,
        'warningText': 'The clock is not set. Readings cannot be used.',
      });
      expect(i.warningText, 'The clock is not set. Readings cannot be used.');
    });

    test('no warning when the server sends null', () {
      final i = DeviceInfo.fromJson({
        'uid': '10000001',
        'cls': 'GW',
        'online': true,
        'warningText': null,
      });
      expect(i.warningText, isNull);
    });
  });
}
