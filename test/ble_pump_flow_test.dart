// Bluetooth pump flow (spec 16.4) against a fake Receiver and a fake signing
// server. No real key anywhere: the fake "MAC" is a dummy pattern.
import 'dart:async';

import 'package:aqua_communica/ble/rx_frames.dart';
import 'package:aqua_communica/ble/rx_link.dart';
import 'package:aqua_communica/core/api_error.dart';
import 'package:aqua_communica/data/fake_aqua_api.dart';
import 'package:aqua_communica/core/result_texts.dart';
import 'package:flutter_test/flutter_test.dart';

List<int> le32(int v) => [
  v & 0xFF,
  v >> 8 & 0xFF,
  v >> 16 & 0xFF,
  v >> 24 & 0xFF,
];

/// Receiver: checks the challenge, applies spec 16.4 rules, rotates challenge.
class FakeReceiver implements RxTransport {
  FakeReceiver({this.level = 50, this.fresh = true, this.silent = false});
  int level;
  bool fresh, running = false, stopping = false;

  /// Sends a STOP result before each answer (an earlier command's result).
  bool strayFirst = false;
  final bool silent;
  int _nonce = 1;
  final _results = StreamController<List<int>>.broadcast();
  final writes = <List<int>>[];
  static const uid = 0x50000001;

  List<int> get challenge => List.generate(8, (i) => (_nonce * 31 + i) & 0xFF);

  @override
  Future<List<int>> readStatusBytes() async {
    final relays = !fresh ? 0x0F : [0, 1, 3, 7, 15][level ~/ 25];
    return [
      ...'AQRS'.codeUnits,
      1,
      fresh ? 3 : 4,
      (fresh ? 1 : 0) | (running ? 2 : 0) | (stopping ? 4 : 0),
      relays,
      ...le32(uid),
      ...le32(0x10000001),
      ...le32(fresh ? 20 : 900),
      0,
      255,
      running ? 0x58 : 0,
      running ? 0x02 : 0,
      ...challenge,
    ];
  }

  @override
  Future<void> writeCommand(List<int> f) async {
    writes.add(f);
    if (silent) return;
    var res = 0;
    final ch = f.sublist(12, 20);
    if (String.fromCharCodes(f.sublist(0, 4)) != 'AQRC') {
      res = 7;
    } else if (f.sublist(8, 12).toString() != le32(uid).toString()) {
      res = 8;
    } else if (ch.toString() != challenge.toString()) {
      res = 5;
    } else if (f[5] == RxCmd.pumpStart) {
      res = !fresh
          ? 1
          : level == 100
          ? 2
          : stopping
          ? 3
          : 0;
      if (res == 0) running = true;
    } else if (f[5] == RxCmd.pumpStop) {
      res = running ? 0 : 6;
      if (res == 0) {
        running = false;
        stopping = true;
      }
    }
    _nonce++; // challenge changes after every command
    if (strayFirst) {
      scheduleMicrotask(
        () => _results.add([
          ...'AQRA'.codeUnits,
          1,
          RxCmd.pumpStop,
          6,
          0,
          0,
          0,
          0,
          0,
        ]),
      );
    }
    scheduleMicrotask(
      () => _results.add([
        ...'AQRA'.codeUnits,
        1,
        f[5],
        res,
        0,
        0x58,
        0x02,
        0,
        0,
      ]),
    );
  }

  @override
  Stream<List<int>> get resultBytes => _results.stream;
}

/// Server side of POST /devices/{rx}/ble-command, with a dummy MAC.
class SigningApi extends FakeAquaApi {
  final calls = <List<int>>[];
  bool stale = false;

  /// Signs the next N commands with an old challenge (slow network: the
  /// Receiver's challenge moved on while the server was signing).
  int staleTimes = 0;

