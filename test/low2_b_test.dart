import 'package:aqua_communica/core/api_error.dart';
import 'package:aqua_communica/data/customers.dart';
import 'package:aqua_communica/data/fake_aqua_api.dart';
import 'package:aqua_communica/data/models.dart';
import 'package:aqua_communica/data/pump_controller.dart';
import 'package:aqua_communica/data/providers.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

/// Counts the commands that reach the server.
class CountingApi extends FakeAquaApi {
  CountingApi() : super(staff: FakeStaffApi(delay: Duration.zero));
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
  test('a pump command without a signed-in user is refused', () async {
    final api = CountingApi();
    final c = ProviderContainer(
      overrides: [aquaApiProvider.overrideWithValue(api)],
    );
    addTearDown(c.dispose);
    final p = pumpProvider('50000001');
    final sub = c.listen(p, (_, _) {});
    addTearDown(sub.close);

    await c.read(p.notifier).send('PUMP_START');
    expect(c.read(p).ok, isFalse);
    expect(api.sent, 0);
  });

  test('production cannot start a pump even with a user', () async {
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
    expect(c.read(p).ok, isFalse);
    expect(api.sent, 0);
  });

  test('a Transmitter or Gateway uid cannot take pump commands', () async {
    final api = CountingApi();
    for (final uid in ['10000001', '40000001']) {
      await expectLater(
        api.sendCommand(uid, 'PUMP_START', idempotencyKey: 'k-$uid'),
        throwsA(isA<ApiError>().having((e) => e.status, 'status', 404)),
      );
    }
  });

  test('a Receiver uid still takes pump commands with staff data', () async {
    final api = CountingApi();
    final id = await api.sendCommand(
      '50000001',
      'PUMP_START',
      idempotencyKey: 'rx',
    );
    expect(id, isNotEmpty);
  });

  test('a command other than PUMP_START or PUMP_STOP is refused', () async {
    final api = FakeAquaApi();
    await expectLater(
      api.sendCommand('50000001', 'PUMP_FOO', idempotencyKey: 'bad'),
      throwsA(isA<ApiError>().having((e) => e.status, 'status', 400)),
    );
  });

  test('an empty device uid is a 404, not a RangeError', () async {
    final api = FakeAquaApi();
    await expectLater(
      api.device(''),
      throwsA(isA<ApiError>().having((e) => e.status, 'status', 404)),
    );
  });
}
