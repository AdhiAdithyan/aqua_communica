import 'dart:async';

import 'package:aqua_communica/core/api_error.dart';
import 'package:aqua_communica/data/fake_aqua_api.dart';
import 'package:aqua_communica/data/models.dart';
import 'package:aqua_communica/data/pump_controller.dart';
import 'package:aqua_communica/data/providers.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

/// The status poll fails [drops] times: no answer (weak signal), or the
/// gateway's [status] such as 503.
class FlakyApi extends FakeAquaApi {
  FlakyApi(this.drops, {this.status});
  int drops;
  final int? status;

  @override
  Future<CommandStatus> command(String cmdId) async {
    if (drops > 0) {
      drops--;
      throw ApiError(
        'No connection to the server.',
        status: status,
        offline: status == null,
      );
    }
    return super.command(cmdId);
  }
}

/// The send itself fails with [status]; the command never reaches the server.
class _SendFailApi extends FakeAquaApi {
  _SendFailApi(this.status);
  final int status;

  @override
  Future<String> sendCommand(
    String rxUid,
    String cmd, {
    required String idempotencyKey,
  }) async {
    throw ApiError('Service unavailable.', status: status);
  }
}

/// The status poll waits for [answer], then gets no answer.
class GateApi extends FakeAquaApi {
  final asked = Completer<void>();
  final answer = Completer<void>();

  @override
  Future<CommandStatus> command(String cmdId) async {
    if (!asked.isCompleted) asked.complete();
    await answer.future;
    throw ApiError('No connection to the server.', offline: true);
  }
}

// The pump screen is used by a signed-in customer; send() refuses a call
// without a user.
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
  test('a dropped status poll does not fail an accepted command', () async {
    final c = ProviderContainer(
      overrides: [aquaApiProvider.overrideWithValue(FlakyApi(1)), _asParent],
    );
    addTearDown(c.dispose);
    final p = pumpProvider('50000001');
    final sub = c.listen(p, (_, _) {});
    addTearDown(sub.close);

    await c.read(p.notifier).send('PUMP_START');
    final s = c.read(p);
    expect(s.ok, isTrue, reason: s.message);
    expect(s.message, 'OK');
  }, timeout: const Timeout(Duration(seconds: 30)));

  test('a busy gateway does not fail an accepted command', () async {
    final c = ProviderContainer(
      overrides: [
        aquaApiProvider.overrideWithValue(FlakyApi(1, status: 503)),
        _asParent,
      ],
    );
    addTearDown(c.dispose);
    final p = pumpProvider('50000001');
    final sub = c.listen(p, (_, _) {});
    addTearDown(sub.close);

    await c.read(p.notifier).send('PUMP_START');
    expect(c.read(p).ok, isTrue, reason: c.read(p).message);
  }, timeout: const Timeout(Duration(seconds: 30)));

  test(
    'a 503 on send says the command could not be sent, not expired',
    () async {
      final c = ProviderContainer(
        overrides: [
          aquaApiProvider.overrideWithValue(_SendFailApi(503)),
          _asParent,
        ],
      );
      addTearDown(c.dispose);
      final p = pumpProvider('50000001');
      final sub = c.listen(p, (_, _) {});
      addTearDown(sub.close);

      await c.read(p.notifier).send('PUMP_START');
      expect(c.read(p).ok, isFalse);
      expect(c.read(p).message, 'The command could not be sent. Try again.');
    },
    timeout: const Timeout(Duration(seconds: 30)),
  );

  test('a refusal still fails the command at once', () async {
    final c = ProviderContainer(
      overrides: [
        aquaApiProvider.overrideWithValue(FlakyApi(1, status: 403)),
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

  test('leaving the screen during a status poll is not an error', () async {
    final api = GateApi();
    final c = ProviderContainer(
      overrides: [aquaApiProvider.overrideWithValue(api), _asParent],
    );
    addTearDown(c.dispose);
    final p = pumpProvider('50000001');
    final sub = c.listen(p, (_, _) {});

    final sending = c.read(p.notifier).send('PUMP_START');
    // The screen closes while the first status poll is out.
    await api.asked.future;
    sub.close();
    await Future<void>.delayed(Duration.zero);
    api.answer.complete();
    await expectLater(sending, completes);
  }, timeout: const Timeout(Duration(seconds: 30)));
}
