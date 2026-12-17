import 'dart:convert';
import 'dart:typed_data';
import 'dart:ui' show Rect;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:share_plus/share_plus.dart';

import 'auth_repository.dart' show deviceTypes;
import 'given_devices.dart';

/// The Completed devices list as a CSV file for Excel, one row per device.
/// The secret code is left out: the file is made to be passed on.
Uint8List devicesCsv(List<GivenDevice> devices) {
  String time(DateTime? t) =>
      t == null ? '' : DateFormat('yyyy-MM-dd HH:mm').format(t);
  final rows = [
    [
      'Serial number',
      'Device type',
      'Device UID',
      'UUID',
      'Bluetooth name',
      'Valid from',
      'Valid until',
      'Set on',
      'Status',
      'Reset or replaced on',
      'Previous serial number',
    ],
    for (final g in devices)
      [
        g.identity.serialNumber,
        deviceTypes[g.identity.deviceType] ?? g.identity.deviceType,
        g.identity.uid,
        g.identity.uuid ?? '',
        g.identity.bluetoothName,
        g.identity.validFrom ?? '',
        g.identity.validTo ?? '',
        time(g.at),
        g.end?.label ?? 'Completed',
        time(g.endedAt),
        g.previous?.serialNumber ?? '',
      ],
  ];
  // The byte order mark tells Excel the file is UTF-8.
  return utf8.encode(
    '﻿${rows.map((r) => r.map(_cell).join(',')).join('\r\n')}\r\n',
  );
}

String _cell(String v) {
  if (RegExp(r'^(0\d+|\d+[eE]\d+)$').hasMatch(v)) {
    // Excel would read 1234E567 as a number and drop the zeros of 00012345.
    v = '="$v"';
  } else if (RegExp(r'^[=+\-@\t\r]').hasMatch(v)) {
    // Nothing else may run as a formula.
    v = "'$v";
  }
  return RegExp('[",\r\n]').hasMatch(v) ? '"${v.replaceAll('"', '""')}"' : v;
}

typedef ShareFile = Future<void> Function(
  String name,
  Uint8List bytes,
  Rect? origin,
);

/// Opens the phone's share sheet with a CSV file. `origin`: where the sheet
/// points to on an iPad.
final shareCsvProvider = Provider<ShareFile>(
  (ref) => (name, bytes, origin) async {
    await SharePlus.instance.share(
      ShareParams(
        files: [XFile.fromData(bytes, mimeType: 'text/csv')],
        fileNameOverrides: [name],
        sharePositionOrigin: origin,
      ),
    );
  },
);
