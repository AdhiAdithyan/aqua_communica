// Review fixes: a RESULT whose status read fails, a CONFIG timeout message,
// and a saved identity keeping its licence window and replaced serial.
import 'dart:async';

import 'package:aqua_communica/ble/device_activation.dart';
import 'package:aqua_communica/ble/rx_config.dart';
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

List<int> _status({bool running = false}) => [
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

/// Signs like the server would (demo FakeAquaApi refuses to sign).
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

/// Answers each write at once with a RESULT for its command. After the write,
/// the status read fails when [failReadAfterWrite] is set.
class _AnsweringRx implements RxTransport {
  _AnsweringRx({this.failReadAfterWrite = false});
  final bool failReadAfterWrite;
  bool _written = false;
  final _results = StreamController<List<int>>.broadcast();

  @override
  Future<List<int>> readStatusBytes() async {
    if (_written && failReadAfterWrite) throw StateError('link lost');
    return _status();
  }

  @override
  Future<void> writeCommand(List<int> frame) async {
    _written = true;
    // AQRA: magic, version, command, result, then padding to 12 bytes.
    _results.add([...'AQRA'.codeUnits, 1, frame[5], 0, 0, 0, 0, 0, 0]);
  }

  @override
  Stream<List<int>> get resultBytes => _results.stream;
}

/// Accepts the write and never answers.
class _SilentRx implements RxTransport {
  final _results = StreamController<List<int>>.broadcast();

  @override
  Future<List<int>> readStatusBytes() async => _status();

  @override
  Future<void> writeCommand(List<int> frame) async {}

  @override
  Stream<List<int>> get resultBytes => _results.stream;
}

void main() {
  test('a RESULT is kept when the status read after it fails', () async {
    final (result, status) = await runPumpCommand(
      _AnsweringRx(failReadAfterWrite: true),
      _SigningApi(),
      RxCmd.pumpStart,
      timeout: const Duration(seconds: 2),
    );
    expect(result.result, 0);
    // The last known status stands in: no error reaches the user.
    expect(status.rxUid, RxStatus.parse(_status()).rxUid);
  });

  test('a CONFIG timeout says the settings may have been saved', () async {
    await expectLater(
      () => runRxConfig(
        _SilentRx(),
        _SigningApi(),
        const RxConfig(startHold: true),
        timeout: const Duration(milliseconds: 20),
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

  test('a saved identity keeps its licence window and replaced serial', () {
    final json = <String, dynamic>{
      'id': 7,
      'device_type': 'RX',
      'sl_no': 'SILRX0001',
      'uid': 'UID1',
      'secret_code': 'SECRET',
      'bt_name': 'SILRX0001',
      'validity_from': '2026-12-16',
      'validity_to': '2027-12-16',
      'lic_start': 1800000000,
      'lic_end': 1900000000,
      'replaces': 'SILRX0000',
    };
    final back = CreatedDevice.fromJson(CreatedDevice.fromJson(json).toJson());
    expect(back.licStart, 1800000000);
    expect(back.licEnd, 1900000000);
    expect(back.replaces, 'SILRX0000');
  });
}
