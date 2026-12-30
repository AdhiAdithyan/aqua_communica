import 'package:flutter/foundation.dart'
    show defaultTargetPlatform, TargetPlatform;

import '../core/api_error.dart';
import '../data/auth_repository.dart' show deviceTypes;
import 'device_mapping.dart' show MappingException;

/// True when an advertised [name] belongs to a device of the type named
/// [bluetoothName] (SILRX, SILGW, ...). Receivers from firmware 30-12-2026
/// advertise `AQRX-<uid>` instead of `SILRX`, so that prefix is accepted too.
bool bleNameMatches(String name, String bluetoothName) =>
    name.startsWith(bluetoothName) ||
    (bluetoothName == 'SILRX' && name.startsWith('AQRX-'));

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
    this.encUid,
    this.proof,
    this.licStart,
    this.licEnd,
    this.replaces,
    this.configurable = true,
  });
  final int id, licenceCheck;
  final String deviceType, serialNumber, uid, secretCode, bluetoothName;

  /// Not in the server's answer so far; shown and printed once it is.
  final String? uuid;

  /// The UID encrypted for the device's `$1,config` frame (server sends it
  /// with create-device). Needed to give the device its identity over Bluetooth.
  final String? encUid;

  /// `2026-12-16`, as the server sends them.
  final String? validFrom, validTo;

  /// The server's proof for the set frame, the field just before the CRC (24 capital hex).
  /// Not in replace's answer; create, recreate and details send it.
  final String? proof;

  /// The licence start and end in UTC seconds, as the server computed them
  /// for the proof. The set frame must use these, not its own conversion.
  final int? licStart, licEnd;

  /// The serial number of the old device this one replaced, when the server
  /// moved owner and tanks over (recreate of an assigned device).
  final String? replaces;

  /// False for a device made before secret codes: it cannot be configured.
  final bool configurable;

  factory CreatedDevice.fromJson(Map j) {
    if (j['configurable'] == false) {
      throw ApiError(
        'This device was made before secret codes. It must be re-issued.',
      );
    }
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
      licenceCheck: _licenceFlag(j['licence_check_enable']),
      uuid: j['uuid'] as String?,
      encUid: (j['enc_uid'] as String?)?.trim().nullIfEmpty,
      proof: (j['proof'] as String?)?.trim().nullIfEmpty,
      licStart: (j['lic_start'] as num?)?.toInt(),
      licEnd: (j['lic_end'] as num?)?.toInt(),
      replaces: (j['replaces'] as String?)?.trim().nullIfEmpty,
    );
  }

  /// Whether [o] is the same identity, as far as a device must hold it: the
  /// number, secret and name, the licence seconds and the licence flag. Dates
  /// are not compared: two different seconds can share one date (A-20).
  bool matches(CreatedDevice o) =>
      serialNumber == o.serialNumber &&
      uid == o.uid &&
      secretCode == o.secretCode &&
      bluetoothName == o.bluetoothName &&
      licStart == o.licStart &&
      licEnd == o.licEnd &&
      licenceCheck == o.licenceCheck;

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
    if (encUid != null) 'enc_uid': encUid,
    if (proof != null) 'proof': proof,
    if (licStart != null) 'lic_start': licStart,
    if (licEnd != null) 'lic_end': licEnd,
    if (replaces != null) 'replaces': replaces,
  };
}

extension on String {
  String? get nullIfEmpty => isEmpty ? null : this;
}

/// What the server has registered under a serial number.
class RegisteredDevice {
  const RegisteredDevice(
    this.identity, {
    this.currentAddress,
    this.assigned = false,
    this.tankLinked = false,
    this.canReset = true,
    this.canRecreate = true,
    this.recreateProblem,
    this.configurable = true,
    this.configureMessage,
    this.canRelease = false,
    this.cleared = false,
    this.unitHoldsNumber = false,
    this.canReplace = true,
  });

  /// Null for a device that cannot be configured (made before secret codes):
  /// the server sends no secret, enc_uid or proof for it. Check [configurable].
  final CreatedDevice? identity;

  /// False for a device that must be re-issued; [configureMessage] says so.
  final bool configurable;
  final String? configureMessage;

  /// [canRelease]: the server accepts release-device for this unit (it belongs
  /// to a customer or dealer). [cleared]: the server has it as cleared.
  final bool canRelease, cleared;

  /// As far as the server knows a unit still holds this number: a replace must
  /// say what happened to that unit.
  final bool unitHoldsNumber;

  /// False for a transmitter that has already sent readings: a new unit counts
  /// from 1 and its readings would be ignored, so it needs a new number.
  final bool canReplace;

  /// Device-details flags. [assigned]: on a site; [tankLinked]: on a tank.
  /// [canReset] is false when the server would refuse a reset (409).
  final bool assigned, tankLinked, canReset;

