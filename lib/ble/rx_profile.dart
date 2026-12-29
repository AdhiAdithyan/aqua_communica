import 'dart:async';

import 'package:uuid/uuid.dart';

import '../data/aqua_api.dart';
import 'rx_config.dart';
import 'rx_frames.dart';
import 'rx_link.dart';

/// AQRA command code of the profile write (server: "command 0x10").
const rxCmdProfile = 0x10;

/// The run limit (minutes) in a Profile read (26 B, characteristic 0004).
/// Bytes [2–25] are the profile body; body [15] is the auto-stop limit, so
/// the read's byte [17]. null when the read is not a version-1 profile or the
/// value is outside 1–60.
///
/// The read shows the **active** profile. A stored write is active only after
/// a restart, so right after a write this is still the old limit.
int? runLimitFromProfile(List<int> b) {
  if (b.length != 26 || b[2] != 1) return null;
  final m = b[2 + 15];
  return m >= 1 && m <= 60 ? m : null;
}

/// CRC-32 as zlib computes it (IEEE, reflected polynomial 0xEDB88320, init and
/// final XOR 0xFFFFFFFF). "123456789" -> 0xCBF43926. Not CRC-32C.
int crc32Ieee(List<int> data) {
  var crc = 0xFFFFFFFF;
  for (final b in data) {
    crc ^= b;
    for (var k = 0; k < 8; k++) {
      crc = (crc & 1) != 0 ? (crc >> 1) ^ 0xEDB88320 : crc >> 1;
    }
  }
  return crc ^ 0xFFFFFFFF;
}

/// The profile body (bytes [2–25]) with the pump mode and starter pulse of
/// [pump] in it: body [3] mode bits (other bits kept), body [14] pulse. The
/// body's checksum (body [20–23], CRC-32 of body [0–19], little-endian) is
/// made again, because the Receiver's server side refuses a wrong one.
List<int> profileBodyWith(List<int> profile, RxConfig pump) {
  if (!pump.valid) throw ArgumentError('Pulse must be 1–10 s.');
  final body = profile.sublist(2).toList();
  body[3] = (body[3] & ~3) | pump.modeBits;
  body[14] = pump.pulseS;
  final crc = crc32Ieee(body.sublist(0, 20));
  body[20] = crc & 0xFF;
  body[21] = (crc >> 8) & 0xFF;
  body[22] = (crc >> 16) & 0xFF;
  body[23] = (crc >> 24) & 0xFF;
  return body;
}

/// Writes the site's saved run limit to the Receiver, keyless like the pump
/// flow: read STATUS (challenge) and the profile -> server signs the profile
/// with the new limit -> write the frame unchanged -> wait for the RESULT
/// (command 0x10).
///
/// A result 0 means stored. The limit becomes active only after a restart
/// (see [restartRxReceiver]); the profile read does not show it before then,
/// so no read-back is compared here.
///
/// On BAD_AUTH / BAD_CHALLENGE (4, 5) it reads STATUS and the profile again
/// and retries once. Returns the RESULT.
Future<RxResult> runRxProfile(
  RxProfileTransport t,
  AquaApi api, {
  RxConfig? pump,
  Duration timeout = const Duration(seconds: 5),
}) async {
  final key = const Uuid().v4();
  for (var attempt = 0; ; attempt++) {
    final st = RxStatus.parse(await t.readStatusBytes());
    final profile = await t.readProfileBytes();
    if (profile == null || profile.length != 26 || profile[2] != 1) {
      throw FrameException(
        "The receiver's profile could not be read. Try again.",
      );
    }
    final (frame, _) = await api.bleProfileFrame(
      checkedRxUid(st.rxUid),
      profile: toHex(
        pump == null ? profile.sublist(2) : profileBodyWith(profile, pump),
      ),
      challenge: toHex(st.challenge),
      // A retry has a new challenge, so it is a new request.
      idempotencyKey: attempt == 0 ? key : const Uuid().v4(),
    );
    checkProfileFrame(frame, checkedRxUid(st.rxUid));

    // Only the profile answer: another result can arrive meanwhile.
    final rawF = firstWithin(
      t.resultBytes.where((v) => isResultFor(v, rxCmdProfile)),
      timeout,
      message: 'No answer from the receiver',
    );
    try {
      await t.writeProfile(frame);
    } catch (_) {
      rawF.ignore();
      rethrow;
    }
    final List<int> raw;
    try {
      raw = await rawF;
    } on TimeoutException catch (e) {
      // The frame went out: the Receiver may have stored it.
      throw TimeoutException(
        'No answer from the receiver. The run limit may have been saved: '
        'read the receiver again before you change it.',
        e.duration,
      );
    }
    final res = RxResult.parse(raw);
    if ((res.result == 4 || res.result == 5) && attempt == 0) continue;
    return res;
  }
}

/// Restarts the Receiver (AQRC command 48, [RxCmd.restart]), keyless: read
/// STATUS (challenge) -> server signs -> write unchanged -> wait for the
/// RESULT. The RESULT comes first; the Receiver restarts about 1 s later and
/// the link drops, so no read-back is done here.
///
/// The Receiver refuses with BUSY (3) while a pump pattern or an update is
/// running. The profile stays stored and the old limit stays active until a
/// restart is accepted (or the Receiver is power-cycled).
Future<RxResult> restartRxReceiver(
  RxTransport t,
  AquaApi api, {
  Duration timeout = const Duration(seconds: 5),
}) async {
  final key = const Uuid().v4();
  for (var attempt = 0; ; attempt++) {
    final st = RxStatus.parse(await t.readStatusBytes());
    final frame = await api.bleCommandFrame(
      checkedRxUid(st.rxUid),
      cmd: RxCmd.restart,
      challenge: st.challenge,
      idempotencyKey: attempt == 0 ? key : const Uuid().v4(),
    );
    checkCommandFrame(frame, checkedRxUid(st.rxUid));
    final rawF = firstWithin(
      t.resultBytes.where((v) => isResultFor(v, RxCmd.restart)),
      timeout,
      message: 'No answer from the receiver',
    );
    try {
      await t.writeCommand(frame);
    } catch (_) {
      rawF.ignore();
      rethrow;
    }
    final res = RxResult.parse(await rawF);
    if ((res.result == 4 || res.result == 5) && attempt == 0) continue;
    return res;
  }
}
