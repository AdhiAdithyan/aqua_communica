import 'dart:convert';
import 'dart:io' show Platform;
import 'dart:typed_data' show BytesBuilder;

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:intl/intl.dart';

import '../ble/device_activation.dart' show CreatedDevice;
import 'auth_repository.dart' show deviceTypes;
import 'given_devices.dart';

class PrinterException implements Exception {
  const PrinterException(this.message, {this.refused = false});
  final String message;

  /// The user refused the Bluetooth permission.
  final bool refused;
}

class PrinterDevice {
  const PrinterDevice(this.address, this.name, {this.looksLikePrinter = false});
  final String address, name;

  /// The device says it is a printer. Cheap printers often do not, so others
  /// are offered too.
  final bool looksLikePrinter;

  /// Null when the map has no address: such a device cannot be paired or used.
  static PrinterDevice? fromMap(Map m) {
    final address = m['address'];
    if (address == null || '$address'.isEmpty) return null;
    return PrinterDevice(
      '$address',
      '${m['name']}',
      looksLikePrinter: m['printer'] == true,
    );
  }
}

/// 2-inch (58 mm) ESC/POS printer over classic Bluetooth. Android only: iOS
/// gives apps no access to such printers.
/// All calls throw [PrinterException] with a message for the user.
abstract class LabelPrinter {
  bool get supported;

  /// Asks for the permission and to turn Bluetooth on.
  Future<void> prepare();

  /// Devices paired with the phone, in this app or in its settings.
  Future<List<PrinterDevice>> paired();

  /// Devices nearby, as they are found; ends after about 12 s. Cancelling
  /// stops the search.
  Stream<PrinterDevice> search();

  /// Pairs [p]. The phone shows its own box for a PIN.
  Future<void> pair(PrinterDevice p);

  Future<PrinterDevice?> get chosen;
  Future<void> choose(PrinterDevice p);

  /// Bluetooth printers do not report missing paper, so success only means
  /// the data was sent.
  Future<void> send(PrinterDevice p, Uint8List bytes);
}

class BluetoothLabelPrinter implements LabelPrinter {
  static const _channel = MethodChannel('in.co.softland.aquacommunica/device');
  static const _found = EventChannel('in.co.softland.aquacommunica/printers');
  static const _s = FlutterSecureStorage();
  static const _key = 'aqua.printer';

  @override
  bool get supported => Platform.isAndroid;

  @override
  Future<void> prepare() async {
    if (await _channel.invokeMethod<bool>('allowBluetooth') != true) {
      throw const PrinterException(
        'Allow Nearby devices for this app to find the printer (Location on '
        'Android 11 and older). If you chose Don\'t allow, tap Open settings.',
        refused: true,
      );
    }
    if (await _channel.invokeMethod<bool>('bluetoothOn') != true) {
      throw const PrinterException('Turn Bluetooth on and try again.');
    }
  }

  @override
  Future<List<PrinterDevice>> paired() async => [
    for (final m in await _channel.invokeListMethod<Map>('paired') ?? const [])
      ?PrinterDevice.fromMap(m),
  ];

  @override
  Stream<PrinterDevice> search() => _found
      .receiveBroadcastStream()
      .map((m) => PrinterDevice.fromMap(m as Map))
      .where((p) => p != null)
      .map((p) => p!)
      .handleError(
        (Object e) => throw PrinterException(
          e is PlatformException && e.code == 'location_off'
              ? 'Turn on Location: this phone needs it to search for '
                    'Bluetooth devices.'
              : 'Could not search for printers. Please try again.',
        ),
      );

  @override
  Future<void> pair(PrinterDevice p) async {
    try {
      await _channel.invokeMethod<void>('pair', {'address': p.address});
    } on PlatformException {
      throw PrinterException(
        'Could not pair with ${p.name}. Check that it is switched on and that '
        'the PIN is right, then try again.',
      );
    }
  }

  @override
  Future<PrinterDevice?> get chosen async {
    final raw = await _s.read(key: _key);
    if (raw == null) return null;
    try {
      return PrinterDevice.fromMap(jsonDecode(raw) as Map);
    } on FormatException {
      return null;
    } on TypeError {
      // Stored value is not a JSON object: treat as no printer chosen.
      return null;
    }
  }

