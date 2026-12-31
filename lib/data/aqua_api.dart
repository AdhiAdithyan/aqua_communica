import 'package:dio/dio.dart';

import '../core/api_error.dart';
import '../core/config.dart';
import 'models.dart';

/// Spec v1.1 section 12 data API. [HttpAquaApi] talks to the server,
/// [FakeAquaApi] (fake_aqua_api.dart) returns the same shapes offline.
abstract class AquaApi {
  Future<List<Site>> sites();
  Future<TankLevel> level(String siteId);
  Future<DeviceInfo> device(String uid);
  Future<List<LevelPoint>> levels(
    String txUid,
    DateTime from,
    DateTime to,
    String bucket,
  );
  Future<List<AquaAlert>> alerts();
  Future<void> ackAlert(String id, {String? note});

  /// POST /devices/{rxUid}/commands -> 202 {cmdId}.
  /// [idempotencyKey]: one UUID per button press, reused on retry.
  Future<String> sendCommand(
    String rxUid,
    String cmd, {
    required String idempotencyKey,
  });
  Future<CommandStatus> command(String cmdId);

  /// POST /devices/{rxUid}/ble-command -> {frame: 64 hex}. The server signs;
  /// the app holds no key.
  Future<List<int>> bleCommandFrame(
    String rxUid, {
    required int cmd,
    int arg1 = 0,
    int arg2 = 0,
    required List<int> challenge,
    required String idempotencyKey,
  });

  /// POST /devices/{rxUid}/ble-profile {profile, challenge} -> {frame, autoStopMin}:
  /// a signed 64-byte AQRP frame that writes the site's saved run limit into
  /// the Receiver's profile. The server signs; the app holds no key.
  Future<(List<int>, int)> bleProfileFrame(
    String rxUid, {
    required String profile,
    required String challenge,
    required String idempotencyKey,
  });

  /// POST /devices/{rxUid}/ble-wifi -> {frame: 356 hex, peerUid}: a signed,
  /// encrypted 178-byte AQRW frame with the Wi-Fi settings. [peerUid] (the
  /// site's Gateway) is left out when the site has only one. The server does
  /// not store or log the password; the app does not keep it either.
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
  });
}

String toHex(List<int> b) =>
    b.map((x) => x.toRadixString(16).padLeft(2, '0')).join();

/// Throws [FormatException] for anything but an even number of hex digits
/// (int.parse would take a sign, and an odd length drops the last digit).
List<int> fromHex(String h) {
  if (!RegExp(r'^([0-9a-fA-F]{2})*$').hasMatch(h)) {
    throw const FormatException('Not hex.');
  }
  return [
    for (var i = 0; i + 1 < h.length; i += 2)
      int.parse(h.substring(i, i + 2), radix: 16),
  ];
}

class HttpAquaApi implements AquaApi {
  HttpAquaApi(this._dio);
  final Dio _dio;
  static const _p = AppConfig.dataApiPath;

  Future<T> _call<T>(
    Future<Response> Function() f,
    T Function(dynamic) map,
  ) async {
    try {
      return map((await f()).data);
    } on DioException catch (e) {
      throw ApiError.fromDio(e);
    } on FormatException {
      throw ApiError('Server returned a bad response.');
    } on TypeError {
      // A reply of the wrong shape (e.g. HTML from a captive portal, or a
      // missing field): an ApiError, so the caller can tell it from a crash.
      throw ApiError('Server returned a bad response.');
    }
  }

  List _items(dynamic d) {
    final items = d is List ? d : (d is Map ? d['items'] : null);
    if (items is! List) throw ApiError('Server returned a bad response.');
    return items;
  }

  @override
  Future<List<Site>> sites() => _call(
    () => _dio.get('$_p/sites'),
    (d) => [for (final s in _items(d)) Site.fromJson(s as Map)],
  );

  @override
  Future<TankLevel> level(String siteId) => _call(
    () => _dio.get('$_p/sites/${Uri.encodeComponent(siteId)}/level'),
    (d) => TankLevel.fromJson(d as Map),
  );

  @override
  Future<DeviceInfo> device(String uid) => _call(
    () => _dio.get('$_p/devices/${Uri.encodeComponent(uid)}'),
    (d) => DeviceInfo.fromJson(d as Map),
  );

