import 'package:aqua_communica/core/api_error.dart';
import 'package:aqua_communica/data/customers.dart';
import 'package:aqua_communica/data/fake_aqua_api.dart';
import 'package:aqua_communica/data/models.dart';
import 'package:aqua_communica/data/pump_controller.dart';
import 'package:aqua_communica/data/providers.dart';
import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

/// The status poll fails once with the HTTP [status].
class StatusFailApi extends FakeAquaApi {
  StatusFailApi(this.status);
  final int status;
  bool failed = false;

  @override
  Future<CommandStatus> command(String cmdId) async {
    if (!failed) {
      failed = true;
      throw ApiError('Server error.', status: status);
    }
    return super.command(cmdId);
  }
}

// send() refuses a call without a signed-in customer who may control pumps.
final _asParent = currentUserProvider.overrideWithValue(
  AppUser(
    id: 1,
    email: 'x@example.in',
    firstName: 'X',
    lastName: 'Y',
    role: UserRole.parentUser,
  ),
);

void main() {
  test('a 500 on a status poll does not fail an accepted command', () async {
    final api = StatusFailApi(500);
    final c = ProviderContainer(
      overrides: [aquaApiProvider.overrideWithValue(api), _asParent],
    );
    addTearDown(c.dispose);
    final p = pumpProvider('50000001');
    final sub = c.listen(p, (_, _) {});
    addTearDown(sub.close);

    await c.read(p.notifier).send('PUMP_START');
    expect(api.failed, isTrue);
    expect(c.read(p).ok, isTrue, reason: c.read(p).message);
  }, timeout: const Timeout(Duration(seconds: 30)));

  test('a 401 on a status poll still ends the command', () async {
    final c = ProviderContainer(
      overrides: [
        aquaApiProvider.overrideWithValue(StatusFailApi(401)),
        _asParent,
      ],
    );
    addTearDown(c.dispose);
    final p = pumpProvider('50000001');
    final sub = c.listen(p, (_, _) {});
    addTearDown(sub.close);

    await c.read(p.notifier).send('PUMP_START');
    expect(c.read(p).ok, isFalse);
  }, timeout: const Timeout(Duration(seconds: 30)));

  test('a malformed 2xx reply becomes an ApiError, not a TypeError', () async {
    final dio = Dio()
      ..interceptors.add(
        InterceptorsWrapper(
          onRequest: (o, h) {
            h.resolve(
              Response(requestOptions: o, statusCode: 200, data: 'not json'),
            );
          },
        ),
      );
    await expectLater(
      HttpStaffApi(dio).myAccount(),
      throwsA(
        isA<ApiError>().having(
          (e) => e.message,
          'message',
          'Unexpected reply from server.',
        ),
      ),
    );
  });
}
