import 'dart:convert';
import 'dart:typed_data';

import 'package:csv/csv.dart';
import 'package:excel/excel.dart';

import 'auth_repository.dart' show deviceTypes;

/// One device row from an imported CSV / Excel sheet (production line).
///
/// Columns, matched by header name (any case, spaces or underscores):
/// `serial_number`, `secret_code`, `device_type`, `uuid`, `device_uid`.
class ImportRow {
  ImportRow({
    required this.line,
    required this.serialNumber,
    required this.secretCode,
    required this.deviceType,
    required this.uuid,
    required this.deviceUid,
    this.error,
  });

  /// 1-based row number in the sheet (the header is row 1).
  final int line;
  final String serialNumber, secretCode;

  /// Server value (`transmitter`, `receiver`, ...) or the raw text when unknown.
  final String deviceType;
  final String uuid;

  /// The 8 hex digit UID the device uses on the air (server field `uid32`).
  final String deviceUid;

  /// Why this row cannot be sent; null when it is valid.
  final String? error;

  bool get valid => error == null;
}

class ImportResult {
  ImportResult(this.rows, {this.error});
  final List<ImportRow> rows;

  /// File-level problem (unreadable file, missing columns).
  final String? error;
}

const importColumns = [
  'serial_number',
  'secret_code',
  'device_type',
  'uuid',
  'device_uid',
];

final _uuidRe = RegExp(
  r'^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$',
);
final _uidRe = RegExp(r'^[0-9a-fA-F]{8}$');

/// 8-4-4-4-12 hex digits.
bool isDeviceUuid(String s) => _uuidRe.hasMatch(s);

/// 8 hex digits; all zeros and all ones are not device UIDs (server rule).
bool isDeviceUid(String s) =>
    _uidRe.hasMatch(s) && s != '00000000' && s.toUpperCase() != 'FFFFFFFF';

/// Device type from a key (`transmitter`), the form label (`Transmitter (TX)`)
/// or a short code (`TX`, `RX`, `GW`, `FR1`, `FR2`, `PC`).
String? parseDeviceType(String raw) {
  // "Receiver (RX)" -> "receiver": drop a bracketed note, spaces, _ - #.
  String key(String v) => v
      .toLowerCase()
      .replaceAll(RegExp(r'\(.*?\)'), '')
      .replaceAll(RegExp(r'[\s_\-#]+'), '');
  final s = key(raw);
  if (s.isEmpty) return null;
  for (final e in deviceTypes.entries) {
    if (s == key(e.key) || s == key(e.value)) return e.key;
  }
  return switch (s) {
    'tx' || 'transmitter' => 'transmitter',
    'rx' || 'receiver' => 'receiver',
    'gw' || 'gateway' => 'gateway',
    'fr1' || 'repeater1' || 'repeaterl1' || 'repeaterfr1' => 'repeater_l1',
    'fr2' || 'repeater2' || 'repeaterl2' || 'repeaterfr2' => 'repeater_l2',
    'pc' || 'pump' || 'pumpctrl' || 'pumpcontroller' => 'pump_controller',
    _ => null,
  };
}

/// Reads a picked file by its extension: `.csv` or `.xlsx` (first sheet).
ImportResult parseDeviceFile(String fileName, Uint8List bytes) {
  final name = fileName.toLowerCase();
  try {
    if (name.endsWith('.csv')) {
      return parseDeviceRows(
        Csv(skipEmptyLines: false)
            .decode(utf8.decode(bytes, allowMalformed: true)),
      );
    }
    if (name.endsWith('.xlsx')) {
      final book = Excel.decodeBytes(bytes);
      if (book.tables.isEmpty) {
        return ImportResult(const [], error: 'The workbook has no sheets.');
      }
      final sheet = book.tables.values.first;
      return parseDeviceRows([
        for (final r in sheet.rows) [for (final c in r) _cellText(c?.value)],
      ]);
    }
    return ImportResult(const [], error: 'Choose a .csv or .xlsx file.');
  } catch (e) {
    return ImportResult(const [], error: 'Could not read $fileName: $e');
  }
}

