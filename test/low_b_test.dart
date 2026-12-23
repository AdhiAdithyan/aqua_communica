import 'package:aqua_communica/core/api_error.dart';
import 'package:aqua_communica/data/customers.dart';
import 'package:aqua_communica/data/fake_aqua_api.dart';
import 'package:aqua_communica/data/label_printer.dart';
import 'package:aqua_communica/data/models.dart';
import 'package:aqua_communica/data/pump_controller.dart';
import 'package:aqua_communica/data/providers.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

/// Counts the pump commands that reach the API.
class CountingApi extends FakeAquaApi {
  int sent = 0;

  @override
  Future<String> sendCommand(
    String rxUid,
    String cmd, {
    required String idempotencyKey,
  }) {
    sent++;
    return super.sendCommand(rxUid, cmd, idempotencyKey: idempotencyKey);
  }
}

AppUser _user(UserRole role) => AppUser(
  id: 1,
  email: 'x@example.in',
  firstName: 'X',
  lastName: 'Y',
  role: role,
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('SiteSettings.fromJson', () {
    test('reads all three fields', () {
      final s = SiteSettings.fromJson({
        'pumpMaxRunMin': 45,
        'lowAlarmPct': 0,
        'offlineAlertMin': 20,
      });
      expect(s.pumpMaxRunMin, 45);
      expect(s.lowAlarmPct, 0);
      expect(s.offlineAlertMin, 20);
    });

    test('a missing field is an error, not a default', () {
      expect(
        () =>
            SiteSettings.fromJson({'pumpMaxRunMin': 30, 'offlineAlertMin': 15}),
        throwsA(isA<ApiError>()),
      );
      expect(() => SiteSettings.fromJson(null), throwsA(isA<ApiError>()));
    });
  });

  test('ackAlert on an unknown id is a 404 ApiError', () async {
    final api = FakeAquaApi();
    await expectLater(
      api.ackAlert('NOPE'),
      throwsA(isA<ApiError>().having((e) => e.status, 'status', 404)),
    );
  });

  test('levels keeps the point count bounded for a long range', () async {
    final api = FakeAquaApi();
    final from = DateTime(2025, 1, 1);
    final to = DateTime(2026, 1, 1);
    final pts = await api.levels('10000001', from, to, '1m');
    expect(pts, isNotEmpty);
    expect(pts.length, lessThanOrEqualTo(2000));
    expect(pts.first.t, from);
    expect(pts.last.t.isBefore(to), isTrue);
  });

  test('levels keeps 1 m steps for a short range', () async {
    final api = FakeAquaApi();
    final from = DateTime(2025, 1, 1);
    final pts = await api.levels(
      '10000001',
      from,
      from.add(const Duration(hours: 2)),
      '1m',
    );
    expect(pts.length, 120);
    expect(pts[1].t.difference(pts[0].t), const Duration(minutes: 1));
  });

  test('a removed Receiver gets no pump command in the demo', () async {
    final staff = FakeStaffApi();
    final fake = FakeAquaApi(staff: staff);
    await staff.removeDevice('S1', '50000001');
    await expectLater(
      fake.sendCommand('50000001', 'PUMP_START', idempotencyKey: 'k1'),
      throwsA(isA<ApiError>().having((e) => e.status, 'status', 404)),
    );
  });

  test('production cannot start a pump through the controller', () async {
    final api = CountingApi();
    final c = ProviderContainer(
      overrides: [
        aquaApiProvider.overrideWithValue(api),
        currentUserProvider.overrideWithValue(_user(UserRole.production)),
      ],
    );
    addTearDown(c.dispose);
    final p = pumpProvider('50000001');
    final sub = c.listen(p, (_, _) {});
    addTearDown(sub.close);

    await c.read(p.notifier).send('PUMP_START');

    final s = c.read(p);
    expect(s.ok, isFalse);
    expect(api.sent, 0);
  });

  group('BluetoothLabelPrinter.chosen', () {
    const channel = MethodChannel(
      'plugins.it_nomads.com/flutter_secure_storage',
    );

    void stored(Object? value) {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, (call) async {
            return call.method == 'read' ? value : null;
          });
    }

    tearDown(() {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, null);
    });

    test('a corrupt stored value reads as no printer', () async {
      stored('{not json');
      expect(await BluetoothLabelPrinter().chosen, isNull);
      stored('[1,2]');
      expect(await BluetoothLabelPrinter().chosen, isNull);
    });
  });
}
