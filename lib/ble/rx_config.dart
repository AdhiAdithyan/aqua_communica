import 'dart:async';

import 'package:uuid/uuid.dart';

import '../data/aqua_api.dart';
import 'rx_frames.dart';
import 'rx_link.dart';

/// AQRC CONFIG (phone-device interface v0.9 section 2.2).
const rxCmdConfig = 0x03;

/// Receiver pump mode set by CONFIG: [6] mode bits, [7] pulse seconds.
class RxConfig {
  const RxConfig({
    this.startHold = false,
    this.stopUntilStart = false,
    this.pulseS = 2,
  });

  /// b0 START_HOLD: hold the start contact for the whole run.
  final bool startHold;

  /// b1 STOP_UNTIL_START: keep the stop contact closed until the next start.
  final bool stopUntilStart;

  /// Starter pulse length, 1–10 s.
  final int pulseS;

  int get modeBits => (startHold ? 1 : 0) | (stopUntilStart ? 2 : 0);

  bool get valid => pulseS >= 1 && pulseS <= 10;

  /// Read-back from an AQRA CONFIG result: [10] mode bits, [11] pulse.
  static RxConfig? fromResult(List<int> b) {
    if (b.length != 12 || b[5] != rxCmdConfig) return null;
    return RxConfig(
      startHold: b[10] & 1 != 0,
      stopUntilStart: b[10] & 2 != 0,
      pulseS: b[11],
    );
  }

  /// Current settings from a Profile read (characteristic 0004, 26 B):
  /// [0] source, [1] restart needed, [2–25] active body, whose [3] holds the
  /// mode bits and [14] the pulse. null when the read is not a version-1
  /// profile or the pulse is out of range.
  static RxConfig? fromProfile(List<int> b) {
    if (b.length != 26 || b[2] != 1) return null;
    final c = RxConfig(
      startHold: b[2 + 3] & 1 != 0,
      stopUntilStart: b[2 + 3] & 2 != 0,
      pulseS: b[2 + 14],
    );
    return c.valid ? c : null;
  }

  @override
  bool operator ==(Object other) =>
      other is RxConfig &&
      other.startHold == startHold &&
      other.stopUntilStart == stopUntilStart &&
      other.pulseS == pulseS;

  @override
  int get hashCode => Object.hash(startHold, stopUntilStart, pulseS);
}

/// Thrown when the Receiver saved settings other than the ones sent.
class RxConfigMismatch implements Exception {
  RxConfigMismatch(this.sent, this.readBack);
  final RxConfig sent;
  final RxConfig? readBack;
  @override
  String toString() => 'The receiver saved different settings – try again.';
}

/// CONFIG round trip, keyless like the pump flow: read STATUS -> server signs
/// with the challenge -> write unchanged -> wait AQRA -> compare the read-back.
/// On BAD_AUTH / BAD_CHALLENGE (4, 5) it reads STATUS again and retries once.
Future<(RxResult, RxConfig?)> runRxConfig(
  RxTransport t,
  AquaApi api,
  RxConfig c, {
  Duration timeout = const Duration(seconds: 5),
}) async {
  if (!c.valid) throw ArgumentError('Pulse must be 1–10 s.');
  final key = const Uuid().v4();
  for (var attempt = 0; ; attempt++) {
    final st = RxStatus.parse(await t.readStatusBytes());
    final frame = await api.bleCommandFrame(
      checkedRxUid(st.rxUid),
      cmd: rxCmdConfig,
      arg1: c.modeBits,
      arg2: c.pulseS,
      challenge: st.challenge,
      // A retry has a new challenge, so it is a new request.
      idempotencyKey: attempt == 0 ? key : const Uuid().v4(),
    );
    checkCommandFrame(frame, checkedRxUid(st.rxUid));
    // Only the CONFIG answer: a pump result (auto-stop, an earlier STOP)
    // can arrive on the same characteristic meanwhile.
    final rawF = firstWithin(
      t.resultBytes.where((v) => isResultFor(v, rxCmdConfig)),
      timeout,
      message: 'No answer from the receiver',
    );
    await writeAwaiting(t, frame, rawF);
    final List<int> raw;
    try {
      raw = await rawF;
    } on TimeoutException catch (e) {
      // The frame went out: the Receiver may have saved it. Its pump state is
      // not in STATUS, so say that the settings are unknown.
      throw TimeoutException(
        'No answer from the receiver. The settings may have been saved: read '
        'them again before you change them.',
        e.duration,
      );
    }
    final res = RxResult.parse(raw);
    if ((res.result == 4 || res.result == 5) && attempt == 0) continue;
    if (res.result != 0) return (res, null);
    final back = RxConfig.fromResult(raw);
    if (back != c) throw RxConfigMismatch(c, back);
    return (res, back);
  }
}
