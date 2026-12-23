// Run-limit write (AQRP, profile characteristic 843c0004) and restart (AQRC 48)
// against fake Receivers and a fake signing server. No key: MACs are dummies.
import 'dart:async';

import 'package:aqua_communica/ble/rx_frames.dart';
import 'package:aqua_communica/ble/rx_link.dart';
import 'package:aqua_communica/ble/rx_profile.dart';
import 'package:aqua_communica/data/aqua_api.dart';
import 'package:aqua_communica/data/fake_aqua_api.dart';
import 'package:flutter_test/flutter_test.dart';

List<int> le32(int v) => [
  v & 0xFF,
  v >> 8 & 0xFF,
  v >> 16 & 0xFF,
  v >> 24 & 0xFF,
];

const _uid = 0x50000001;
const _challenge = [1, 2, 3, 4, 5, 6, 7, 8];

List<int> _status() => [
  ...'AQRS'.codeUnits,
  1,
  3,
  1,
  0,
  ...le32(_uid),
  ...le32(0x10000001),
  ...le32(20),
  0,
  255,
  0,
  0,
  ..._challenge,
];

/// AQRA, 12 bytes: magic, version, command [5], result [6].
List<int> _result(int cmd, int result) => [
  ...'AQRA'.codeUnits,
  1,
  cmd,
  result,
  0,
  0,
  0,
  0,
  0,
];

/// Profile read (26 B): [1] restart needed, body [15] = run limit at [17].
List<int> _profile(int active, {bool restartNeeded = false}) {
  final b = List<int>.filled(26, 0);
  b[1] = restartNeeded ? 1 : 0;
  b[2] = 1;
  b[2 + 15] = active;
  return b;
}

/// Receiver: the profile characteristic keeps the ACTIVE limit. A stored write
/// changes only the stored one; a restart makes it active (as the firmware
/// does at boot).
class FakeProfileReceiver implements RxProfileTransport {
  FakeProfileReceiver({this.active = 30, this.result = 0, this.silent = false});

  int active;
  int? stored;
  final int result;
  final bool silent;
  final writes = <List<int>>[];
  final _results = StreamController<List<int>>.broadcast();

  @override
  Future<List<int>> readStatusBytes() async => _status();

  @override
  Future<List<int>?> readProfileBytes() async =>
      _profile(active, restartNeeded: stored != null);

  @override
  Future<void> writeProfile(List<int> frame) async {
    writes.add(frame);
    if (silent) return;
    if (result == 0) stored = frame[20 + 15];
    _results.add(_result(rxCmdProfile, result));
  }

  /// The Receiver restarts: the stored profile becomes active.
  void restart() {
    if (stored != null) active = stored!;
    stored = null;
  }

  @override
  Stream<List<int>> get resultBytes => _results.stream;
}

/// Server: signs an AQRP frame writing [limit] (the body is the sent profile).
class FakeProfileApi extends FakeAquaApi {
  FakeProfileApi({this.limit = 45, this.uid = _uid});
  final int limit;
  final int uid;
  final calls = <String>[];

  @override
  Future<(List<int>, int)> bleProfileFrame(
    String rxUid, {
    required String profile,
    required String challenge,
    required String idempotencyKey,
  }) async {
    calls.add(profile);
    final body = fromHex(profile)..[15] = limit;
    final head = [
      ...'AQRP'.codeUnits,
      1,
      1,
      0,
      0,
      ...le32(uid),
      ...fromHex(challenge),
      ...body,
    ];
    return (
      [...head, ...List<int>.filled(12, 0xAB), ...List.filled(8, 0)],
      limit,
    );
  }
}

/// Server: signs an AQRC frame for any command and records the command.
class FakeCommandApi extends FakeAquaApi {
  final signed = <int>[];

  @override
  Future<List<int>> bleCommandFrame(
    String rxUid, {
    required int cmd,
    int arg1 = 0,
    int arg2 = 0,
    required List<int> challenge,
    required String idempotencyKey,
  }) async {
    signed.add(cmd);
    return [
      ...'AQRC'.codeUnits,
      1,
      cmd,
      arg1,
      arg2,
      ...le32(_uid),
      ...challenge,
      ...List<int>.filled(12, 0xCD),
    ];
  }
}

/// Receiver for the restart: answers each command write with [result].
class FakeRestartReceiver implements RxTransport {
  FakeRestartReceiver({this.result = 0});
  final int result;
  final writes = <List<int>>[];
  final _results = StreamController<List<int>>.broadcast();

  @override
  Future<List<int>> readStatusBytes() async => _status();

  @override
  Future<void> writeCommand(List<int> frame) async {
    writes.add(frame);
    _results.add(_result(frame[5], result));
  }

  @override
  Stream<List<int>> get resultBytes => _results.stream;
}

