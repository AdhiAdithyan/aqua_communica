import 'dart:convert';

import 'package:crypto/crypto.dart';

/// Production configuration over Bluetooth (AQUA COMMUNICA, 17-12-2026):
/// text frames `$0` read, `$1` set, `$2` clear. Pure Dart, no Bluetooth here,
/// so the frames can be tested against the worked examples of the document.

const configServiceUuid = '843c5052-f215-4e9f-8ac9-a019bba5bb9b';
const configWriteUuid = '843c3001-f215-4e9f-8ac9-a019bba5bb9b';
const configReplyUuid = '843c3002-f215-4e9f-8ac9-a019bba5bb9b';

/// CRC32C (Castagnoli): polynomial 0x82F63B78 reflected, init and final XOR
/// 0xFFFFFFFF. CRC32C("123456789") = 0xE3069283. Not the ordinary CRC32.
int crc32c(List<int> bytes) {
  var c = 0xFFFFFFFF;
  for (final b in bytes) {
    c ^= b;
    for (var k = 0; k < 8; k++) {
      c = (c & 1) != 0 ? (c >> 1) ^ 0x82F63B78 : c >> 1;
    }
  }
  return c ^ 0xFFFFFFFF;
}

/// 8 hex capitals of the CRC32C over the ASCII bytes of [text].
String crcHex(String text) =>
    crc32c(ascii.encode(text)).toRadixString(16).padLeft(8, '0').toUpperCase();

/// `enc_uid` of the set frame: the UID XOR the first 4 bytes of
/// HMAC-SHA-256(secret bytes, serial text), 8 hex capitals.
String encryptUid({
  required String uid,
  required String secretHex,
  required String serial,
}) {
  final key = <int>[];
  for (var i = 0; i < secretHex.length; i += 2) {
    key.add(int.parse(secretHex.substring(i, i + 2), radix: 16));
  }
  final mac = Hmac(sha256, key).convert(ascii.encode(serial)).bytes;
  final pad = (mac[0] << 24) | (mac[1] << 16) | (mac[2] << 8) | mac[3];
  final real = int.parse(uid, radix: 16);
  return (real ^ pad).toRadixString(16).padLeft(8, '0').toUpperCase();
}

/// `$0,config_check#`
const configCheckFrame = r'$0,config_check#';

/// The fields of a `$1,config` frame. [licStart] and [licEnd] are UTC seconds.
class ConfigSet {
  const ConfigSet({
    required this.encUid,
    required this.serial,
    required this.name,
    required this.secret,
    required this.licStart,
    required this.licEnd,
    required this.flag,
    required this.setTime,
    this.proof,
  });
  final String encUid, serial, name, secret;
  final int licStart, licEnd, flag, setTime;

  /// The server's proof (24 capital hex), the field just before the CRC. Optional here; the
  /// app's `_setFrame` requires it before a frame is sent.
  final String? proof;
}

/// `$1,config,...,<checksum>#`: the checksum covers the text up to and
/// including the comma before it.
String configSetFrame(ConfigSet s) {
  final body =
      r'$1,config,'
      '${s.encUid},${s.serial},${s.name},${s.secret},'
      '${s.licStart},${s.licEnd},${s.flag},${s.setTime},';
  final text = s.proof == null ? body : '$body${s.proof},';
  return '$text${crcHex(text)}#';
}

/// `$2,config_clear,<uid>,<serial>,<checksum>#`
String configClearFrame({required String uid, required String serial}) {
  final body =
      r'$2,config_clear,'
      '$uid,$serial,';
  return '$body${crcHex(body)}#';
}

/// One reply frame: `$<cmd>,<status>[,fields...]#`.
class ConfigReply {
  const ConfigReply._(this.cmd, this.status, this.fields, this.checksumOk);

  final int cmd;
  final String status;

  /// The fields after the status. For `configured` and `cleared` the last one
  /// is the checksum and is not included here.
  final List<String> fields;

  /// False when a `configured` or `cleared` reply does not carry the checksum
  /// of its own text: the frame was damaged and should be asked again.
  final bool checksumOk;

  static ConfigReply parse(String text) {
    if (!text.startsWith(r'$') || !text.endsWith('#')) {
      throw FormatException('Not a configuration reply: $text');
    }
    final parts = text.substring(1, text.length - 1).split(',');
    if (parts.length < 2) throw FormatException('Short reply: $text');
    final cmd = int.tryParse(parts[0]);
    if (cmd == null) throw FormatException('Bad reply number: $text');
    final status = parts[1];
    var fields = parts.sublist(2);
    var ok = true;
    if (status == 'configured' || status == 'cleared') {
      if (fields.isEmpty) throw FormatException('No checksum: $text');
      final covered = text.substring(0, text.lastIndexOf(',') + 1);
      ok = crcHex(covered) == fields.last.toUpperCase();
      fields = fields.sublist(0, fields.length - 1);
    }
    return ConfigReply._(cmd, status, fields, ok);
  }
}

/// UTC seconds of the start of [date] (`yyyy-MM-dd`, India time) or, with
/// [endOfDay], of its last second.
int indiaDateToUtcSeconds(String date, {bool endOfDay = false}) {
  final d = DateTime.parse(date);
  final startUtc = DateTime.utc(
    d.year,
    d.month,
    d.day,
  ).subtract(const Duration(hours: 5, minutes: 30));
  final t = endOfDay
      ? startUtc.add(const Duration(days: 1, seconds: -1))
      : startUtc;
  return t.millisecondsSinceEpoch ~/ 1000;
}

/// India date (`yyyy-MM-dd`) of UTC seconds [utcSeconds].
String utcSecondsToIndiaDate(int utcSeconds) {
  final t = DateTime.fromMillisecondsSinceEpoch(
    utcSeconds * 1000,
    isUtc: true,
  ).add(const Duration(hours: 5, minutes: 30));
  String two(int v) => v.toString().padLeft(2, '0');
  return '${t.year.toString().padLeft(4, '0')}-${two(t.month)}-${two(t.day)}';
}
