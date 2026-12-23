import 'package:aqua_communica/ble/config_link.dart';
import 'package:aqua_communica/ble/device_activation.dart';
import 'package:flutter_test/flutter_test.dart';

import 'ble_config_test.dart' show FakePort;

/// Records the order of connect and disconnect calls.
class _OrderPort extends FakePort {
  _OrderPort() : super((f, n) => [r'$0,not_configured#']);
  final log = <String>[];

  @override
  Future<void> connect(String address) {
    log.add('connect');
    return super.connect(address);
  }

  @override
  Future<void> disconnect() async {
    log.add('disconnect');
  }
}

void main() {
  test('a failed connect is dropped before the retry', () async {
    final port = _OrderPort()..connectFailures = 1;
    final link = ConfigLink(
      newPort: () => port,
      replyTimeout: const Duration(milliseconds: 200),
      settle: Duration.zero,
    );
    const device = NearbyDevice(
      address: 'AA:BB:CC:DD:EE:01',
      name: 'SILTX0001',
      rssi: -50,
    );
    expect(await link.readIdentity(device), isNull);
    // connect (fails), disconnect, connect (works).
    expect(port.log, ['connect', 'disconnect', 'connect', 'disconnect']);
  });
}
