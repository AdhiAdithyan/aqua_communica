import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_blue_plus/flutter_blue_plus.dart';
import 'package:uuid/uuid.dart';

import '../core/config.dart';
import '../data/aqua_api.dart';
import 'rx_frames.dart';

/// Status frames from raw notifies. A frame that is not a valid STATUS (wrong
/// length, magic or version) is skipped: one bad notify must not end the
/// stream, or the screen stops updating with no message.
Stream<RxStatus> parseStatusStream(Stream<List<int>> raw) => raw.expand((v) {
  try {
    return [RxStatus.parse(v)];
  } on FrameException {
    return const <RxStatus>[];
  }
});

/// The first event of [s], or a [TimeoutException] after [timeout]. On timeout
/// (or a stream that ends first) the listener is cancelled, so a late event
/// cannot complete it and no listener is left behind on the characteristic.
Future<T> firstWithin<T>(
  Stream<T> s,
  Duration timeout, {
  String message = 'No answer',
}) {
  final done = Completer<T>();
  StreamSubscription<T>? sub;
  Timer? timer;
  void finish() {
    timer?.cancel();
    sub?.cancel();
  }

  sub = s.listen(
    (v) {
      if (done.isCompleted) return;
      done.complete(v);
      finish();
    },
    onError: (Object e, StackTrace st) {
      if (done.isCompleted) return;
      done.completeError(e, st);
      finish();
    },
    onDone: () {
      if (done.isCompleted) return;
      done.completeError(StateError('The stream ended with no event'));
      finish();
    },
  );
  if (done.isCompleted) {
    sub.cancel(); // answered while listening: no timer needed
  } else {
    timer = Timer(timeout, () {
      if (done.isCompleted) return;
      done.completeError(TimeoutException(message, timeout));
      finish();
    });
  }
  return done.future;
}

/// What the pump flow needs from a Receiver. [RxLink] is the Bluetooth one;
/// tests use a fake device.
abstract class RxTransport {
  Future<List<int>> readStatusBytes();
  Future<void> writeCommand(List<int> frame);

  /// RESULT notifications (12-byte AQRA frames).
  Stream<List<int>> get resultBytes;
}

/// What the run-limit write needs: STATUS (the challenge), the Profile
/// characteristic (read and write) and RESULT notifications.
abstract class RxProfileTransport {
  Future<List<int>> readStatusBytes();
  Future<List<int>?> readProfileBytes();
  Future<void> writeProfile(List<int> frame);

  /// RESULT notifications (12-byte AQRA frames).
  Stream<List<int>> get resultBytes;
}

/// What the Wi-Fi set-up needs: STATUS (the challenge), the Wi-Fi write
/// characteristic (843c0007) and RESULT notifications.
abstract class RxWifiTransport {
  Future<List<int>> readStatusBytes();
  Future<void> writeWifi(List<int> frame);

  /// RESULT notifications (12-byte AQRA frames).
  Stream<List<int>> get resultBytes;
}

