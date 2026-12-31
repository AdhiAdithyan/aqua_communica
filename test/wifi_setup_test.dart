// Receiver Wi-Fi set-up (AQRW, command 0x11) against a fake Receiver and a
// fake signing server. No key anywhere: the frame is a dummy pattern.
import 'dart:async';

import 'package:aqua_communica/ble/rx_frames.dart';
import 'package:aqua_communica/ble/device_mapping.dart';
import 'package:aqua_communica/ble/rx_link.dart';
import 'package:aqua_communica/ble/wifi_setup.dart';
import 'package:aqua_communica/data/fake_aqua_api.dart';
import 'package:flutter_test/flutter_test.dart';

List<int> le32(int v) => [
  v & 0xFF,
  v >> 8 & 0xFF,
  v >> 16 & 0xFF,
  v >> 24 & 0xFF,
];

/// A 178-byte AQRW frame for [uid] (dummy body).
List<int> wifiFrame(int uid, {int len = 178, String magic = 'AQRW'}) => [
  ...magic.codeUnits,
  1,
  0,
  ...le32(uid),
  ...List.filled(len - 10, 0),
];

/// Receiver over Bluetooth: STATUS with a challenge, and a Wi-Fi write that
/// answers with the next code from [answers] (0 = saved), or stays silent.
class FakeWifiReceiver implements RxWifiTransport {
  FakeWifiReceiver({
    this.uid = 0x50000001,
    this.answers = const [0],
    this.silent = false,
  });
  final int uid;
  final List<int> answers;
  final bool silent;
  int _nonce = 1;
  int _writes = 0;
  final _results = StreamController<List<int>>.broadcast();
  final writes = <List<int>>[];

  List<int> get challenge => List.generate(8, (i) => (_nonce * 17 + i) & 0xFF);

  @override
  Future<List<int>> readStatusBytes() async => [
    ...'AQRS'.codeUnits,
    1,
    3,
    1,
    0,
    ...le32(uid),
    ...le32(0x10000001),
    ...le32(20),
    0,
    255,
    0,
    0,
    ...challenge,
  ];

  @override
  Future<void> writeWifi(List<int> frame) async {
    writes.add(frame);
    final code =
        answers[_writes < answers.length ? _writes : answers.length - 1];
    _writes++;
    _nonce++; // the challenge moves on after every write
    if (silent) return;
    scheduleMicrotask(
      () => _results.add([
        ...'AQRA'.codeUnits,
        1,
        rxCmdWifi,
        code,
        0,
        0,
        0,
        0,
        0,
      ]),
    );
  }

  @override
  Stream<List<int>> get resultBytes => _results.stream;
}

/// Server side of POST /devices/{rx}/ble-wifi: records the calls and answers
/// with a 178-byte frame. [frameFor] can build a wrong frame.
class WifiApi extends FakeAquaApi {
  WifiApi({this.frameFor, this.peer = '50000002'});
  final List<int> Function(String rxUid)? frameFor;
  final String peer;
  final calls =
      <({String rxUid, String ssid, String key, List<int> challenge})>[];

  @override
  Future<(List<int>, String)> bleWifiFrame(
    String rxUid, {
    required List<int> challenge,
    required String ssid,
    required String password,
    required String ip,
    required String mask,
    required String router,
    required String peerIp,
    required int port,
    required String idempotencyKey,
  }) async {
    calls.add((
      rxUid: rxUid,
      ssid: ssid,
      key: idempotencyKey,
      challenge: challenge,
    ));
    final f = frameFor?.call(rxUid) ?? wifiFrame(0x50000001);
    return (f, peer);
  }
}

const _good = WifiSettings(
  ssid: 'Home WiFi',
  password: 'secret123',
  ip: '192.168.1.60',
  mask: '255.255.255.0',
  router: '192.168.1.1',
  peerIp: '192.168.1.61',
  port: 5005,
);

