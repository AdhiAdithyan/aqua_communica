import 'dart:convert';
import 'dart:typed_data';

import 'package:aqua_communica/core/api_client.dart';
import 'package:aqua_communica/core/config.dart';
import 'package:aqua_communica/core/token_store.dart';
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';

/// Fake server: access "A1" is expired, refresh "R1" -> {access A2, refresh R2}.
class FakeAdapter implements HttpClientAdapter {
  int refreshCalls = 0;
  final seenKeys = <String?>[];
  bool refreshFails = false;

  @override
  Future<ResponseBody> fetch(
    RequestOptions o,
    Stream<Uint8List>? body,
    Future<void>? cancel,
  ) async {
    ResponseBody json(int code, Object data) => ResponseBody.fromString(
      jsonEncode(data),
      code,
      headers: {
        Headers.contentTypeHeader: [Headers.jsonContentType],
      },
    );

    if (o.path == AppConfig.refreshPath) {
      refreshCalls++;
      await Future<void>.delayed(const Duration(milliseconds: 20));
      if (refreshFails)
        return json(401, {
          'success': false,
          'message': 'Token is invalid or expired',
        });
      return json(200, {'access': 'A2', 'refresh': 'R2'});
    }
    seenKeys.add(o.headers['Idempotency-Key'] as String?);
    if (o.headers['Authorization'] != 'Bearer A2') {
      return json(401, {
        'success': false,
        'message': 'Token is invalid or expired',
        'code': 'token_not_valid',
      });
    }
    return json(200, {'ok': true});
  }

  @override
  void close({bool force = false}) {}
}

void main() {
  late MemoryTokenStore tokens;
  late FakeAdapter server;
  late int expired;
  late Dio dio;

  setUp(() async {
    tokens = MemoryTokenStore();
    await tokens.save(access: 'A1', refresh: 'R1');
    server = FakeAdapter();
    expired = 0;
    dio = buildDio(
      tokens: tokens,
      onSessionExpired: () => expired++,
      baseUrl: 'https://x',
      adapter: server,
    );
  });

  test('401 refreshes once for parallel calls and stores the rotated refresh token', () async {
    final rs = await Future.wait([dio.get('/a'), dio.get('/b'), dio.get('/c')]);
    expect(rs.every((r) => r.statusCode == 200), isTrue);
    expect(server.refreshCalls, 1);
    expect(await tokens.access, 'A2');
    expect(await tokens.refresh, 'R2');
  });

  test('retry keeps the same Idempotency-Key', () async {
    await dio.post(
      '/cmd',
      options: Options(headers: {'Idempotency-Key': 'K-1'}),
    );
    expect(server.seenKeys, ['K-1', 'K-1']);
  });

  test('failed refresh clears tokens and signals session end', () async {
    server.refreshFails = true;
    await expectLater(dio.get('/a'), throwsA(isA<DioException>()));
    expect(expired, 1);
    expect(await tokens.refresh, isNull);
  });
}
