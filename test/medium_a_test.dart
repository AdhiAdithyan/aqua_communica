import 'dart:convert';
import 'dart:typed_data';

import 'package:aqua_communica/ble/device_activation.dart';
import 'package:aqua_communica/core/api_error.dart';
import 'package:aqua_communica/core/token_store.dart';
import 'package:aqua_communica/data/auth_repository.dart';
import 'package:aqua_communica/data/given_devices.dart';
import 'package:aqua_communica/data/models.dart';
import 'package:dio/dio.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';

/// Answers every request with one fixed status and raw body.
class _Reply implements HttpClientAdapter {
  _Reply(this.status, this.body, {this.contentType});
  final int status;
  final String body;
  final String? contentType;

  @override
  Future<ResponseBody> fetch(
    RequestOptions o,
    Stream<Uint8List>? b,
    Future<void>? c,
  ) async => ResponseBody.fromString(
    body,
    status,
    headers: {
      if (contentType != null) Headers.contentTypeHeader: [contentType!],
    },
  );

  @override
  void close({bool force = false}) {}
}

const _device = CreatedDevice(
  id: 1,
  deviceType: 'TX',
  serialNumber: 'SN1',
  uid: 'UID1',
  secretCode: 'ABCD',
  bluetoothName: 'AQUA-1',
);

HttpAuthRepository _auth(int status, String body, {String? contentType}) {
  final dio = Dio(BaseOptions(baseUrl: 'https://x'))
    ..httpClientAdapter = _Reply(status, body, contentType: contentType);
  return HttpAuthRepository(dio, MemoryTokenStore());
}

Map<String, Object?> _level(Object? t) => {'t': t, 'lvl': 50, 'flow': false};

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() => FlutterSecureStorage.setMockInitialValues({}));

  group('auth _post replies', () {
    test('reset with an empty 204 is success', () async {
      await _auth(204, '').resetDevice(_device);
    });

    test('replace with an empty 200 is success', () async {
      await _auth(200, '').deviceReplaced(_device, 'AA:BB');
    });

    test(
      'reset with a captive portal page is an ApiError, not a TypeError',
      () async {
        await expectLater(
          _auth(
            200,
            '<html>login</html>',
            contentType: 'text/html',
          ).resetDevice(_device),
          throwsA(isA<ApiError>()),
        );
      },
    );

    test('login with an empty 2xx body is an ApiError', () async {
      await expectLater(
        _auth(204, '').login(email: 'a@b.c', password: 'p'),
        throwsA(isA<ApiError>()),
      );
    });
  });

  group('LevelPoint', () {
    test('a good point parses as before', () {
      final p = LevelPoint.fromJson(_level('2026-12-01T10:00:00Z'));
      expect(p.t, DateTime.parse('2026-12-01T10:00:00Z'));
      expect(p.lvl, 50);
    });

    test('a bad time throws FormatException from fromJson', () {
      expect(
        () => LevelPoint.fromJson(_level('not a time')),
        throwsFormatException,
      );
    });

    test('listFromJson skips bad points and keeps the rest', () {
      final pts = LevelPoint.listFromJson([
        _level('2026-12-01T10:00:00Z'),
        _level(null),
        'junk',
        _level('bad'),
        _level('2026-12-01T11:00:00Z'),
      ]);
      expect(pts.map((p) => p.t.hour), [10, 11]);
    });
  });

  group('AquaAlert', () {
    Map<String, Object?> alert(Object? raisedAt) => {
      'id': 7,
      'type': 'LOW',
      'severity': 'warning',
      'state': 'ACTIVE',
      'raisedAt': raisedAt,
    };

    test('listFromJson drops an alert with no usable raisedAt', () {
      final list = AquaAlert.listFromJson([
        alert('2026-12-01T10:00:00Z'),
        alert(null),
        alert('garbage'),
        'junk',
        alert('2026-12-02T10:00:00Z'),
      ]);
      expect(list.length, 2);
      expect(list.first.id, '7');
      expect(list.last.raisedAt.day, 2);
    });

    test('fromJson with a bad raisedAt throws FormatException', () {
      expect(() => AquaAlert.fromJson(alert('x')), throwsFormatException);
    });
  });

  group('SecureGivenDeviceStore.all', () {
    test('a corrupt entry is skipped and the good one is kept', () async {
      final good = GivenDevice(_device, DateTime(2026, 12, 1));
      FlutterSecureStorage.setMockInitialValues({
        'aqua.given.1': '{"not": "a device"',
        'aqua.given.2': '{"identity": 5, "at": "nope"}',
        'aqua.given.3': _encode(good),
        'other.key': '{}',
      });
      final all = await SecureGivenDeviceStore().all();
      expect(all.length, 1);
      expect(all.single.identity.serialNumber, 'SN1');
    });
  });
}

String _encode(GivenDevice d) => jsonEncode(d.toJson());
