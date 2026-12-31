/// Receiver Bluetooth frames, spec v1.1 section 16.
library;

import 'dart:typed_data';

import 'device_mapping.dart';

class FrameException implements Exception {
  FrameException(this.message);
  final String message;
  @override
  String toString() => message;
}

int _u32(List<int> b, int o) =>
    b[o] | b[o + 1] << 8 | b[o + 2] << 16 | b[o + 3] << 24;
String _uidHex(int v) => v.toRadixString(16).padLeft(8, '0').toUpperCase();

const rxStates = [
  'BOOT_SAFE',
  'UNPROVISIONED',
  'WAIT_FRESH',
  'NORMAL',
  'COMM_LOSS',
  'SENSOR_FAULT',
  'STORAGE_FAULT',
  'OTA',
  'RETIRED',
];

/// AQRS, 32 bytes. Only version 1 is handled (spec 16.1).
class RxStatus {
  RxStatus._(this.raw);
  final Uint8List raw;

  factory RxStatus.parse(List<int> b) {
    if (b.length != 32) {
      throw FrameException('STATUS must be 32 bytes, got ${b.length}');
    }
    if (String.fromCharCodes(b.sublist(0, 4)) != 'AQRS') {
      throw FrameException('STATUS magic is not AQRS');
    }
    if (b[4] != 1) {
      throw FrameException(
        'Receiver status version ${b[4]} is not supported; update the app',
      );
    }
    return RxStatus._(Uint8List.fromList(b));
  }

  int get stateCode => raw[5];
  String get state =>
      stateCode < rxStates.length ? rxStates[stateCode] : 'UNKNOWN($stateCode)';
  bool get fresh => raw[6] & 1 != 0;
  bool get pumpRunning => raw[6] & 2 != 0;
  bool get pumpStopping => raw[6] & 4 != 0;
  bool get storageFault => raw[6] & 8 != 0;
  int get relays => raw[7];
  String get rxUid => _uidHex(_u32(raw, 8));
  String get txUid => _uidHex(_u32(raw, 12));

  /// null = no fresh record since boot.
  int? get dataAgeS {
    final v = _u32(raw, 16);
    return v == 0xFFFFFFFF ? null : v;
  }

  int get txStatusByte => raw[20];
  int? get battPct => raw[21] == 255 ? null : raw[21];
  int get pumpLeftS => raw[22] | raw[23] << 8;
  List<int> get challenge => raw.sublist(24, 32);

  /// Level from relays while fresh (R1..R4 = 25..100 %).
  int? get level {
    if (!fresh) return null;
    if (relays & 8 != 0) return 100;
    if (relays & 4 != 0) return 75;
    if (relays & 2 != 0) return 50;
    if (relays & 1 != 0) return 25;
    return 0;
  }

  bool get flow => relays & 0x10 != 0;
}

/// AQRA, 12 bytes (spec 16.3).
class RxResult {
  RxResult._(this.command, this.result, this.pumpLeftS);
  final int command, result, pumpLeftS;

  factory RxResult.parse(List<int> b) {
    if (b.length != 12) {
      throw FrameException('RESULT must be 12 bytes, got ${b.length}');
    }
    if (String.fromCharCodes(b.sublist(0, 4)) != 'AQRA') {
      throw FrameException('RESULT magic is not AQRA');
    }
    return RxResult._(b[5], b[6], b[8] | b[9] << 8);
  }
}

/// Whether the AQRA frame [v] answers command [cmd]. A frame the Receiver
/// could not read (BAD_FRAME, checked before anything else) may carry no
/// command in [5], so a refusal with command 0 counts as this command's
/// answer. Results of other commands (an auto-stop, an earlier STOP) do not.
bool isResultFor(List<int> v, int cmd) =>
    v.length == 12 &&
    String.fromCharCodes(v.sublist(0, 4)) == 'AQRA' &&
    (v[5] == cmd || (v[5] == 0 && v[6] != 0));

/// Whether the Receiver refused a restart as a frame it could not read: a
/// firmware older than 1.2.1 answers BAD_FRAME, which carries no command
/// (command 0) in the RESULT.
bool isRestartUnsupported(RxResult r) => r.command == 0;

/// AQRC command codes (spec 16.2).
abstract final class RxCmd {
  static const pumpStart = 0x01;
  static const pumpStop = 0x02;

  /// Restart the Receiver (signed by the server; writer roles only).
  static const restart = 0x30;
}

/// Light sanity check on a server-built AQRP profile frame (64 bytes, spec
/// firmware 1.2.1 aqua_mgmt.h): magic, then the Receiver UID at [8–11].
void checkProfileFrame(List<int> f, String rxUid) {
  if (f.length != 64 || String.fromCharCodes(f.sublist(0, 4)) != 'AQRP') {
    throw FrameException('Server frame is not an AQRP profile');
  }
  if (_uidHex(_u32(f, 8)) != rxUid.toUpperCase()) {
    throw FrameException('Server frame is for another receiver');
  }
}

/// Light sanity check on a server-built frame before writing it unchanged.
void checkCommandFrame(List<int> f, String rxUid) {
  if (f.length != 32 || String.fromCharCodes(f.sublist(0, 4)) != 'AQRC') {
    throw FrameException('Server frame is not an AQRC command');
  }
  if (_uidHex(_u32(f, 8)) != rxUid.toUpperCase()) {
    throw FrameException('Server frame is for another receiver');
  }
}

/// Length of the signed Wi-Fi settings frame (AQRW, server ble_setup.py).
const wifiFrameLen = 178;

/// Light sanity check on a server-built Wi-Fi frame before writing it
/// unchanged: 178 bytes, magic AQRW, the Receiver's UID at [6–9].
void checkWifiFrame(List<int> f, String rxUid) {
  if (f.length != wifiFrameLen ||
      String.fromCharCodes(f.sublist(0, 4)) != 'AQRW') {
    throw FrameException('Server frame is not an AQRW Wi-Fi frame');
  }
  if (_uidHex(_u32(f, 6)) != rxUid.toUpperCase()) {
    throw FrameException('Server frame is for another receiver');
  }
}

/// A11: a blank Receiver reports UID 0 in its status frame. It has no number,
/// so no signed command is made for it.
String checkedRxUid(String uid) {
  if (uid == '00000000') {
    throw const MappingException(
      'This Receiver is not configured yet. Configure it in Give Life first.',
    );
  }
  return uid;
}
