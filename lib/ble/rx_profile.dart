import 'dart:async';

import 'package:uuid/uuid.dart';

import '../data/aqua_api.dart';
import 'rx_frames.dart';
import 'rx_link.dart';

/// AQRA command code of the profile write (server: "command 0x10").
const rxCmdProfile = 0x10;

/// The run limit (minutes) in a Profile read (26 B, characteristic 0004).
/// Bytes [2–25] are the profile body; body [15] is the auto-stop limit, so
/// the read's byte [17]. null when the read is not a version-1 profile or the
/// value is outside 1–60.
int? runLimitFromProfile(List<int> b) {
  if (b.length != 26 || b[2] != 1) return null;
  final m = b[2 + 15];
  return m >= 1 && m <= 60 ? m : null;
}

/// Thrown when the Receiver saved a run limit other than the one signed.
class RxProfileMismatch implements Exception {
  RxProfileMismatch(this.sent, this.readBack);
  final int sent;
  final int? readBack;
  @override
  String toString() =>
      'The receiver saved a different run limit ($readBack min, not $sent min). '
      'Read it again and retry.';
}

/// Writes the site's saved run limit to the Receiver, keyless like the pump
/// flow: read STATUS (challenge) and the profile -> server signs the profile
/// with the new limit -> write the frame unchanged -> wait for the RESULT
/// (command 0x10) -> read the profile back and compare.
///
/// The server takes the limit from the site's saved setting, not from the app.
/// On BAD_AUTH / BAD_CHALLENGE (4, 5) it reads STATUS and the profile again
/// and retries once. Returns the RESULT and the read-back limit (null unless
/// the Receiver stored it).
Future<(RxResult, int?)> runRxProfile(
  RxProfileTransport t,
  AquaApi api, {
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
    final (frame, autoStopMin) = await api.bleProfileFrame(
      st.rxUid,
      profile: toHex(profile.sublist(2)),
      challenge: toHex(st.challenge),
      // A retry has a new challenge, so it is a new request.
      idempotencyKey: attempt == 0 ? key : const Uuid().v4(),
    );
    checkProfileFrame(frame, st.rxUid);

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
    if (res.result != 0) return (res, null);
    final after = await t.readProfileBytes();
    final back = after == null ? null : runLimitFromProfile(after);
    if (back != autoStopMin) throw RxProfileMismatch(autoStopMin, back);
    return (res, back);
  }
}
