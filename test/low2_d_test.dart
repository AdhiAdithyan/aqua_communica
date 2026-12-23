// A Bluetooth pump command whose answer never comes: the pump state is read
// and reported, because the command may have gone through.
import 'dart:async';

import 'package:aqua_communica/ble/rx_frames.dart';
import 'package:aqua_communica/ble/rx_link.dart';
import 'package:aqua_communica/data/fake_aqua_api.dart';
import 'package:flutter_test/flutter_test.dart';

List<int> _le32(int v) => [
  v & 0xFF,
  v >> 8 & 0xFF,
  v >> 16 & 0xFF,
  v >> 24 & 0xFF,
];

List<int> _status({required bool running}) => [
  ...'AQRS'.codeUnits,
  1,
  3,
  running ? 2 : 0,
  0x0F,
  ..._le32(0x50000001),
  ..._le32(0x10000001),
  ..._le32(20),
  0,
  255,
  0,
  0,
  ...List.filled(8, 7),
];

/// Accepts the write and never answers. Optionally the status read after
/// the write fails.
class _SilentRx implements RxTransport {
  _SilentRx({this.failReadAfterWrite = false});

  final bool failReadAfterWrite;
  bool _written = false;
  bool _running = false;
  final _results = StreamController<List<int>>.broadcast();

  @override
  Future<List<int>> readStatusBytes() async {
    if (_written && failReadAfterWrite) throw StateError('link lost');
    return _status(running: _running);
  }

  @override
  Future<void> writeCommand(List<int> frame) async {
    _written = true;
    _running = true; // the pump started, the answer was lost
  }

  @override
  Stream<List<int>> get resultBytes => _results.stream;
}

class _SigningApi extends FakeAquaApi {
  @override
  Future<List<int>> bleCommandFrame(
    String rxUid, {
    required int cmd,
    int arg1 = 0,
    int arg2 = 0,
    required List<int> challenge,
    required String idempotencyKey,
  }) async => [
    ...'AQRC'.codeUnits,
    1,
    cmd,
    arg1,
    arg2,
    ..._le32(0x50000001),
    ...challenge,
    ...List.filled(12, 0),
  ];
}

void main() {
  test(
    'no answer after the command was sent: the pump state is reported',
    () async {
      await expectLater(
        runPumpCommand(
          _SilentRx(),
          _SigningApi(),
          RxCmd.pumpStart,
          timeout: const Duration(milliseconds: 50),
        ),
        throwsA(
          isA<TimeoutException>().having(
            (e) => e.message,
            'message',
            'No answer from the receiver. The pump is running.',
          ),
        ),
      );
    },
  );

  test('no answer and no status read: the plain timeout stands', () async {
    await expectLater(
      runPumpCommand(
        _SilentRx(failReadAfterWrite: true),
        _SigningApi(),
        RxCmd.pumpStart,
        timeout: const Duration(milliseconds: 50),
      ),
      throwsA(
        isA<TimeoutException>().having(
          (e) => e.message,
          'message',
          'No answer from the receiver',
        ),
      ),
    );
  });
}
