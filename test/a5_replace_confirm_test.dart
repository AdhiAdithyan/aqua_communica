import 'package:aqua_communica/ble/device_activation.dart';
import 'package:aqua_communica/ble/device_mapping.dart' show MappingException;
import 'package:flutter_test/flutter_test.dart';

/// Nearby units by address. A write moves the written unit to [movesTo] when
/// it restarts (a new Bluetooth address); null keeps the address.
class _Air implements ActivationLink {
  _Air(this.nearby, {this.movesTo});
  List<NearbyDevice> nearby;
  final String? Function(NearbyDevice)? movesTo;
  final held = <String, CreatedDevice>{};

  @override
  bool get available => true;
  @override
  bool get simulated => true;

  @override
  Future<List<NearbyDevice>> scan(String bluetoothName) async =>
      nearby.where((d) => d.name.startsWith(bluetoothName)).toList();

  @override
  Future<CreatedDevice?> readIdentity(NearbyDevice device) async =>
      held[device.address.toUpperCase()];

  @override
  Future<void> writeIdentity(
    NearbyDevice device,
    CreatedDevice identity,
  ) async {
    // The unit takes the identity, restarts under its new name and address.
    final to = movesTo?.call(device) ?? device.address;
    held.remove(device.address.toUpperCase());
    held[to.toUpperCase()] = identity;
    nearby = [
      for (final d in nearby)
        if (d.address == device.address)
          NearbyDevice(
            address: to,
            name: identity.bluetoothName,
            rssi: d.rssi,
          )
        else
          d,
    ];
  }

  @override
  Future<void> clearIdentity(
    NearbyDevice device, {
    CreatedDevice? identity,
  }) async {
    held.remove(device.address.toUpperCase());
  }
}

final _identity = CreatedDevice(
  id: 1,
  deviceType: 'receiver',
  serialNumber: '202611RX00000001',
  uid: '50000001',
  secretCode:
      '0123456789ABCDEF0123456789ABCDEF0123456789ABCDEF0123456789ABCDEF',
  bluetoothName: 'SILRX0001',
  validFrom: '2026-11-12',
  validTo: '2031-11-12',
  encUid: '1B9E97AF',
  proof: '0123456789ABCDEF01234567',
);

/// A unit reads back without the server's id and uuid, as a real unit does.
class _Stripped extends _Air {
  _Stripped(super.nearby);

  @override
  Future<CreatedDevice?> readIdentity(NearbyDevice device) async {
    final h = await super.readIdentity(device);
    if (h == null) return null;
    return CreatedDevice(
      id: 0,
      deviceType: h.deviceType,
      serialNumber: h.serialNumber,
      uid: h.uid,
      secretCode: h.secretCode,
      bluetoothName: h.bluetoothName,
      validFrom: h.validFrom,
      validTo: h.validTo,
      licStart: h.licStart,
      licEnd: h.licEnd,
      licenceCheck: h.licenceCheck,
    );
  }
}

void main() {
  test('A-18: the confirmed result keeps the server id, uuid and enc_uid', () async {
    final sent = CreatedDevice(
      id: 1,
      deviceType: 'receiver',
      serialNumber: '202611RX00000001',
      uid: '50000001',
      secretCode:
          '0123456789ABCDEF0123456789ABCDEF0123456789ABCDEF0123456789ABCDEF',
      bluetoothName: 'SILRX0001',
      validFrom: '2026-11-12',
      validTo: '2031-11-12',
      uuid: 'uuid-1',
      encUid: '1B9E97AF',
      proof: '0123456789ABCDEF01234567',
    );
    const blank = NearbyDevice(address: 'BB:01', name: 'SILRX', rssi: -50);
    final link = _Stripped([blank]);
    final (got, _) = await writeAndConfirm(link, blank, sent);
    expect(got.id, 1);
    expect(got.uuid, 'uuid-1');
    expect(got.encUid, '1B9E97AF');
  });


  const blank = NearbyDevice(address: 'BB:01', name: 'SILRX', rssi: -50);
  // The replaced unit: same name, still holds the details.
  const old = NearbyDevice(address: 'AA:01', name: 'SILRX0001', rssi: -60);

  test('A-5: a written unit that moved is not confused with the old one', () async {
    final link = _Air(
      [old, blank],
      movesTo: (d) => d.address == 'BB:01' ? 'CC:01' : null,
    );
    link.held['AA:01'] = _identity;
    // Two units named SILRX0001 after the restart: the write cannot say which.
    await expectLater(
      writeAndConfirm(link, blank, _identity),
      throwsA(isA<WrittenNotVerified>()),
    );
  });

  test('A-5: the unit at the written address is taken when it stays', () async {
    final link = _Air([old, blank]);
    link.held['AA:01'] = _identity;
    final (confirmed, at) = await writeAndConfirm(link, blank, _identity);
    expect(confirmed.serialNumber, _identity.serialNumber);
    expect(at.address, 'BB:01');
  });

  test('A-5: after a move, a single unit with the name is the written one', () async {
    final link = _Air(
      [blank],
      movesTo: (d) => 'CC:01',
    );
    final (confirmed, at) = await writeAndConfirm(link, blank, _identity);
    expect(confirmed.serialNumber, _identity.serialNumber);
    expect(at.address, 'CC:01', reason: 'the server must get the new address');
  });

  test('A-5: no unit with the name after the write is a failure', () async {
    final link = _Air([blank], movesTo: (d) => null);
    link.nearby = [];
    await expectLater(
      writeAndConfirm(link, blank, _identity),
      throwsA(isA<MappingException>()),
    );
  });
}