  @override
  Future<List<int>> bleCommandFrame(
    String rxUid, {
    required int cmd,
    int arg1 = 0,
    int arg2 = 0,
    required List<int> challenge,
    required String idempotencyKey,
  }) async {
    expect(rxUid, '50000001');
    expect(idempotencyKey, isNotEmpty);
    calls.add(challenge);
    final old = stale || staleTimes > 0;
    if (staleTimes > 0) staleTimes--;
    final ch = old ? List.filled(8, 0) : challenge;
    return [
      ...'AQRC'.codeUnits,
      1,
      cmd,
      arg1,
      arg2,
      ...le32(0x50000001),
      ...ch,
      ...List.filled(12, 0xAA),
    ];
  }
}

void main() {
  test('START then STOP; challenge re-read each time', () async {
    final rx = FakeReceiver();
    final api = SigningApi();
    final (r1, s1) = await runPumpCommand(rx, api, RxCmd.pumpStart);
    expect(resultText(r1.result), 'OK');
    expect(s1.pumpRunning, isTrue);
    expect(s1.pumpLeftS, 600);
    final (r2, s2) = await runPumpCommand(rx, api, RxCmd.pumpStop);
    expect(resultText(r2.result), 'OK');
    expect(s2.pumpStopping, isTrue);
    expect(
      api.calls[0],
      isNot(api.calls[1]),
      reason: 'new challenge for each command',
    );
    expect(rx.writes.every((w) => w.length == 32), isTrue);
  });

  test('result texts from the Receiver rules', () async {
    final api = SigningApi();
    expect(
      resultText(
        (await runPumpCommand(
          FakeReceiver(level: 100),
          api,
          RxCmd.pumpStart,
        )).$1.result,
      ),
      'Tank is full',
    );
    expect(
      resultText(
        (await runPumpCommand(
          FakeReceiver(fresh: false),
          api,
          RxCmd.pumpStart,
        )).$1.result,
      ),
      'No fresh level data',
    );
    expect(
      resultText(
        (await runPumpCommand(FakeReceiver(), api, RxCmd.pumpStop)).$1.result,
      ),
      'Pump is not running',
    );
    final hold = FakeReceiver()..stopping = true;
    expect(
      resultText((await runPumpCommand(hold, api, RxCmd.pumpStart)).$1.result),
      'Pump is in stop hold, try later',
    );
  });

  test('stale challenge is rejected by the Receiver', () async {
    final api = SigningApi()..stale = true;
    final (r, _) = await runPumpCommand(FakeReceiver(), api, RxCmd.pumpStart);
    expect(resultText(r.result), 'Security check failed, try again');
  });

  test(
    'a challenge that moved on while signing is signed again once',
    () async {
      final api = SigningApi()..staleTimes = 1;
      final rx = FakeReceiver();
      final (r, st) = await runPumpCommand(rx, api, RxCmd.pumpStart);
      expect(r.result, 0);
      expect(api.calls, hasLength(2));
      expect(st.pumpRunning, isTrue);
    },
  );

  test('a result for another command is not taken as the answer', () async {
    // A STOP result (cmd 2, "not running") arrives before the START answer.
    final rx = FakeReceiver()..strayFirst = true;
    final (r, _) = await runPumpCommand(rx, SigningApi(), RxCmd.pumpStart);
    expect(r.result, 0);
  });

  test('no answer within 5 s -> timeout', () async {
    await expectLater(
      runPumpCommand(
        FakeReceiver(silent: true),
        SigningApi(),
        RxCmd.pumpStart,
        timeout: const Duration(milliseconds: 50),
      ),
      throwsA(isA<TimeoutException>()),
    );
  });

  test(
    'without the real server (demo data) Bluetooth control explains why',
    () async {
      await expectLater(
        runPumpCommand(FakeReceiver(), FakeAquaApi(), RxCmd.pumpStart),
        throwsA(
          isA<ApiError>().having(
            (e) => e.message,
            'message',
            contains('needs the real server'),
          ),
        ),
      );
    },
  );
}
