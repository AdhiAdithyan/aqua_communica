import 'package:aqua_communica/ble/rx_frames.dart';
import 'package:aqua_communica/ble/rx_link.dart' show parseStatusStream;
import 'package:flutter_test/flutter_test.dart';

List<int> le32(int v) => [
  v & 0xFF,
  v >> 8 & 0xFF,
  v >> 16 & 0xFF,
  v >> 24 & 0xFF,
];

List<int> status({
  int version = 1,
  int state = 3,
  int flags = 1,
  int relays = 0x13,
  int age = 42,
}) => [
  ...'AQRS'.codeUnits, version, state, flags, relays,
  ...le32(0x50000001), ...le32(0x10000001), ...le32(age),
  0x02, 255, 0x58, 0x02, // tx status, batt %, left 600 s
  1, 2, 3, 4, 5, 6, 7, 8,
];

void main() {
  test('AQRS v1 parses', () {
    final s = RxStatus.parse(status());
    expect(s.state, 'NORMAL');
    expect(s.rxUid, '50000001');
    expect(s.txUid, '10000001');
    expect(s.dataAgeS, 42);
    expect(s.battPct, isNull);
    expect(s.pumpLeftS, 600);
    expect(s.level, 50);
    expect(s.flow, isTrue);
    expect(s.challenge, [1, 2, 3, 4, 5, 6, 7, 8]);
  });

  test('AQRS rejects other versions and sizes', () {
    expect(
      () => RxStatus.parse(status(version: 2)),
      throwsA(isA<FrameException>()),
    );
    expect(
      () => RxStatus.parse(status().sublist(0, 31)),
      throwsA(isA<FrameException>()),
    );
  });

  test('a bad status notify is skipped; the stream goes on', () async {
    final raw = Stream<List<int>>.fromIterable([
      status(),
      status(version: 2), // bad version: skipped
      status().sublist(0, 31), // bad length: skipped
      status(state: 4),
    ]);
    final out = await parseStatusStream(raw).toList();
    expect(out, hasLength(2));
  });

  test('no fresh data gives null level and age', () {
    final s = RxStatus.parse(status(flags: 0, age: 0xFFFFFFFF, state: 4));
    expect(s.level, isNull);
    expect(s.dataAgeS, isNull);
    expect(s.state, 'COMM_LOSS');
  });

  test('AQRA parses', () {
    final r = RxResult.parse([...'AQRA'.codeUnits, 1, 1, 2, 0, 0, 0, 0, 0]);
    expect(r.command, RxCmd.pumpStart);
    expect(r.result, 2);
  });

  test('server frame check', () {
    final f = [
      ...'AQRC'.codeUnits,
      1,
      1,
      0,
      0,
      ...le32(0x50000001),
      ...List.filled(20, 0),
    ];
    expect(() => checkCommandFrame(f, '50000001'), returnsNormally);
    expect(
      () => checkCommandFrame(f, '50000002'),
      throwsA(isA<FrameException>()),
    );
  });

  test('a result answers its command, or a refusal with no command', () {
    List<int> aqra(int cmd, int res) => [
      ...'AQRA'.codeUnits,
      1,
      cmd,
      res,
      0,
      0,
      0,
      0,
      0,
    ];
    expect(isResultFor(aqra(RxCmd.pumpStart, 0), RxCmd.pumpStart), isTrue);
    // Another command's result (an auto-stop) is not this one's answer.
    expect(isResultFor(aqra(RxCmd.pumpStop, 0), RxCmd.pumpStart), isFalse);
    // A frame the Receiver could not read may name no command.
    expect(isResultFor(aqra(0, 3), RxCmd.pumpStart), isTrue);
    expect(isResultFor(aqra(0, 0), RxCmd.pumpStart), isFalse);
    expect(isResultFor([...aqra(1, 0), 0], RxCmd.pumpStart), isFalse);
  });
}
