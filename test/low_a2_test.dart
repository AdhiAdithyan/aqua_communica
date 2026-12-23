// Low-severity robustness fixes in models.dart and aqua_api.dart: server
// replies with odd shapes must give a clear error or a sane value, never a
// raw TypeError or the text "null".
import 'dart:convert';
import 'dart:typed_data';

import 'package:aqua_communica/core/api_error.dart';
import 'package:aqua_communica/data/aqua_api.dart';
import 'package:aqua_communica/data/models.dart';
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';

class _Adapter implements HttpClientAdapter {
  _Adapter(this.reply);
  final Object? reply;

  @override
  Future<ResponseBody> fetch(
    RequestOptions o,
    Stream<Uint8List>? body,
    Future<void>? cancel,
  ) async => ResponseBody.fromString(
    jsonEncode(reply),
    200,
    headers: {
      Headers.contentTypeHeader: [Headers.jsonContentType],
    },
  );

  @override
  void close({bool force = false}) {}
}

HttpAquaApi _api(Object? reply) {
  final dio = Dio(BaseOptions(baseUrl: 'https://dummy'))
    ..httpClientAdapter = _Adapter(reply);
  return HttpAquaApi(dio);
}

void main() {
  group('models', () {
    test('Site.fromJson rejects a missing siteId', () {
      expect(
        () => Site.fromJson({'name': 'x'}),
        throwsA(isA<FormatException>()),
      );
    });

    test('Site.fromJson keeps valid data and a non-string location', () {
      final s = Site.fromJson({
        'siteId': 7,
        'name': 'Farm',
        'location': 12,
        'devices': [
          {'uid': 'A', 'cls': 'rx'},
        ],
      });
      expect(s.siteId, '7');
      expect(s.location, '12');
      expect(s.devices, hasLength(1));
    });

    test('Site.fromJson rejects a non-object device entry', () {
      expect(
        () => Site.fromJson({
          'siteId': 1,
          'devices': ['oops'],
        }),
        throwsA(isA<FormatException>()),
      );
    });

    test('numeric strings are read as numbers', () {
      final t = TankInfo.fromJson({'heightCm': '120', 'capacityL': 500});
      expect(t.heightCm, 120);
      expect(t.capacityL, 500);
      expect(TankInfo.fromJson({'heightCm': 'abc'}).heightCm, isNull);
    });

    test('AppUser role: non-string and empty role do not throw', () {
      expect(AppUser.fromJson({'id': 1, 'role': 5}).role, UserRole.parse('5'));
      expect(AppUser.fromJson({'id': 1}).role, UserRole.unknown);
      expect(
        AppUser.fromJson({'id': 1, 'role': 'dealer'}).role,
        UserRole.dealer,
      );
    });
  });

  group('HttpAquaApi', () {
    test('sendCommand without cmdId throws ApiError', () async {
      await expectLater(
        _api({}).sendCommand('RX', 'PUMP_ON', idempotencyKey: 'k'),
        throwsA(isA<ApiError>()),
      );
    });

    test('sendCommand returns the cmdId', () async {
      expect(
        await _api({'cmdId': 42})
            .sendCommand('RX', 'PUMP_ON', idempotencyKey: 'k'),
        '42',
      );
    });

    test('sites() without items throws ApiError', () async {
      await expectLater(_api({'other': 1}).sites(), throwsA(isA<ApiError>()));
    });

    test('sites() reads the items list', () async {
      final sites = await _api({
        'items': [
          {'siteId': 'S1', 'name': 'One'},
        ],
      }).sites();
      expect(sites.single.siteId, 'S1');
    });

    test('sites() with a siteId-less entry throws ApiError', () async {
      await expectLater(
        _api({
          'items': [
            {'name': 'no id'},
          ],
        }).sites(),
        throwsA(isA<ApiError>()),
      );
    });

    test('ble frame with non-hex text throws ApiError', () async {
      await expectLater(
        _api({'frame': 'zz' * 32}).bleCommandFrame(
          'RX',
          cmd: 1,
          challenge: const [1, 2],
          idempotencyKey: 'k',
        ),
        throwsA(
          isA<ApiError>().having(
            (e) => e.message,
            'message',
            'Server returned a bad frame.',
          ),
        ),
      );
    });

    test('ble frame of valid hex decodes', () async {
      final f = await _api({'frame': 'ab' * 32}).bleCommandFrame(
        'RX',
        cmd: 1,
        challenge: const [1, 2],
        idempotencyKey: 'k',
      );
      expect(f, hasLength(32));
    });
  });
}
