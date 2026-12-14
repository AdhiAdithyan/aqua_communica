import 'package:aqua_communica/core/api_error.dart';
import 'package:aqua_communica/data/fake_aqua_api.dart';
import 'package:aqua_communica/data/models.dart';
import 'package:aqua_communica/data/pump_controller.dart';
import 'package:aqua_communica/data/providers.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

/// The status poll gets no answer [drops] times (weak signal).
class FlakyApi extends FakeAquaApi {
  FlakyApi(this.drops);
  int drops;

  @override
  Future<CommandStatus> command(String cmdId) async {
    if (drops > 0) {
      drops--;
      throw ApiError('No connection to the server.');
    }
    return super.command(cmdId);
  }
}

void main() {
  test('a dropped status poll does not fail an accepted command', () async {
    final c = ProviderContainer(
      overrides: [aquaApiProvider.overrideWithValue(FlakyApi(1))],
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
}
