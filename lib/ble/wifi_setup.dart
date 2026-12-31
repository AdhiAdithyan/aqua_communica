import 'dart:async';
import 'dart:convert';

import 'package:uuid/uuid.dart';

import '../core/result_texts.dart';
import '../data/aqua_api.dart';
import 'rx_frames.dart';
import 'rx_link.dart';

/// AQRC Wi-Fi write (firmware AM_CMD_WIFI_WRITE): the AQRW frame goes to
/// 843c0007 and the RESULT answers with command 0x11.
const rxCmdWifi = 0x11;

/// The Wi-Fi settings a Receiver takes (the server's ble-wifi body). The
/// password is used for one signed frame and is not kept.
class WifiSettings {
  const WifiSettings({
    required this.ssid,
    required this.password,
    required this.ip,
    required this.mask,
    required this.router,
    required this.peerIp,
    required this.port,
  });

  final String ssid;
  final String password;

  /// The Receiver's own address, and the Gateway's address (the other end).
  final String ip, peerIp;
  final String mask, router;
  final int port;

  /// Client-side checks that match the server's: the server has the last word.
  /// Returns the first problem as a message for the user, or null.
  String? get problem {
    final name = utf8.encode(ssid).length; // the Receiver counts bytes
    if (name < 1 || name > 32 || ssid.contains('\u0000')) {
      return 'The Wi-Fi name must be 1 to 32 bytes.';
    }
    if (password.length < 8 ||
        password.length > 63 ||
        password.codeUnits.any((c) => c < 0x20 || c > 0x7E)) {
      return 'The Wi-Fi password must be 8 to 63 plain characters.';
    }
    if (port < 1024 || port > 65535) {
      return 'The port must be 1024 to 65535.';
    }
    return null;
  }
}

/// Wi-Fi round trip, keyless like the pump flow: read STATUS -> server signs
/// with the challenge -> write unchanged -> wait AQRA (command 0x11). On BAD_AUTH
/// or BAD_CHALLENGE (4, 5) it reads STATUS again and signs once more. Returns
/// the RESULT and the Gateway UID the server used as the other end.
Future<(RxResult, String)> runWifiSetup(
  RxWifiTransport t,
  AquaApi api,
  WifiSettings s, {
  Duration timeout = const Duration(seconds: 8),
}) async {
  final key = const Uuid().v4();
  for (var attempt = 0; ; attempt++) {
    final st = RxStatus.parse(await t.readStatusBytes());
    final uid = checkedRxUid(st.rxUid);
    final (frame, peer) = await api.bleWifiFrame(
      uid,
      challenge: st.challenge,
      ssid: s.ssid,
      password: s.password,
      ip: s.ip,
      mask: s.mask,
      router: s.router,
      peerIp: s.peerIp,
      port: s.port,
      // A retry has a new challenge, so it is a new request.
      idempotencyKey: attempt == 0 ? key : const Uuid().v4(),
    );
    checkWifiFrame(frame, uid);

    // Only the Wi-Fi answer: a pump result can arrive on the same characteristic.
    final resultF = firstWithin(
      t.resultBytes.where((v) => isResultFor(v, rxCmdWifi)).map(RxResult.parse),
      timeout,
      message: 'No answer from the receiver',
    );
    try {
      await t.writeWifi(frame);
    } catch (_) {
      resultF.ignore(); // nobody awaits it: its timeout must not surface
      rethrow;
    }
    final RxResult res;
    try {
      res = await resultF;
    } on TimeoutException catch (e) {
      // The frame went out: the Receiver may have saved it. STATUS does not
      // show the Wi-Fi settings, so say that they are unknown.
      throw TimeoutException(
        'No answer from the receiver. The Wi-Fi settings may or may not be '
        'saved: send them again to be sure.',
        e.duration,
      );
    }
    if ((res.result == 4 || res.result == 5) && attempt == 0) continue;
    return (res, peer);
  }
}

/// What the Receiver's answer to the Wi-Fi write means.
String wifiResultText(int code) => switch (code) {
  0 => 'Wi-Fi settings saved on the receiver.',
  11 =>
    'The receiver refused the Wi-Fi settings. Check the name, password and '
        'addresses.',
  _ => receiverResultText(code, cmd: rxCmdWifi, settings: true),
};