  /// [canRecreate] is false when the server would refuse a new number for
  /// this device. [recreateProblem] is the server's reason: `device_assigned`
  /// or `device_on_tank`, or null.
  final bool canRecreate;
  final String? recreateProblem;

  /// The text to show when a new number is refused; null when it is allowed.
  String? get recreateRefusal {
    if (canRecreate) return null;
    return switch (recreateProblem) {
      'device_assigned' => 'This device belongs to a customer or dealer and cannot get a new number from the app.',
      'device_on_tank' =>
        'This device is linked to a tank. Remove it from the tank first.',
      _ => 'The server will not give this device a new number.',
    };
  }

  /// Bluetooth address of the device that took the number over in a
  /// replacement; null when it was never replaced. A replaced device still
  /// holds the same identity, so only the address tells the two apart.
  final String? currentAddress;

  /// Whether the device at [address] was replaced by another one.
  bool isReplaced(String address) =>
      currentAddress != null &&
      currentAddress!.toUpperCase() != address.toUpperCase();
}

/// A device seen over Bluetooth, blank or not. Blank devices of one type share
/// a name, so the address and signal tell them apart.
class NearbyDevice {
  const NearbyDevice({
    required this.address,
    required this.name,
    required this.rssi,
  });
  final String address, name;
  final int rssi;
}

/// The Bluetooth side of production's device work: Give Life, Reset and
/// Replace. All calls throw [MappingException] with a message for the user.
///
/// The real link is [ConfigLink] (production configuration, 17-12-2026), used
/// by default. With `BLE_CONFIG=false` it is [UnavailableActivationLink]. The
/// demo login (`USE_FAKE_DATA` and `USE_FAKE_AUTH`) uses [DummyActivationLink]
/// (demo data), see `activationLinkProvider` in `lib/data/providers.dart`.
abstract class ActivationLink {
  /// False when this version of the app cannot reach devices at all.
  bool get available;

  /// True when no real device is involved; the screen says so.
  bool get simulated;

  /// Devices whose Bluetooth name starts with [bluetoothName]. A device with
  /// an identity shows its own numbered name, which starts with its type's.
  Future<List<NearbyDevice>> scan(String bluetoothName);

  /// The identity [device] holds now, or null when it is blank.
  Future<CreatedDevice?> readIdentity(NearbyDevice device);

  /// Writes [identity] to [device], over any identity it holds; returns once
  /// the device confirms. Sending the same identity again must be safe.
  Future<void> writeIdentity(NearbyDevice device, CreatedDevice identity);

  /// Clears the data inside [device]; returns once the device confirms.
  /// [identity] is the server's identity for the device: needed when the
  /// device reports a mismatch, because its reply names no UID or serial.
  Future<void> clearIdentity(NearbyDevice device, {CreatedDevice? identity});
}

/// The device confirmed the write, so it holds the identity, but the read-back
/// failed. The number is in use: it must never be reported as unused.
class WrittenNotVerified extends MappingException {
  const WrittenNotVerified(super.message);
}

/// Writes [identity], then reads the device back. Returns what the device
/// holds, so the screen and the label show the device's own answer.
///
/// A failure of the write itself throws [MappingException]. Once the device
/// has confirmed the write, any later failure throws [WrittenNotVerified]:
/// the device may hold the number, so the caller must keep it.
Future<CreatedDevice> writeAndReadBack(
  ActivationLink link,
  NearbyDevice device,
  CreatedDevice identity,
) async => (await writeAndConfirm(link, device, identity)).$1;

/// As [writeAndReadBack], and also returns the Bluetooth address of the unit
/// that confirmed: a unit can restart at a new address, and the server must
/// get that one. The result is the server's identity, not the unit's: the unit
/// does not hold the server's id or uuid, and it matched on every field that
/// it holds (A-18).
Future<(CreatedDevice, NearbyDevice)> writeAndConfirm(
  ActivationLink link,
  NearbyDevice device,
  CreatedDevice identity,
) async {
  await link.writeIdentity(device, identity);
  try {
    // The device restarts and shows its new name, maybe at a new address:
    // find it again before the read-back.
    final again = await _afterRestart(link, device, identity.bluetoothName);
    final now = await link.readIdentity(again);
    if (now == null || !now.matches(identity)) {
      throw const MappingException(
        'The device does not show the details that were sent. Send again.',
      );
    }
    return (identity, again);
  } on MappingException catch (e) {
    throw WrittenNotVerified(e.message);
  } catch (e) {
    throw WrittenNotVerified(
      'The device took the details, but they could not be read back. Send '
      'again to check them.',
    );
  }
}