  @override
  Future<List<LevelPoint>> levels(
    String txUid,
    DateTime from,
    DateTime to,
    String bucket,
  ) => _call(
    () => _dio.get(
      '$_p/devices/${Uri.encodeComponent(txUid)}/levels',
      queryParameters: {
        'from': from.toUtc().toIso8601String(),
        'to': to.toUtc().toIso8601String(),
        'bucket': bucket,
      },
    ),
    (d) => LevelPoint.listFromJson(_items(d)),
  );

  @override
  Future<List<AquaAlert>> alerts() => _call(
    () => _dio.get('$_p/alerts'),
    (d) => AquaAlert.listFromJson(_items(d)),
  );

  @override
  Future<void> ackAlert(String id, {String? note}) => _call(
    () => _dio.post(
      '$_p/alerts/${Uri.encodeComponent(id)}/ack',
      data: {if (note != null && note.isNotEmpty) 'note': note},
    ),
    (_) {},
  );

  @override
  Future<String> sendCommand(
    String rxUid,
    String cmd, {
    required String idempotencyKey,
  }) => _call(
    () => _dio.post(
      '$_p/devices/${Uri.encodeComponent(rxUid)}/commands',
      data: {'cmd': cmd, 'args': {}},
      options: Options(headers: {'Idempotency-Key': idempotencyKey}),
    ),
    (d) {
      final id = (d as Map)['cmdId'];
      if (id == null || '$id'.isEmpty) {
        throw ApiError('Server returned no command id.');
      }
      return '$id';
    },
  );

  @override
  Future<CommandStatus> command(String cmdId) => _call(
    () => _dio.get('$_p/commands/${Uri.encodeComponent(cmdId)}'),
    (d) => CommandStatus.fromJson(d as Map),
  );

  @override
  Future<List<int>> bleCommandFrame(
    String rxUid, {
    required int cmd,
    int arg1 = 0,
    int arg2 = 0,
    required List<int> challenge,
    required String idempotencyKey,
  }) => _call(
    () => _dio.post(
      '$_p/devices/${Uri.encodeComponent(rxUid)}/ble-command',
      data: {
        'cmd': cmd,
        'arg1': arg1,
        'arg2': arg2,
        'challenge': toHex(challenge),
      },
      options: Options(headers: {'Idempotency-Key': idempotencyKey}),
    ),
    (d) {
      final List<int> f;
      try {
        f = fromHex('${(d as Map)['frame']}');
      } on FormatException {
        throw ApiError('Server returned a bad frame.');
      }
      if (f.length != 32) throw ApiError('Server returned a bad frame.');
      return f;
    },
  );

  @override
  Future<(List<int>, int)> bleProfileFrame(
    String rxUid, {
    required String profile,
    required String challenge,
    required String idempotencyKey,
  }) => _call(
    () => _dio.post(
      '$_p/devices/${Uri.encodeComponent(rxUid)}/ble-profile',
      data: {'profile': profile, 'challenge': challenge},
      options: Options(headers: {'Idempotency-Key': idempotencyKey}),
    ),
    (d) {
      final m = d as Map;
      final List<int> f;
      try {
        f = fromHex('${m['frame']}');
      } on FormatException {
        throw ApiError('Server returned a bad frame.');
      }
      final min = m['autoStopMin'];
      if (f.length != 64 || min is! int) {
        throw ApiError('Server returned a bad frame.');
      }
      return (f, min);
    },
  );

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
  }) => _call(
    () => _dio.post(
      '$_p/devices/${Uri.encodeComponent(rxUid)}/ble-wifi',
      data: {
        'challenge': toHex(challenge),
        'ssid': ssid,
        'password': password,
        'ip': ip,
        'mask': mask,
        'router': router,
        'peerIp': peerIp,
        'port': port,
      },
      options: Options(headers: {'Idempotency-Key': idempotencyKey}),
    ),
    (d) {
      final m = d as Map;
      final List<int> f;
      try {
        f = fromHex('${m['frame']}');
      } on FormatException {
        throw ApiError('Server returned a bad frame.');
      }
      final peer = m['peerUid'];
      if (f.length != 178 || peer is! String) {
        throw ApiError('Server returned a bad frame.');
      }
      return (f, peer);
    },
  );
}
