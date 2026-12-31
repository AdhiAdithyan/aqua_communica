import 'package:aqua_communica/ble/device_activation.dart';
import 'package:aqua_communica/ble/device_mapping.dart';
import 'package:flutter_test/flutter_test.dart';

import 'ble_config_test.dart' as b;

class L extends DummyActivationLink {
  L(this.units);
  final Map<NearbyDevice, Object?> units;
  final reads = <String>[];
  @override
  Future<List<NearbyDevice>> scan(String n) async => [
    for (final d in units.keys)
      if (d.name.startsWith(n)) d,
  ];
  @override
  Future<CreatedDevice?> readIdentity(NearbyDevice d) async {
    reads.add(d.address);
    final v = units[d];
    if (v is MappingException) throw v;
    return v as CreatedDevice?;
  }
}

void main() {
  final me = b.txIdentity();
  FreeDevice f(String s) => FreeDevice.fromJson({
    'encrypted_uuid': 'v1',
    'serial_number': s,
    'device_type': 'transmitter',
    'bt_name': 'SILTX0002',
  });
  NearbyDevice n(String a, String m) =>
      NearbyDevice(address: a, name: m, rssi: -50);
  test(
    'A-1 the right unit confirms, after one that cannot be reached',
    () async {
      final l = L({
        n('1', 'SILTX00021'): me,
        n('2', 'SILTX0002'): const MappingException('no link'),
        n('3', 'SILTX0002'): me,
      });
      await SiteDeviceLink(l).sendDetails(f(me.serialNumber));
      expect(l.reads, ['2', '3']);
    },
  );
  test(
    'A-1 another serial number is refused',
    () async => expectLater(
      SiteDeviceLink(L({n('2', 'SILTX0002'): me}))
          .sendDetails(f('202611TX00000009')),
      throwsA(isA<MappingException>()),
    ),
  );
  test(
    'A-1 nothing nearby is refused',
    () async => expectLater(
      SiteDeviceLink(L({})).sendDetails(f(me.serialNumber)),
      throwsA(isA<MappingException>()),
    ),
  );
  test(
    'A-1 no name from the server is refused',
    () async => expectLater(
      SiteDeviceLink(L({})).sendDetails(
        FreeDevice.fromJson({'encrypted_uuid': 'v1', 'serial_number': 'x'}),
      ),
      throwsA(isA<MappingException>()),
    ),
  );
}
