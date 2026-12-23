import 'package:aqua_communica/ble/device_activation.dart';
import 'package:aqua_communica/core/api_error.dart';
import 'package:aqua_communica/data/aqua_api.dart';
import 'package:aqua_communica/data/customers.dart';
import 'package:aqua_communica/data/fake_aqua_api.dart';
import 'package:aqua_communica/data/given_devices.dart';
import 'package:aqua_communica/data/label_printer.dart';
import 'package:aqua_communica/data/models.dart';
import 'package:aqua_communica/data/pump_controller.dart';
import 'package:aqua_communica/data/providers.dart';
import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

/// The first POST loses its reply (as if the server accepted it), later
/// POSTs are answered. Records every Idempotency-Key sent.
class _LostReplyApi extends FakeAquaApi {
  final keys = <String>[];
  var _lose = true;

  @override
  Future<String> sendCommand(
    String rxUid,
    String cmd, {
    required String idempotencyKey,
  }) async {
    keys.add(idempotencyKey);
    if (_lose) {
      _lose = false;
      throw ApiError('No connection to the server.', offline: true);
    }
    return 'C1';
  }

  @override
  Future<CommandStatus> command(String cmdId) async =>
      CommandStatus(cmdId: cmdId, state: CommandState.done, res: 0, leftS: 600);
}

final _asParent = currentUserProvider.overrideWithValue(
  AppUser(
    id: 1,
    email: 'x@example.in',
    firstName: 'X',
    lastName: 'Y',
    role: UserRole.parentUser,
  ),
);

Map<String, dynamic> _site(String id) => {
  'siteId': id,
  'name': id,
  'settings': {'pumpMaxRunMin': 30, 'lowAlarmPct': 25, 'offlineAlertMin': 15},
};

CreatedDevice _device(String serial) => CreatedDevice(
  id: 42,
  deviceType: 'receiver',
  serialNumber: serial,
  uid: '50000001',
  secretCode:
      '0123456789ABCDEF0123456789ABCDEF0123456789ABCDEF0123456789ABCDEF',
  bluetoothName: 'SILRX0001',
);

void main() {
  group('fromHex', () {
    test('reads even-length hex and rejects signs and odd lengths', () {
      expect(fromHex('00ff7F'), [0x00, 0xff, 0x7f]);
      expect(() => fromHex('-1'), throwsFormatException);
      expect(() => fromHex('abc'), throwsFormatException);
      expect(() => fromHex('a' * 65), throwsFormatException);
      expect(() => fromHex('zz'), throwsFormatException);
    });
  });

  test(
    'a manual retry of a command whose reply was lost reuses its key',
    () async {
      final api = _LostReplyApi();
      final c = ProviderContainer(
        overrides: [aquaApiProvider.overrideWithValue(api), _asParent],
      );
      addTearDown(c.dispose);
      final p = pumpProvider('50000001');
      final sub = c.listen(p, (_, _) {});
      addTearDown(sub.close);

      await c.read(p.notifier).send('PUMP_START');
      expect(c.read(p).ok, isFalse);
      await c.read(p.notifier).send('PUMP_START');
      expect(c.read(p).ok, isTrue, reason: c.read(p).message);
      expect(api.keys, hasLength(2));
      expect(api.keys[1], api.keys[0]);

      // Confirmed: the next press is a new command with a new key.
      await c.read(p.notifier).send('PUMP_START');
      expect(api.keys, hasLength(3));
      expect(api.keys[2], isNot(api.keys[0]));
    },
  );

  test('a customer list keeps the good sites when one site is bad', () {
    final c = Customer.fromJson({
      'id': 'C1',
      'name': 'A',
      'email': 'a@x.in',
      'sites': [
        _site('S1'),
        {...(_site('S2')), 'settings': 'oops'},
        _site('S3'),
      ],
    });
    expect([for (final s in c.sites) s.siteId], ['S1', 'S3']);
  });

  test('a device without a uid is a bad reply, not the uid "null"', () {
    expect(() => SiteDevice.fromJson({'cls': 'TX'}), throwsA(isA<ApiError>()));
    expect(
      () => DeviceInfo.fromJson({'cls': 'TX', 'online': true}),
      throwsA(isA<ApiError>()),
    );
    expect(
      SiteDevice.fromJson({'uid': '10000001', 'cls': 'TX'}).uid,
      '10000001',
    );
  });

  test(
    'a device or level outside the demo customer scope is not found',
    () async {
      final staff = FakeStaffApi(delay: Duration.zero);
      final api = FakeAquaApi(staff: staff, customerView: () => true);
      final mine = {
        for (final s in await api.sites()) ...s.devices.map((d) => d.uid),
      };
      final other = [
        for (final c in await staff.customers())
          for (final s in c.sites)
            if (s.siteId != 'S1')
              for (final d in s.devices)
                if (!mine.contains(d.uid)) d.uid,
      ].first;

      await expectLater(
        api.device(other),
        throwsA(isA<ApiError>().having((e) => e.status, 'status', 404)),
      );
      await expectLater(
        api.levels(other, DateTime(2026), DateTime(2026, 1, 2), '1h'),
        throwsA(isA<ApiError>().having((e) => e.status, 'status', 404)),
      );
      expect((await api.device(mine.first)).uid, mine.first);
    },
  );

  test('a pump command for another customer receiver is not found', () async {
    final staff = FakeStaffApi(delay: Duration.zero);
    final api = FakeAquaApi(staff: staff, customerView: () => true);
    final otherRx = [
      for (final c in await staff.customers())
        for (final s in c.sites)
          if (s.siteId != 'S1')
            for (final d in s.devices)
              if (d.cls == 'RX') d.uid,
    ].first;
    await expectLater(
      api.sendCommand(otherRx, 'PUMP_START', idempotencyKey: 'k-scope'),
      throwsA(isA<ApiError>().having((e) => e.status, 'status', 404)),
    );
  });

  test('ids in URL paths are encoded; plain ids stay the same', () async {
    final paths = <String>[];
    final dio = Dio()
      ..interceptors.add(
        InterceptorsWrapper(
          onRequest: (o, h) {
            paths.add(o.path);
            h.resolve(
              Response(
                requestOptions: o,
                statusCode: 200,
                data: {'uid': 'x', 'cls': 'TX', 'online': true},
              ),
            );
          },
        ),
      );
    final api = HttpAquaApi(dio);
    await api.device('50000001');
    await api.device('a/b');
    expect(paths[0], endsWith('/devices/50000001'));
    expect(paths[1], endsWith('/devices/a%2Fb'));
  });

  test(
    'a serial of 16 characters prints double size, longer prints normal',
    () {
      List<int> sizeCmd(String serial) {
        final b = labelBytes(GivenDevice(_device(serial), DateTime(2026)));
        for (var i = 0; i + 2 < b.length; i++) {
          if (b[i] == 0x1D && b[i + 1] == 0x21) return [b[i + 2]];
        }
        return const [];
      }

      expect(sizeCmd('A' * 16), [0x11]);
      expect(sizeCmd('A' * 17), [0x00]);
      expect(sizeCmd('A' * 32), [0x00]);
    },
  );
}