/// The unit that was written, after its restart. A blank unit of a type shares
/// its name with every other blank unit of that type, and a replaced device
/// still holds the same name and details. So a name alone can confirm the
/// wrong unit (A-5): the unit at the written address is taken when it is
/// there, and otherwise only a single device with the name is accepted.
Future<NearbyDevice> _afterRestart(
  ActivationLink link,
  NearbyDevice written,
  String name,
) async {
  final found = [
    for (final d in await link.scan(name))
      if (d.name == name) d,
  ];
  if (found.isEmpty) {
    throw MappingException(
      'The device did not show its new name $name. Stand close to it, switch '
      'it off and on, and try again.',
    );
  }
  final sameAddress = [
    for (final d in found)
      if (d.address.toUpperCase() == written.address.toUpperCase()) d,
  ];
  if (sameAddress.length == 1) return sameAddress.single;
  if (found.length == 1) return found.single;
  throw MappingException(
    '${found.length} devices named $name are nearby, and the unit that was '
    'written cannot be told apart. Switch the other ones off, then try again.',
  );
}

/// Demo: three devices of every type, blank at first. The weakest one does
/// not confirm the first time, to show "Send again". Devices keep their
/// identity until the app closes.
class DummyActivationLink implements ActivationLink {
  DummyActivationLink({this.delay = const Duration(seconds: 1)});
  final Duration delay;
  final _held = <String, CreatedDevice>{};
  final _rssi = <String, int>{};
  final _failed = <String>{};

  @override
  bool get available => true;
  @override
  bool get simulated => true;

  @override
  Future<List<NearbyDevice>> scan(String bluetoothName) async {
    await Future<void>.delayed(delay);
    final tag = (bluetoothName.hashCode & 0xFF)
        .toRadixString(16)
        .padLeft(2, '0')
        .toUpperCase();
    // Only a type's own name, without a number, is a blank device's name.
    if (!bluetoothName.contains(RegExp(r'\d'))) {
      for (final (i, rssi) in const [(1, -48), (2, -63), (3, -81)]) {
        _rssi['DE:MO:00:00:$tag:0$i'] = rssi;
      }
    }
    return [
      for (final MapEntry(key: address, value: rssi) in _rssi.entries)
        if (_held[address]?.bluetoothName ??
                (address.contains(':$tag:') ? bluetoothName : null)
            case final name? when bleNameMatches(name, bluetoothName))
          NearbyDevice(address: address, name: name, rssi: rssi),
    ];
  }

  @override
  Future<CreatedDevice?> readIdentity(NearbyDevice device) async {
    await Future<void>.delayed(delay);
    return _held[device.address];
  }

  @override
  Future<void> writeIdentity(
    NearbyDevice device,
    CreatedDevice identity,
  ) async {
    await Future<void>.delayed(delay);
    if (device.rssi < -80 && _failed.add(device.address)) {
      throw const MappingException(
        'The device did not confirm. Stand closer to it and send again.',
      );
    }
    _held[device.address] = identity;
  }

  @override
  Future<void> clearIdentity(
    NearbyDevice device, {
    CreatedDevice? identity,
  }) async {
    await Future<void>.delayed(delay);
    _held.remove(device.address);
  }
}

/// With the real server: stops at the scan, before a number is used up.
class UnavailableActivationLink implements ActivationLink {
  const UnavailableActivationLink();
  static const _error = MappingException(
    'Connecting to a device over Bluetooth is not available in this version '
    'of the app yet.',
  );

  @override
  bool get available => false;
  @override
  bool get simulated => false;
  @override
  Future<List<NearbyDevice>> scan(String bluetoothName) => throw _error;
  @override
  Future<CreatedDevice?> readIdentity(NearbyDevice device) => throw _error;
  @override
  Future<void> writeIdentity(NearbyDevice device, CreatedDevice identity) =>
      throw _error;
  @override
  Future<void> clearIdentity(NearbyDevice device, {CreatedDevice? identity}) =>
      throw _error;
}

/// The licence flag as 0 or 1. The server may send a number or a JSON boolean
/// (A-21). Anything else, or nothing, is -1: writing the device refuses it.
int _licenceFlag(Object? v) {
  if (v is bool) return v ? 1 : 0;
  if (v is num && (v == 0 || v == 1)) return v.toInt();
  return -1;
}

/// Whether the unit at [address] is the old one of a replacement (A-25).
/// Elsewhere the server's address is compared, as before. On iPhone the
/// address this phone recorded for the new unit ([localNewAddress]) is used:
/// the server's address came from another phone and cannot match it.
bool replacedHere(
  RegisteredDevice r,
  String address, {
  required String? localNewAddress,
}) {
  if (defaultTargetPlatform != TargetPlatform.iOS) return r.isReplaced(address);
  return localNewAddress != null &&
      localNewAddress.toUpperCase() != address.toUpperCase();
}