void main() {
  group('runWifiSetup', () {
    test(
      'signs with the challenge, writes the frame unchanged, reads saved',
      () async {
        final rx = FakeWifiReceiver();
        final api = WifiApi();
        final shown = await _challengeOf(rx); // the challenge in STATUS now
        final (res, peer) = await runWifiSetup(rx, api, _good);

        expect(res.result, 0);
        expect(res.command, rxCmdWifi);
        expect(peer, '50000002');
        expect(api.calls, hasLength(1));
        expect(api.calls.single.rxUid, '50000001');
        expect(api.calls.single.ssid, 'Home WiFi');
        expect(api.calls.single.challenge, shown);
        expect(rx.writes, hasLength(1));
        expect(rx.writes.single, hasLength(178));
        expect(rx.writes.single, wifiFrame(0x50000001));
      },
    );

    test('a refusal (11) is returned as the answer', () async {
      final rx = FakeWifiReceiver(answers: [11]);
      final (res, _) = await runWifiSetup(rx, WifiApi(), _good);
      expect(res.result, 11);
      expect(wifiResultText(res.result), contains('refused the Wi-Fi'));
    });

    test('BAD_CHALLENGE (5) is signed once more, as a new request', () async {
      final rx = FakeWifiReceiver(answers: [5, 0]);
      final api = WifiApi();
      final (res, _) = await runWifiSetup(rx, api, _good);

      expect(res.result, 0);
      expect(api.calls, hasLength(2));
      expect(api.calls[0].key, isNot(api.calls[1].key));
      expect(rx.writes, hasLength(2));
    });

    test(
      'a second BAD_CHALLENGE is returned, not signed a third time',
      () async {
        final rx = FakeWifiReceiver(answers: [5, 5]);
        final api = WifiApi();
        final (res, _) = await runWifiSetup(rx, api, _good);
        expect(res.result, 5);
        expect(api.calls, hasLength(2));
      },
    );

    test(
      'a frame for another Receiver is refused and nothing is written',
      () async {
        final rx = FakeWifiReceiver();
        final api = WifiApi(frameFor: (_) => wifiFrame(0x50000099));
        await expectLater(
          runWifiSetup(rx, api, _good),
          throwsA(isA<FrameException>()),
        );
        expect(rx.writes, isEmpty);
      },
    );

    test('a frame with the wrong magic or length is refused', () async {
      for (final bad in [
        wifiFrame(0x50000001, magic: 'AQRC'),
        wifiFrame(0x50000001, len: 177),
      ]) {
        final rx = FakeWifiReceiver();
        final api = WifiApi(frameFor: (_) => bad);
        await expectLater(
          runWifiSetup(rx, api, _good),
          throwsA(isA<FrameException>()),
        );
        expect(rx.writes, isEmpty);
      }
    });

    test('a blank Receiver (UID 0) is not signed at all', () async {
      final rx = FakeWifiReceiver(uid: 0);
      final api = WifiApi();
      await expectLater(
        runWifiSetup(rx, api, _good),
        throwsA(isA<MappingException>()),
      );
      expect(api.calls, isEmpty);
      expect(rx.writes, isEmpty);
    });

    test(
      'no answer from the Receiver says the settings may not be saved',
      () async {
        final rx = FakeWifiReceiver(silent: true);
        await expectLater(
          runWifiSetup(
            rx,
            WifiApi(),
            _good,
            timeout: const Duration(milliseconds: 50),
          ),
          throwsA(
            isA<TimeoutException>().having(
              (e) => e.message,
              'message',
              contains('may or may not be saved'),
            ),
          ),
        );
      },
    );
  });

  group('WifiSettings.problem', () {
    test('the good settings pass', () {
      expect(_good.problem, isNull);
    });

    test('the name counts UTF-8 bytes (1 to 32)', () {
      // 17 × 'é' is 17 characters but 34 bytes.
      final long = WifiSettings(
        ssid: 'é' * 17,
        password: 'secret123',
        ip: '',
        mask: '',
        router: '',
        peerIp: '',
        port: 5005,
      );
      expect(long.problem, isNotNull);
      expect(
        WifiSettings(
          ssid: '',
          password: 'secret123',
          ip: '',
          mask: '',
          router: '',
          peerIp: '',
          port: 5005,
        ).problem,
        isNotNull,
      );
    });

    test('the password is 8 to 63 plain characters', () {
      WifiSettings pw(String p) => WifiSettings(
        ssid: 'n',
        password: p,
        ip: '',
        mask: '',
        router: '',
        peerIp: '',
        port: 5005,
      );
      expect(pw('1234567').problem, isNotNull);
      expect(pw('12345678').problem, isNull);
      expect(pw('a' * 63).problem, isNull);
      expect(pw('a' * 64).problem, isNotNull);
      expect(pw('abc\tdefgh').problem, isNotNull);
    });

    test('the port is 1024 to 65535', () {
      WifiSettings p(int port) => WifiSettings(
        ssid: 'n',
        password: 'secret123',
        ip: '',
        mask: '',
        router: '',
        peerIp: '',
        port: port,
      );
      expect(p(1023).problem, isNotNull);
      expect(p(1024).problem, isNull);
      expect(p(65535).problem, isNull);
      expect(p(65536).problem, isNotNull);
    });
  });

  test('result texts: saved, refused, other codes', () {
    expect(wifiResultText(0), startsWith('Wi-Fi settings saved'));
    expect(wifiResultText(11), contains('Check the name'));
    expect(
      wifiResultText(12),
      'This Receiver firmware does not support that command.',
    );
  });
}

/// The challenge the receiver shows now (the next status read).
Future<List<int>> _challengeOf(FakeWifiReceiver rx) async =>
    RxStatus.parse(await rx.readStatusBytes()).challenge;