void main() {
  group('runLimitFromProfile', () {
    test('reads the run limit of a version 1 profile', () {
      expect(runLimitFromProfile(_profile(45)), 45);
    });

    test('rejects a value outside 1–60 and a non-version-1 profile', () {
      expect(runLimitFromProfile(_profile(0)), isNull);
      expect(runLimitFromProfile(_profile(61)), isNull);
      final v2 = _profile(30)..[2] = 2;
      expect(runLimitFromProfile(v2), isNull);
      expect(runLimitFromProfile([1, 2, 3]), isNull);
    });
  });

  group('runRxProfile', () {
    const quick = Duration(milliseconds: 200);

    test(
      'a stored write is success, even though the old limit is active',
      () async {
        final rx = FakeProfileReceiver(active: 30);

        final res = await runRxProfile(
          rx,
          FakeProfileApi(limit: 45),
          timeout: quick,
        );

        expect(res.result, 0);
        expect(rx.stored, 45);
        expect(
          rx.active,
          30,
          reason: 'the new limit is active only after restart',
        );
        expect(rx.writes, hasLength(1));
        expect(rx.writes.single, hasLength(64));
        expect(String.fromCharCodes(rx.writes.single.sublist(0, 4)), 'AQRP');
      },
    );

    test('after a restart the stored limit is the active one', () async {
      final rx = FakeProfileReceiver(active: 30);
      await runRxProfile(rx, FakeProfileApi(limit: 45), timeout: quick);

      rx.restart();

      expect(runLimitFromProfile(await rx.readProfileBytes() ?? []), 45);
    });

    test('a refused write returns the result and stores nothing', () async {
      final rx = FakeProfileReceiver(active: 30, result: 9);

      final res = await runRxProfile(
        rx,
        FakeProfileApi(limit: 45),
        timeout: quick,
      );

      expect(res.result, 9);
      expect(rx.stored, isNull);
      expect(rx.active, 30);
    });

    test('the profile sent to the server is the 24-byte body as hex', () async {
      final rx = FakeProfileReceiver(active: 30);
      final api = FakeProfileApi(limit: 45);

      await runRxProfile(rx, api, timeout: quick);

      expect(api.calls.single, hasLength(48));
    });

    test('BAD_CHALLENGE is signed again once, then succeeds', () async {
      final rx = _ChallengeRefusingReceiver(refusals: 1);
      final api = FakeProfileApi(limit: 45);

      final res = await runRxProfile(rx, api, timeout: quick);

      expect(res.result, 0);
      expect(api.calls, hasLength(2));
      expect(rx.writes, hasLength(2));
    });

    test('no answer says the limit may have been saved', () async {
      final rx = FakeProfileReceiver(silent: true);

      await expectLater(
        runRxProfile(
          rx,
          FakeProfileApi(),
          timeout: const Duration(milliseconds: 30),
        ),
        throwsA(
          isA<TimeoutException>().having(
            (e) => e.message,
            'message',
            contains('may have been saved'),
          ),
        ),
      );
    });

    test('a frame for another Receiver is refused before writing', () async {
      final rx = FakeProfileReceiver(active: 30);

      await expectLater(
        runRxProfile(rx, FakeProfileApi(uid: 0x50000009), timeout: quick),
        throwsA(isA<FrameException>()),
      );
      expect(rx.writes, isEmpty);
    });
  });

  group('restartRxReceiver', () {
    const quick = Duration(milliseconds: 200);

    test('sends command 48 and returns the RESULT', () async {
      final rx = FakeRestartReceiver(result: 0);
      final api = FakeCommandApi();

      final res = await restartRxReceiver(rx, api, timeout: quick);

      expect(res.result, 0);
      expect(api.signed, [RxCmd.restart]);
      expect(rx.writes.single[5], RxCmd.restart);
      expect(rx.writes.single, hasLength(32));
    });

    test('BUSY (3) is returned as the answer, not an error', () async {
      final rx = FakeRestartReceiver(result: 3);

      final res = await restartRxReceiver(rx, FakeCommandApi(), timeout: quick);

      expect(res.result, 3);
    });

    test('no answer is a timeout', () async {
      final rx = _SilentRestartReceiver();

      await expectLater(
        restartRxReceiver(
          rx,
          FakeCommandApi(),
          timeout: const Duration(milliseconds: 30),
        ),
        throwsA(isA<TimeoutException>()),
      );
    });
  });
}

/// First [refusals] answers are BAD_CHALLENGE (5), then OK.
class _ChallengeRefusingReceiver extends FakeProfileReceiver {
  _ChallengeRefusingReceiver({required this.refusals});
  int refusals;

  @override
  Future<void> writeProfile(List<int> frame) async {
    writes.add(frame);
    if (refusals > 0) {
      refusals--;
      _answer(5);
      return;
    }
    stored = frame[20 + 15];
    _answer(0);
  }

  final _out = StreamController<List<int>>.broadcast();
  void _answer(int r) => _out.add(_result(rxCmdProfile, r));

  @override
  Stream<List<int>> get resultBytes => _out.stream;
}

class _SilentRestartReceiver extends FakeRestartReceiver {
  _SilentRestartReceiver() : super(result: 0);

  @override
  Future<void> writeCommand(List<int> frame) async {
    writes.add(frame);
  }
}
