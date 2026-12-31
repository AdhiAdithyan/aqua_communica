import 'dart:async';

import '../core/api_error.dart';
import '../data/auth_repository.dart' show deviceTypes, serverDeviceType;
import '../data/customers.dart';
import '../data/models.dart';
import 'device_activation.dart' show ActivationLink;

/// A device the server says is free, with the details to send to it.
class FreeDevice {
  const FreeDevice({
    required this.serialNumber,
    required this.encryptedUuid,
    this.deviceType,
    this.bluetoothName,
  });
  final String serialNumber;

  /// The name the unit shows over Bluetooth (`bt_name`), such as SILRX0004.
  final String? bluetoothName;

  /// Encrypted by the server; the app passes it on and never reads it.
  final String encryptedUuid;

  /// The registered type, or null when the server did not say.
  final String? deviceType;

  factory FreeDevice.fromJson(Map j) {
    final uuid = '${j['encrypted_uuid'] ?? ''}';
    final serial = '${j['serial_number'] ?? ''}';
    if (uuid.isEmpty || serial.isEmpty) {
      throw ApiError('The server sent no device details. Try again later.');
    }
    return FreeDevice(
      serialNumber: serial,
      encryptedUuid: uuid,
      deviceType: j['device_type'] as String?,
      bluetoothName: j['bt_name'] as String?,
    );
  }
}

/// The device could not be reached, refused, or is not the chosen type.
class MappingException implements Exception {
  const MappingException(this.message);
  final String message;
  @override
  String toString() => message;
}

/// The device's copies of its identity differ (firmware, Gateway and repeater).
/// The reply names no UID or serial, so a clear needs the identity the server
/// holds for the device; see `clearIdentity`.
class DeviceMismatch extends MappingException {
  const DeviceMismatch()
    : super(
        'The device holds a number that is not yet cleared. Clear it with '
        'Reset, then configure it. Tell the support team if that does not help.',
      );
}

/// The Bluetooth side of mapping: finds the device near the phone, sends it
/// its details and returns once the device confirms. Throws
/// [MappingException] otherwise.
///
/// The firmware's mapping command is not documented yet, so there is no real
/// link: only [DummyDeviceLink] (demo data) and [UnavailableDeviceLink].
abstract class DeviceLink {
  /// True when no real device is involved; the screen says so.
  bool get simulated;
  Future<void> sendDetails(FreeDevice d);
}

/// Demo: every device confirms, except serials starting `FAR` (not nearby)
/// and `REFUSE` (answers no).
class DummyDeviceLink implements DeviceLink {
  const DummyDeviceLink({this.delay = const Duration(seconds: 2)});
  final Duration delay;

  @override
  bool get simulated => true;

  @override
  Future<void> sendDetails(FreeDevice d) async {
    await Future<void>.delayed(delay);
    final serial = d.serialNumber.toUpperCase();
    if (serial.startsWith('FAR')) {
      throw const MappingException(
        'The device was not found nearby. Switch it on, stand close to it and '
        'try again.',
      );
    }
    if (serial.startsWith('REFUSE')) {
      throw const MappingException(
        'The device did not accept its details. Try again.',
      );
    }
  }
}

/// With the real server, a device must never be reported as mapped without
/// its own confirmation, so mapping stops here until the command exists.
class UnavailableDeviceLink implements DeviceLink {
  const UnavailableDeviceLink();

  @override
  bool get simulated => false;

  @override
  Future<void> sendDetails(FreeDevice d) => throw const MappingException(
    'Connecting to this device over Bluetooth is not available in this '
    'version of the app yet.',
  );
}

/// The real link: finds the unit by its name and reads its serial number.
/// Nothing is written: the unit got its details in production.
class SiteDeviceLink implements DeviceLink {
  const SiteDeviceLink(this._link);
  final ActivationLink _link;

  @override
  bool get simulated => false;