  @override
  Future<void> choose(PrinterDevice p) => _s.write(
    key: _key,
    value: jsonEncode({'address': p.address, 'name': p.name}),
  );

  @override
  Future<void> send(PrinterDevice p, Uint8List bytes) async {
    try {
      await _channel.invokeMethod<void>('print', {
        'address': p.address,
        'bytes': bytes,
      });
    } on PlatformException {
      throw PrinterException(
        'Could not print on ${p.name}. Check that it is switched on, near '
        'the phone and not connected to another phone.',
      );
    }
  }
}

final labelPrinterProvider = Provider<LabelPrinter>(
  (ref) => BluetoothLabelPrinter(),
);

/// Label rows, also shown on screen. Rows the server sent no value for are
/// left out. The secret code is shown on screen (the user writes it down by
/// hand) but never printed: pass [secret] false for the printed label.
List<(String, String)> identityRows(CreatedDevice d, {bool secret = true}) => [
  ('Serial number', d.serialNumber),
  ('Device type', deviceTypes[d.deviceType] ?? d.deviceType),
  ('Device UID', d.uid),
  if (d.uuid != null) ('UUID', d.uuid!),
  if (secret) ('Secret code', d.secretCode),
  ('Bluetooth name', d.bluetoothName),
  if (d.validFrom != null) ('Valid from', d.validFrom!),
  if (d.validTo != null) ('Valid until', d.validTo!),
];

/// [identityRows] of the current identity, when the device got it and, if it
/// was reset or replaced since, when that was.
List<(String, String)> deviceRows(GivenDevice g, {bool secret = true}) => [
  ...identityRows(g.identity, secret: secret),
  ('Set on', DateFormat('yyyy-MM-dd HH:mm').format(g.at)),
  if (g.end case final end?)
    (
      '${end.label} on',
      DateFormat('yyyy-MM-dd HH:mm').format(g.endedAt ?? g.at),
    ),
];

/// Characters on one line of 58 mm paper in the printer's normal font.
const labelColumns = 32;

/// ESC/POS bytes of the 2-inch printout: the current details, then the
/// previous ones when the device had any.
Uint8List labelBytes(GivenDevice g) {
  final out = BytesBuilder();
  void cmd(List<int> b) => out.add(b);
  // Printers start in their own code page: plain ASCII only. One '?' per
  // character (a surrogate pair is one character), so the widths below count
  // what the printer prints.
  String plain(String s) =>
      s.replaceAll(RegExp(r'[^\x20-\x7E]', unicode: true), '?');
  void line(String s) => out.add(ascii.encode('${plain(s)}\n'));

  final serial = plain(g.identity.serialNumber);
  cmd([0x1B, 0x40]); // reset
  cmd([0x1B, 0x61, 1]); // centre
  cmd([0x1B, 0x45, 1]); // bold
  line('AQUA COMMUNICA');
  // Large serial number; double width and height only when it still fits on
  // one line (16 characters), else normal size.
  cmd([0x1D, 0x21, serial.length <= labelColumns ~/ 2 ? 0x11 : 0x00]);
  line(serial);
  cmd([0x1D, 0x21, 0]);
  cmd([0x1B, 0x45, 0]);
  cmd([0x1B, 0x61, 0]); // left
  line('-' * labelColumns);
  void rows(Iterable<(String, String)> all) {
    for (final (rawTitle, rawValue) in all) {
      final title = plain(rawTitle);
      final value = plain(rawValue);
      final gap = labelColumns - title.length - value.length;
      if (gap > 0) {
        line('$title${' ' * gap}$value');
      } else {
        line('$title:');
        for (var i = 0; i < value.length; i += labelColumns) {
          final end = i + labelColumns;
          line(value.substring(i, end < value.length ? end : value.length));
        }
      }
    }
    line('-' * labelColumns);
  }

  final previous = g.previous;
  if (previous != null) line('CURRENT DETAILS');
  rows(deviceRows(g, secret: false).skip(1));
  if (previous != null) {
    line('PREVIOUS DETAILS (NOT VALID)');
    rows(identityRows(previous, secret: false));
  }
  cmd([0x1B, 0x64, 3]); // feed past the tear bar
  return out.toBytes();
}
