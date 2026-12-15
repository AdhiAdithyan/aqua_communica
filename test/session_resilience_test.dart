// The app must survive closed screens, network blips and broken storage.
import 'dart:async';

import 'package:aqua_communica/core/api_error.dart';
import 'package:aqua_communica/data/auth_repository.dart';
import 'package:aqua_communica/data/fake_aqua_api.dart';
import 'package:aqua_communica/data/models.dart';
import 'package:aqua_communica/data/providers.dart';
import 'package:aqua_communica/data/pump_controller.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

class BrokenStorageRepo extends FakeAuthRepository {
  @override
  Future<AppUser?> restore() async => throw StateError('cannot decrypt');
}

class SlowLevelApi extends FakeAquaApi {
  final gate = Completer<TankLevel>();
  @override
  Future<TankLevel> level(String siteId) => gate.future;
}

class BlipApi extends FakeAquaApi {
  int polls = 0;
  @override
  Future<String> sendCommand(
    String rxUid,
    String cmd, {
    required String idempotencyKey,
  }) async => 'C1';

  @override
  Future<CommandStatus> command(String cmdId) async {
    if (++polls == 1) throw ApiError('No connection to the server.');
    return CommandStatus(cmdId: cmdId, state: CommandState.done, res: 0);
  }
}

void main() {
  test('unreadable secure storage goes to sign-in', () async {
    final c = ProviderContainer(
      overrides: [
        authRepositoryProvider.overrideWithValue(BrokenStorageRepo()),
      ],
    );
    addTearDown(c.dispose);
    expect(c.read(authProvider), isA<AuthLoading>());
    await Future<void>.delayed(Duration.zero);
    expect(c.read(authProvider), isA<SignedOut>());
  });

  test('closing a screen during a level fetch raises no error', () async {
    final errors = <Object>[];
    await runZonedGuarded(() async {
      final api = SlowLevelApi();
      final c = ProviderContainer(
        overrides: [aquaApiProvider.overrideWithValue(api)],
      );
      c.listen(levelProvider('S1'), (_, _) {});
      await Future<void>.delayed(Duration.zero);
      c.dispose();
      api.gate.complete(TankLevel.fromJson(const {}));
      await Future<void>.delayed(const Duration(milliseconds: 10));
    }, (e, _) => errors.add(e));
    expect(errors, isEmpty);
  });

  testWidgets('a network blip while polling does not fail the command', (
    tester,
  ) async {
    final api = BlipApi();
    final c = ProviderContainer(
      overrides: [aquaApiProvider.overrideWithValue(api)],
    );
    addTearDown(c.dispose);
    final sub = c.listen(pumpProvider('50000001'), (_, _) {});
    unawaited(c.read(pumpProvider('50000001').notifier).send('PUMP_START'));
    await tester.pump(const Duration(seconds: 2));
    expect(sub.read().busy, isTrue);
    await tester.pump(const Duration(seconds: 2));
    expect(api.polls, 2);
    expect(sub.read().busy, isFalse);
    expect(sub.read().ok, isTrue);
  });
}
