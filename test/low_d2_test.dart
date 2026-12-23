import 'dart:async';

import 'package:aqua_communica/ble/device_mapping.dart';
import 'package:aqua_communica/core/api_error.dart';
import 'package:aqua_communica/data/customers.dart';
import 'package:flutter_test/flutter_test.dart';

/// A link whose write answers only when the test says so.
class _SlowLink implements DeviceLink {
  final calls = <FreeDevice>[];
  Completer<void> answer = Completer<void>();
  Object? fail;

  @override
  bool get simulated => false;

  @override
  Future<void> sendDetails(FreeDevice d) {
    calls.add(d);
    if (fail != null) return Future<void>.error(fail!);
    return answer.future;
  }
}

void main() {
  group('DeviceMapping timeout', () {
    late _SlowLink link;
    late DeviceMapping mapping;
    late int saves;

    setUp(() {
      link = _SlowLink();
      saves = 0;
      mapping = DeviceMapping(
        FakeStaffApi(delay: Duration.zero),
        link,
        deviceTimeout: const Duration(milliseconds: 20),
      );
    });

    Future<void> run() => mapping.run(
      serial: 'sn-tx-9',
      type: 'transmitter',
      onStep: (_) {},
      save: (_) async => saves++,
      isSaved: (_) async => false,
    );

    test(
      'a retry waits for the timed-out write instead of sending again',
      () async {
        await expectLater(run(), throwsA(isA<MappingException>()));
        expect(link.calls, hasLength(1));

        // The device confirms late; the retry must not write a second time.
        final retry = run();
        link.answer.complete();
        await retry;
        expect(link.calls, hasLength(1));
        expect(saves, 1);
      },
    );

    test('a write that failed is sent again on the next try', () async {
      link.fail = const MappingException('No answer.');
      await expectLater(run(), throwsA(isA<MappingException>()));

      link.fail = null;
      link.answer.complete();
      await run();
      expect(link.calls, hasLength(2));
      expect(saves, 1);
    });
  });

  group('FreeDevice.fromJson', () {
    test('a serial number that is missing is an error, not "null"', () {
      expect(
        () => FreeDevice.fromJson({'encrypted_uuid': 'abc'}),
        throwsA(isA<ApiError>()),
      );
    });

    test('a complete answer is read as before', () {
      final d = FreeDevice.fromJson({
        'serial_number': 'SN-1',
        'encrypted_uuid': 'abc',
      });
      expect(d.serialNumber, 'SN-1');
      expect(d.encryptedUuid, 'abc');
    });
  });
}
