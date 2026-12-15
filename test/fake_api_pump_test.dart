import 'package:aqua_communica/core/api_error.dart';
import 'package:aqua_communica/data/customers.dart';
import 'package:aqua_communica/data/fake_aqua_api.dart';
import 'package:aqua_communica/data/models.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late DateTime now;
  late FakeAquaApi api;

  setUp(() {
    now = DateTime(2026, 12, 11, 10);
    api = FakeAquaApi(clock: () => now);
  });

  Future<int?> run(String rx, String cmd, String key) async {
    final id = await api.sendCommand(rx, cmd, idempotencyKey: key);
    now = now.add(const Duration(seconds: 4));
    final st = await api.command(id);
    expect(st.state, CommandState.done);
    return st.res;
  }

  test('START ok, then STOP ok, second STOP not running', () async {
    expect(await run('50000001', 'PUMP_START', 'k1'), 0);
    expect((await api.level('S1')).pump.phase, PumpPhase.running);
    expect(await run('50000001', 'PUMP_STOP', 'k2'), 0);
    now = now.add(const Duration(minutes: 2));
    expect(await run('50000001', 'PUMP_STOP', 'k3'), 6);
  });

  test('START at 100 % is FULL, stale is NO_FRESH_DATA', () async {
    expect(await run('50000002', 'PUMP_START', 'k1'), 2);
    expect(await run('50000003', 'PUMP_START', 'k2'), 1);
  });

  test('same Idempotency-Key returns the same command', () async {
    final a = await api.sendCommand(
      '50000001',
      'PUMP_START',
      idempotencyKey: 'same',
    );
    final b = await api.sendCommand(
      '50000001',
      'PUMP_START',
      idempotencyKey: 'same',
    );
    expect(a, b);
  });

  test('a site set up by staff in the demo has a tank and pump', () async {
    final staff = FakeStaffApi(delay: Duration.zero);
    await staff.assignDevice(
      'S4',
      serialNumber: 'SN-TX-9',
      deviceType: 'transmitter',
    );
    final rx = await staff.assignDevice(
      'S4',
      deviceType: 'receiver',
      serialNumber: 'SN-RX-9',
    );
    final api = FakeAquaApi(staff: staff);
    expect((await api.level('S4')).lvl, 50);
    final id = await api.sendCommand(rx.uid, 'PUMP_START', idempotencyKey: 'k');
    expect(id, isNotEmpty);
  });

  test('an unknown site or device is a 404', () async {
    final api = FakeAquaApi(staff: FakeStaffApi(delay: Duration.zero));
    await expectLater(
      api.level('S99'),
      throwsA(isA<ApiError>().having((e) => e.status, 'status', 404)),
    );
    await expectLater(
      api.sendCommand('99999999', 'PUMP_START', idempotencyKey: 'x'),
      throwsA(isA<ApiError>().having((e) => e.status, 'status', 404)),
    );
  });

  test('a demo customer sees only their own tanks and alerts', () async {
    final staff = FakeStaffApi(delay: Duration.zero);
    var customer = true;
    final api = FakeAquaApi(staff: staff, customerView: () => customer);
    expect([for (final s in await api.sites()) s.siteId], ['S1']);
    expect({for (final a in await api.alerts()) a.siteId}, {'S1'});

    // Staff see every customer's alerts.
    customer = false;
    expect({for (final a in await api.alerts()) a.siteId}, {'S1', 'S2', 'S3'});
  });
}
