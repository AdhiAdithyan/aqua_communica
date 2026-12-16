import 'dart:async';

import '../core/api_error.dart';
import '../data/auth_repository.dart' show deviceTypes;
import '../data/customers.dart';
import '../data/models.dart';

/// A device the server says is free, with the details to send to it.
class FreeDevice {
  const FreeDevice({
    required this.serialNumber,
    required this.encryptedUuid,
    this.deviceType,
  });
  final String serialNumber;

  /// Encrypted by the server; the app passes it on and never reads it.
  final String encryptedUuid;

  /// The registered type, or null when the server did not say.
  final String? deviceType;

  factory FreeDevice.fromJson(Map j) {
    final uuid = '${j['encrypted_uuid'] ?? ''}';
    if (uuid.isEmpty) {
      throw ApiError('The server sent no device details. Try again later.');
    }
    return FreeDevice(
      serialNumber: '${j['serial_number']}',
      encryptedUuid: uuid,
      deviceType: j['device_type'] as String?,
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

  bool isConfirmed(String serial, String type) =>
      _confirmedFor == '$serial|$type';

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
      if (d.deviceType != null && d.deviceType != type) {
        throw MappingException(
          'This serial number is registered as '
          '${deviceTypes[d.deviceType] ?? d.deviceType}.',
        );
      }
      onStep(MappingStep.device);
      await _link
          .sendDetails(d)
          .timeout(
            deviceTimeout,
            onTimeout: () => throw const MappingException(
              'The device did not confirm in time. Stand close to it and try '
              'again.',
            ),
          );
      _confirmed = d;
      _confirmedFor = '$serial|$type';
    }
    onStep(MappingStep.save);
    final stored = _confirmed!.serialNumber;
    try {
      await save(stored);
    } on ApiError catch (e) {
      final conflict = e.status == 404 || e.status == 409;
      if (!conflict || !await isSaved(stored)) rethrow;
    }
  }
}

/// Whether [site] lists a device with this serial number.
bool hasSerial(CustomerSite site, String serial) => site.devices.any(
  (SiteDevice d) => d.name?.toUpperCase() == serial.toUpperCase(),
);