  @override
  Future<void> sendDetails(FreeDevice d) async {
    final name = d.bluetoothName ?? '';
    if (name.isEmpty) {
      throw const MappingException(
        'The server sent no Bluetooth name for this device. Tell the support '
        'team.',
      );
    }
    MappingException? problem;
    for (final unit in await _link.scan(name)) {
      if (unit.name != name) continue; // SILRX0001 is not SILRX00012.
      try {
        final held = await _link.readIdentity(unit);
        if (held?.serialNumber == d.serialNumber) return;
      } on MappingException catch (e) {
        problem = e; // Another unit nearby may be the right one.
      }
    }
    throw problem ??
        const MappingException(
          'The device was not found nearby. Switch it on, stand close to it '
          'and try again.',
        );
  }
}

enum MappingStep { check, device, save }

/// Maps one device: asks the server whether it is free, sends the details to
/// the device, and only after the device confirms tells the server.
class DeviceMapping {
  DeviceMapping(
    this._api,
    this._link, {
    this.deviceTimeout = const Duration(seconds: 60),
  });
  final StaffApi _api;
  final DeviceLink _link;
  final Duration deviceTimeout;

  /// The device that confirmed while the server was not told yet: trying
  /// again goes on from there.
  FreeDevice? _confirmed;
  String? _confirmedFor;

  /// The write to the device that a timeout left running: a retry waits for
  /// it instead of starting a second write.
  Future<void>? _sending;
  String? _sendingFor;

  bool isConfirmed(String serial, String type) =>
      _confirmedFor == '$serial|$type';

  Future<void> _startSend(String key, FreeDevice d) {
    final sending = _link.sendDetails(d);
    _sending = sending;
    _sendingFor = key;
    // Clears the guard when the write ends. A confirmation that arrives after
    // the timeout is kept, so the next try only tells the server.
    sending.then<void>((_) {
      _confirmed = d;
      _confirmedFor = key;
      _clearSending(sending);
    }, onError: (Object _) => _clearSending(sending)).ignore();
    return sending;
  }

  void _clearSending(Future<void> sending) {
    if (identical(_sending, sending)) {
      _sending = null;
      _sendingFor = null;
    }
  }

  /// [save] tells the server; [isSaved] asks it whether an earlier [save],
  /// whose answer was lost, arrived after all.
  Future<void> run({
    required String serial,
    required String type,
    required void Function(MappingStep) onStep,
    required Future<void> Function(String serial) save,
    required Future<bool> Function(String serial) isSaved,
  }) async {
    if (!isConfirmed(serial, type)) {
      onStep(MappingStep.check);
      final d = await _api.checkDevice(serial);
      // The server knows one repeater type; FR#1 and FR#2 are the app's.
      if (d.deviceType != null &&
          serverDeviceType(d.deviceType!) != serverDeviceType(type)) {
        throw MappingException(
          'This serial number is registered as '
          '${deviceTypes[d.deviceType] ?? d.deviceType}.',
        );
      }
      onStep(MappingStep.device);
      final key = '$serial|$type';
      // An earlier write may have confirmed while the check ran: then it is
      // not sent again.
      if (!isConfirmed(serial, type)) {
        final inFlight = _sending;
        if (inFlight != null && _sendingFor != key) {
          throw const MappingException(
            'The device is still busy with an earlier try. Wait a moment and '
            'try again.',
          );
        }
        await (inFlight ?? _startSend(key, d)).timeout(
          deviceTimeout,
          onTimeout: () => throw const MappingException(
            'The device did not confirm in time. Stand close to it and try '
            'again.',
          ),
        );
        _confirmed = d;
        _confirmedFor = key;
      }
    }
    onStep(MappingStep.save);
    final stored = _confirmed!.serialNumber;
    try {
      await save(stored);
    } on ApiError catch (e) {
      final conflict = e.status == 404 || e.status == 409;
      // No answer (offline) may still mean the save went through: check too.
      if (!(conflict || e.offline)) rethrow;
      if (!await isSaved(stored)) rethrow;
    }
  }
}

/// Whether [site] lists a device with this serial number.
bool hasSerial(CustomerSite site, String serial) => site.devices.any(
  (SiteDevice d) => d.name?.toUpperCase() == serial.toUpperCase(),
);