/// Pump command round trip (spec 16.4), keyless:
/// read STATUS -> server signs with the challenge -> write frame unchanged ->
/// wait RESULT -> read STATUS again (the challenge changes).
///
/// On a slow connection the challenge can change while the server signs
/// (BAD_CHALLENGE, 4 or 5): the command is signed again once with the new
/// challenge, as a new request with a new Idempotency-Key. An HTTP retry of
/// one signing request keeps its key.
Future<(RxResult, RxStatus)> runPumpCommand(
  RxTransport t,
  AquaApi api,
  int cmd, {
  Duration timeout = const Duration(seconds: 8),
}) async {
  final key = const Uuid().v4();
  for (var attempt = 0; ; attempt++) {
    final before = RxStatus.parse(await t.readStatusBytes());
    final frame = await api.bleCommandFrame(
      checkedRxUid(before.rxUid),
      cmd: cmd,
      challenge: before.challenge,
      // A retry has a new challenge, so it is a new request.
      idempotencyKey: attempt == 0 ? key : const Uuid().v4(),
    );
    checkCommandFrame(frame, checkedRxUid(before.rxUid));

    // Only this command's answer: another result can arrive meanwhile.
    final resultF = firstWithin(
      t.resultBytes.where((v) => isResultFor(v, cmd)).map(RxResult.parse),
      timeout,
      message: 'No answer from the receiver',
    );
    await writeAwaiting(t, frame, resultF);
    final RxResult result;
    try {
      result = await resultF;
    } on TimeoutException {
      // The frame went out, so the pump may have started: say what the
      // Receiver reports. If the read fails too, the timeout stands.
      RxStatus? now;
      try {
        now = RxStatus.parse(await t.readStatusBytes());
      } catch (_) {}
      if (now == null) rethrow;
      throw TimeoutException(
        'No answer from the receiver. The pump is '
        '${now.pumpRunning ? 'running' : 'not running'}.',
        timeout,
      );
    }
    if ((result.result == 4 || result.result == 5) && attempt == 0) continue;
    // The RESULT is in: a failed status read must not turn it into an error
    // (the user would tap START again). The last known status stands in.
    final RxStatus after;
    try {
      after = RxStatus.parse(await t.readStatusBytes());
    } catch (_) {
      return (result, before);
    }
    return (result, after);
  }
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
class RxLink implements RxTransport, RxProfileTransport, RxWifiTransport {
  RxLink(this.device);
  final BluetoothDevice device;

  static final service = Guid('843c86a9-f215-4e9f-8ac9-a019bba5bb9b');
  static final _status = Guid('843c0001-f215-4e9f-8ac9-a019bba5bb9b');
  static final _command = Guid('843c0002-f215-4e9f-8ac9-a019bba5bb9b');
  static final _result = Guid('843c0003-f215-4e9f-8ac9-a019bba5bb9b');
  static final _profile = Guid('843c0004-f215-4e9f-8ac9-a019bba5bb9b');
  static final _wifi = Guid('843c0007-f215-4e9f-8ac9-a019bba5bb9b');

  BluetoothCharacteristic? _st, _cmd, _res, _prof, _wf;

  /// Connects and finds the AQUA service. A weak or busy link often fails
  /// the first time (Android GATT 133), so it tries once more.
  Future<void> connect() async {
    _closed = false;
    try {
      await _connectOnce();
    } on FrameException {
      await _drop(); // the GATT link is open: close it before the error
      rethrow; // not an AQUA receiver: trying again will not help
    } catch (_) {
      // The screen closed (disconnect) during the first try: leave the
      // Receiver free instead of holding it for another 20 s.
      if (_closed) rethrow;
      await _drop();
      await Future<void>.delayed(const Duration(seconds: 1));
      if (_closed) rethrow;
      try {
        await _connectOnce();
      } catch (_) {
        await _drop();
        rethrow;
      }
    }
  }

  /// Set by [disconnect]: no further connect attempt.
  bool _closed = false;

  Future<void> _connectOnce() async {
    await device.connect(
      license: AppConfig.bleLicense,
      mtu: null,
      timeout: const Duration(seconds: 20),
    );
    if (defaultTargetPlatform == TargetPlatform.android) {
      // Larger packets are faster but optional: frames also go as long
      // writes and reads at the default size.
      try {
        await device.requestMtu(247);
      } catch (_) {}
    }
    final services = await device.discoverServices();
    final s = services.firstWhere(
      (x) => x.uuid == service,
      orElse: () =>
          throw FrameException('This device has no AQUA receiver service'),
    );
    BluetoothCharacteristic c(Guid g) => s.characteristics.firstWhere(
      (x) => x.uuid == g,
      orElse: () => throw FrameException('The receiver is missing $g'),
    );
    _st = c(_status);
    _cmd = c(_command);
    _res = c(_result);
    // Profile (0004) is optional: older firmware may not expose it.
    _prof = s.characteristics.where((x) => x.uuid == _profile).firstOrNull;
    // Wi-Fi write (843c0007) is optional too: older firmware lacks it.
    _wf = s.characteristics.where((x) => x.uuid == _wifi).firstOrNull;
    await _st!.setNotifyValue(true);
    await _res!.setNotifyValue(true);
  }

  /// Closes the link and stops a connect in progress from trying again.
  /// Best effort: closing a link that never came up must not throw.
  Future<void> disconnect() {
    _closed = true;
    return _drop();
  }

  Future<void> _drop() async {
    try {
      await device.disconnect();
    } catch (_) {}
  }

  @override
  Future<List<int>> readStatusBytes() => _st!.read();

  /// 32-byte frames: a long write when the MTU stayed at the default 23.
  @override
  Future<void> writeCommand(List<int> frame) =>
      _cmd!.write(frame, withoutResponse: false, allowLongWrite: true);

  /// Fires when the link drops after [connect] (out of range, power).
  Stream<void> get lost => device.connectionState
      .where((s) => s == BluetoothConnectionState.disconnected)
      .map((_) {});

  @override
  Stream<List<int>> get resultBytes => _res!.onValueReceived;

  /// Raw Profile read (26 B), or null when the Receiver has no 0004.
  @override
  Future<List<int>?> readProfileBytes() async => _prof?.read();

  /// Writes a 64-byte AQRP frame to the Profile characteristic (843c0004).
  @override
  Future<void> writeProfile(List<int> frame) {
    final p = _prof;
    if (p == null) {
      throw FrameException('The receiver has no profile characteristic.');
    }
    return p.write(frame, withoutResponse: false, allowLongWrite: true);
  }

  /// Writes a 178-byte AQRW Wi-Fi frame to 843c0007, unchanged.
  @override
  Future<void> writeWifi(List<int> frame) {
    final w = _wf;
    if (w == null) {
      throw FrameException(
        'The receiver has no Wi-Fi characteristic. Update its firmware.',
      );
    }
    return w.write(frame, withoutResponse: false, allowLongWrite: true);
  }

  Future<RxStatus> readStatus() async =>
      RxStatus.parse(await readStatusBytes());

  Stream<RxStatus> get statusUpdates => parseStatusStream(_st!.onValueReceived);

  Future<(RxResult, RxStatus)> pump(AquaApi api, int cmd) =>
      runPumpCommand(this, api, cmd);
}
