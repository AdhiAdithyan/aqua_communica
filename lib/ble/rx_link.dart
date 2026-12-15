import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_blue_plus/flutter_blue_plus.dart';
import 'package:uuid/uuid.dart';

import '../core/config.dart';
import '../data/aqua_api.dart';
import 'rx_frames.dart';

/// What the pump flow needs from a Receiver. [RxLink] is the Bluetooth one;
/// tests use a fake device.
abstract class RxTransport {
  Future<List<int>> readStatusBytes();
  Future<void> writeCommand(List<int> frame);

  /// RESULT notifications (12-byte AQRA frames).
  Stream<List<int>> get resultBytes;
}

/// Pump command round trip (spec 16.4), keyless:
/// read STATUS -> server signs with the challenge -> write frame unchanged ->
/// wait RESULT (5 s) -> read STATUS again (the challenge changes).
Future<(RxResult, RxStatus)> runPumpCommand(
  RxTransport t,
  AquaApi api,
  int cmd, {
  Duration timeout = const Duration(seconds: 5),
}) async {
  final before = RxStatus.parse(await t.readStatusBytes());
  final frame = await api.bleCommandFrame(
    before.rxUid,
    cmd: cmd,
    challenge: before.challenge,
    idempotencyKey: const Uuid().v4(),
  );
  checkCommandFrame(frame, before.rxUid);

  // Only the answer to this command: another result (an auto-stop, a CONFIG)
  // can arrive on the same characteristic meanwhile.
  final resultF = t.resultBytes
      .where(
        (v) =>
            v.length == 12 &&
            String.fromCharCodes(v.sublist(0, 4)) == 'AQRA' &&
            v[5] == cmd,
      )
      .map(RxResult.parse)
      .first
      .timeout(
        timeout,
        onTimeout: () => throw TimeoutException('No answer from the receiver'),
      );
  await writeAwaiting(t, frame, resultF);
  final result = await resultF;
  final after = RxStatus.parse(await t.readStatusBytes());
  return (result, after);
}

/// Writes [frame] while [answer] (already listening, so a fast notify is not
/// missed) waits for the result. If the write fails nobody will await
/// [answer]: its later timeout is silenced so it is not an uncaught error.
Future<void> writeAwaiting(
  RxTransport t,
  List<int> frame,
  Future<Object?> answer,
) async {
  try {
    await t.writeCommand(frame);
  } catch (_) {
    answer.ignore();
    rethrow;
  }
}

/// Receiver phone service over Bluetooth (spec v1.1 section 16).
class RxLink implements RxTransport {
  RxLink(this.device);
  final BluetoothDevice device;

  static final service = Guid('843c86a9-f215-4e9f-8ac9-a019bba5bb9b');
  static final _status = Guid('843c0001-f215-4e9f-8ac9-a019bba5bb9b');
  static final _command = Guid('843c0002-f215-4e9f-8ac9-a019bba5bb9b');
  static final _result = Guid('843c0003-f215-4e9f-8ac9-a019bba5bb9b');
  static final _profile = Guid('843c0004-f215-4e9f-8ac9-a019bba5bb9b');
  static const namePrefix = 'AQRX-';

  BluetoothCharacteristic? _st, _cmd, _res, _prof;

  Future<void> connect() async {
    await device.connect(license: AppConfig.bleLicense, mtu: null);
    if (defaultTargetPlatform == TargetPlatform.android) {
      await device.requestMtu(247);
    }
    final services = await device.discoverServices();
    final s = services.firstWhere(
      (x) => x.uuid == service,
      orElse: () =>
          throw FrameException('This device has no AQUA receiver service'),
    );
    BluetoothCharacteristic c(Guid g) =>
        s.characteristics.firstWhere((x) => x.uuid == g);
    _st = c(_status);
    _cmd = c(_command);
    _res = c(_result);
    // Profile (0004) is optional: older firmware may not expose it.
    _prof = s.characteristics.where((x) => x.uuid == _profile).firstOrNull;
    await _st!.setNotifyValue(true);
    await _res!.setNotifyValue(true);
  }

  /// Best effort: closing a link that never came up must not throw.
  Future<void> disconnect() async {
    try {
      await device.disconnect();
    } catch (_) {}
  }

  @override
  Future<List<int>> readStatusBytes() => _st!.read();

  @override
  Future<void> writeCommand(List<int> frame) =>
      _cmd!.write(frame, withoutResponse: false);

  @override
  Stream<List<int>> get resultBytes => _res!.onValueReceived;

  /// Raw Profile read (26 B), or null when the Receiver has no 0004.
  Future<List<int>?> readProfileBytes() async => _prof?.read();

  Future<RxStatus> readStatus() async =>
      RxStatus.parse(await readStatusBytes());

  Stream<RxStatus> get statusUpdates =>
      _st!.onValueReceived.where((v) => v.length == 32).map(RxStatus.parse);

  Future<(RxResult, RxStatus)> pump(AquaApi api, int cmd) =>
      runPumpCommand(this, api, cmd);
}
