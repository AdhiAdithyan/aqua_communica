import '../core/api_error.dart';
import '../data/auth_repository.dart' show deviceTypes;
import 'device_mapping.dart' show MappingException;

/// A product type that can be given life, with the Bluetooth name its blank
/// devices show. The name filters the scan.
class ActivationType {
  const ActivationType({
    required this.deviceType,
    required this.label,
    required this.bluetoothName,
  });

  /// `device_type` of `apk/create-device/`.
  final String deviceType;
  final String label, bluetoothName;

  /// One item of `apk/device-types/`. Null without a type or a Bluetooth
  /// name: an empty name would let every device through the scan filter.
  static ActivationType? fromJson(Map j) {
    final type = '${j['device_type'] ?? ''}'.trim();
    final name = '${j['default_bt_name'] ?? ''}'.trim();
    if (type.isEmpty || name.isEmpty) return null;
    final label = '${j['label'] ?? ''}'.trim();
    return ActivationType(
      deviceType: type,
      // The app's own name first, so the list, the label and Completed
      // devices call a type the same.
      label: deviceTypes[type] ?? (label.isEmpty ? type : label),
      bluetoothName: name,
    );
  }
}

/// Answer of `apk/create-device/`: the identity the server gave out. Each one
/// is used up once created, so it must reach a device.
class CreatedDevice {
  const CreatedDevice({
    required this.id,
    required this.deviceType,
    required this.serialNumber,
    required this.uid,
    required this.secretCode,
    required this.bluetoothName,
    this.validFrom,
    this.validTo,
    this.licenceCheck = 0,
    this.uuid,
  });
  final int id, licenceCheck;
  final String deviceType, serialNumber, uid, secretCode, bluetoothName;

  /// Not in the server's answer so far; shown and printed once it is.
  final String? uuid;

  /// `2026-12-16`, as the server sends them.
  final String? validFrom, validTo;

  factory CreatedDevice.fromJson(Map j) {
    String text(String key) {
      final v = '${j[key] ?? ''}'.trim();
      if (v.isEmpty) {
        throw ApiError(
          'The server created a device but sent no $key. Tell the server team '
          'before trying again.',
        );
      }
      return v;
    }

    return CreatedDevice(
      id: (j['id'] as num?)?.toInt() ?? 0,
      deviceType: text('device_type'),
      serialNumber: text('sl_no'),
      uid: text('uid'),
      secretCode: text('secret_code'),
      bluetoothName: text('bt_name'),
      validFrom: j['validity_from'] as String?,
      validTo: j['validity_to'] as String?,
      licenceCheck: (j['licence_check_enable'] as num?)?.toInt() ?? 0,
      uuid: j['uuid'] as String?,
    );
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'device_type': deviceType,
    'sl_no': serialNumber,
    'uid': uid,
    'secret_code': secretCode,
    'bt_name': bluetoothName,
    'validity_from': validFrom,
    'validity_to': validTo,
    'licence_check_enable': licenceCheck,
    'uuid': uuid,
  };
}

/// A blank device seen over Bluetooth. Blank devices of one type share a
/// name, so the address and signal tell them apart.
class BlankDevice {
  const BlankDevice({
    required this.address,
    required this.name,
    required this.rssi,
  });
  final String address, name;
  final int rssi;
}

/// The Bluetooth side of "Give Life To Device". Both calls throw
/// [MappingException] with a message for the user.
///
/// The firmware command that stores the identity is not documented yet, so
/// there is only [DummyActivationLink] (demo data) and
/// [UnavailableActivationLink].
abstract class ActivationLink {
  /// True when no real device is involved; the screen says so.
  bool get simulated;

  /// Devices whose Bluetooth name starts with [bluetoothName].
  Future<List<BlankDevice>> scan(String bluetoothName);

  /// Writes [identity] to [device]; returns once the device confirms. Sending
  /// the same identity again must be safe.
  Future<void> writeIdentity(BlankDevice device, CreatedDevice identity);
}

/// Demo: three blank devices of every type. The weakest one does not confirm
/// the first time, to show "Send again".
class DummyActivationLink implements ActivationLink {
  DummyActivationLink({this.delay = const Duration(seconds: 1)});
  final Duration delay;
  final _alive = <String>{}, _failed = <String>{};

  @override
  bool get simulated => true;

  @override
  Future<List<BlankDevice>> scan(String bluetoothName) async {
    await Future<void>.delayed(delay);
    final tag = (bluetoothName.hashCode & 0xFF)
        .toRadixString(16)
        .padLeft(2, '0')
        .toUpperCase();
    return [
      for (final (i, rssi) in const [(1, -48), (2, -63), (3, -81)])
        BlankDevice(
          address: 'DE:MO:00:00:$tag:0$i',
          name: bluetoothName,
          rssi: rssi,
        ),
    ].where((d) => !_alive.contains(d.address)).toList();
  }

  @override
  Future<void> writeIdentity(BlankDevice device, CreatedDevice identity) async {
    await Future<void>.delayed(delay);
    if (device.rssi < -80 && _failed.add(device.address)) {
      throw const MappingException(
        'The device did not confirm. Stand closer to it and send again.',
      );
    }
    _alive.add(device.address);
  }
}

/// With the real server: stops at the scan, before a number is used up.
class UnavailableActivationLink implements ActivationLink {
  const UnavailableActivationLink();
  static const _error = MappingException(
    'Writing to a device over Bluetooth is not available in this version of '
    'the app yet.',
  );

  @override
  bool get simulated => false;
  @override
  Future<List<BlankDevice>> scan(String bluetoothName) => throw _error;
  @override
  Future<void> writeIdentity(BlankDevice device, CreatedDevice identity) =>
      throw _error;
}