/// Text of a cell. A number cell becomes a [NumberCell]: Excel stores a
/// typed-in 0123 as the number 123, so the leading zero is already lost and
/// the row is flagged instead of registered with a wrong code.
Object _cellText(CellValue? v) => switch (v) {
  null => '',
  TextCellValue(:final value) => value.text ?? value.toString(),
  IntCellValue(:final value) => NumberCell('$value'),
  DoubleCellValue(:final value) => NumberCell(
    value == value.roundToDouble()
        ? value.toInt().toString()
        : value.toString(),
  ),
  _ => v.toString(),
};

/// A spreadsheet cell that held a number, not text.
class NumberCell {
  const NumberCell(this.text);
  final String text;
  @override
  String toString() => text;
}

/// Validates rows: header row first, then one device per row. Blank rows are skipped.
ImportResult parseDeviceRows(List<List<dynamic>> table) {
  String norm(Object? h) =>
      '${h ?? ''}'.trim().toLowerCase().replaceAll(RegExp(r'[\s\-]+'), '_');
  if (table.isEmpty) return ImportResult(const [], error: 'The file is empty.');
  final header = [for (final h in table.first) norm(h)];
  final col = {for (final c in importColumns) c: header.indexOf(c)};
  final missing = [
    for (final c in importColumns)
      if (col[c]! < 0) c,
  ];
  if (missing.isNotEmpty) {
    return ImportResult(
      const [],
      error:
          'Missing column${missing.length > 1 ? 's' : ''}: ${missing.join(', ')}. '
          'The first row must name: ${importColumns.join(', ')}.',
    );
  }

  bool isNumber(List<dynamic> r, String c) {
    final i = col[c]!;
    return i >= 0 && i < r.length && r[i] is NumberCell;
  }

  String cell(List<dynamic> r, String c) {
    final i = col[c]!;
    return i < 0 || i >= r.length ? '' : '${r[i] ?? ''}'.trim();
  }

  final rows = <ImportRow>[];
  final seen = <String>{}, seenUuids = <String>{}, seenUids = <String>{};
  for (var i = 1; i < table.length; i++) {
    final r = table[i];
    if (r.every((v) => '${v ?? ''}'.trim().isEmpty)) continue;
    final serial = cell(r, 'serial_number');
    final secret = cell(r, 'secret_code');
    final typeRaw = cell(r, 'device_type');
    final uuid = cell(r, 'uuid');
    final uid = cell(r, 'device_uid');
    final type = parseDeviceType(typeRaw);
    final error = serial.isEmpty
        ? 'Serial number is missing.'
        : serial.length > 100
        ? 'Serial number is longer than 100 characters.'
        : secret.isEmpty
        ? 'Secret code is missing.'
        : secret.length > 10
        ? 'Secret code is longer than 10 characters.'
        : isNumber(r, 'secret_code') || isNumber(r, 'serial_number')
        ? 'Serial number or secret code is stored as a number, so a leading '
              'zero may be lost. Format both columns as Text and type the '
              'values again.'
        : type == null
        ? 'Unknown device type "$typeRaw".'
        : uuid.isEmpty
        ? 'Device UUID is missing.'
        : !isDeviceUuid(uuid)
        ? 'Not a valid device UUID.'
        : uid.isEmpty
        ? 'Device UID is missing.'
        // Excel reads a typed 1000E004 as the number 10000000.
        : isNumber(r, 'device_uid')
        ? 'Device UID is stored as a number, so it may have changed. Format '
              'the column as Text and type the values again.'
        : !isDeviceUid(uid)
        ? 'Not a valid device UID (8 hex digits).'
        : !seen.add(serial)
        ? 'Serial number repeats an earlier row.'
        : !seenUuids.add(uuid.toLowerCase())
        ? 'Device UUID repeats an earlier row.'
        : !seenUids.add(uid.toUpperCase())
        ? 'Device UID repeats an earlier row.'
        : null;
    rows.add(
      ImportRow(
        line: i + 1,
        serialNumber: serial,
        secretCode: secret,
        deviceType: type ?? typeRaw,
        uuid: uuid,
        deviceUid: uid,
        error: error,
      ),
    );
  }
  if (rows.isEmpty) {
    return ImportResult(const [], error: 'No device rows below the header.');
  }
  return ImportResult(rows);
}
