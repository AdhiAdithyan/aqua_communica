// Run-limit write (AQRP, profile characteristic 843c0004) against a fake
// Receiver and a fake signing server. No key: the MAC is a dummy pattern.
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

/// Profile read (26 B): [2] version 1, body [15] = run limit at read [17].
List<int> _profile(int limit) {
  final b = List<int>.filled(26, 0);
  b[2] = 1;
  b[2 + 15] = limit;
  return b;
}

/// Receiver: STATUS with a challenge, a profile, and RESULT notifications.
/// A write stores the body's run limit (or [storeLimit] when set) and answers
/// [result]; [silent] answers nothing; [challengeRefusals] first refuses with
/// BAD_CHALLENGE (5) that many times.
class FakeProfileReceiver implements RxProfileTransport {
  FakeProfileReceiver({
    this.limit = 30,
    this.result = 0,
    this.silent = false,
    this.storeLimit,
    this.challengeRefusals = 0,
  });

  int limit;
  final int result;
  final bool silent;
  final int? storeLimit;
  int challengeRefusals;
  final writes = <List<int>>[];
  final _results = StreamController<List<int>>.broadcast();

  List<int> get challenge => const [1, 2, 3, 4, 5, 6, 7, 8];

  @override
  Future<List<int>> readStatusBytes() async => [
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
    ...challenge,
  ];

  @override
  Future<List<int>?> readProfileBytes() async => _profile(limit);

  @override
  Future<void> writeProfile(List<int> frame) async {
    writes.add(frame);
    if (silent) return;
    var res = result;
    if (challengeRefusals > 0) {
      challengeRefusals--;
      res = 5;
    } else if (res == 0) {
      // The body is frame[20..43]; its run limit is body[15].
      limit = storeLimit ?? frame[20 + 15];
    }
    _results.add([...'AQRA'.codeUnits, 1, 0x10, res, 0, 0, 0, 0, 0]);
  }

  @override
  Stream<List<int>> get resultBytes => _results.stream;
}

/// Server: signs an AQRP frame for the given profile and challenge. The
/// frame's run limit is [limit]; [uid] can be another Receiver's.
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
    final body = fromHex(profile);
    final body2 = [...body];
    body2[15] = limit;
    final head = [
      ...'AQRP'.codeUnits,
      1,
      1,
      0,
      0,
      ...le32(uid),
      ...fromHex(challenge),
      ...body2,
    ];
    final frame = [
      ...head,
      ...List<int>.filled(12, 0xAB),
      ...List.filled(8, 0),
    ];
    return (frame, limit);
  }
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

    test('signs the site limit, writes it and reads it back', () async {
      final rx = FakeProfileReceiver(limit: 30);
      final api = FakeProfileApi(limit: 45);

      final (res, back) = await runRxProfile(rx, api, timeout: quick);

      expect(res.result, 0);
      expect(back, 45);
      expect(rx.limit, 45);
      expect(rx.writes, hasLength(1));
      expect(rx.writes.single, hasLength(64));
      expect(String.fromCharCodes(rx.writes.single.sublist(0, 4)), 'AQRP');
      // Only the body (read bytes 2–25) is sent to the server, as hex.
      expect(api.calls.single, toHex(_profile(30).sublist(2)));
    });

    test('a refused write returns the result and no read-back', () async {
      final rx = FakeProfileReceiver(limit: 30, result: 9);

      final (res, back) = await runRxProfile(
        rx,
        FakeProfileApi(limit: 45),
        timeout: quick,
      );

      expect(res.result, 9);
      expect(back, isNull);
      expect(rx.limit, 30);
    });

    test('BAD_CHALLENGE is signed again once, then succeeds', () async {
      final rx = FakeProfileReceiver(limit: 30, challengeRefusals: 1);
      final api = FakeProfileApi(limit: 45);

      final (res, back) = await runRxProfile(rx, api, timeout: quick);

      expect(res.result, 0);
      expect(back, 45);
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

    test('a different stored limit is reported, not accepted', () async {
      final rx = FakeProfileReceiver(limit: 30, storeLimit: 40);

      await expectLater(
        runRxProfile(rx, FakeProfileApi(limit: 45), timeout: quick),
        throwsA(isA<RxProfileMismatch>()),
      );
    });

    test('a frame for another Receiver is refused before writing', () async {
      final rx = FakeProfileReceiver(limit: 30);

      await expectLater(
        runRxProfile(rx, FakeProfileApi(uid: 0x50000009), timeout: quick),
        throwsA(isA<FrameException>()),
      );
      expect(rx.writes, isEmpty);
    });
  });
}
