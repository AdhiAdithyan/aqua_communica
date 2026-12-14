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

  /// The refresh request gets no answer (weak signal).
  bool refreshOffline = false;

  /// The refresh request gets this HTTP status, such as a 500.
  int? refreshStatus;

  /// The refresh answers 200 without an access token.
  bool refreshEmpty = false;

  /// A captive portal answers the refresh with a web page of this status.
  int? refreshPortal;

  /// The next [dropNext] requests to other paths get no answer.
  int dropNext = 0;
  final seenPaths = <String>[];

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
      if (refreshOffline) {
        throw DioException(
          requestOptions: o,
          type: DioExceptionType.connectionError,
        );
      }
      await Future<void>.delayed(const Duration(milliseconds: 20));
      if (refreshEmpty) return json(200, {'detail': 'ok'});
      if (refreshPortal case final code?) {
        return ResponseBody.fromString(
          '<html><body>Sign in to the Wi-Fi</body></html>',
          code,
          headers: {
            Headers.contentTypeHeader: ['text/html'],
          },
        );
      }
      if (refreshStatus case final code?) {
        return json(code, {'detail': 'Server error'});
      }
      if (refreshFails)
        return json(401, {
          'success': false,
          'message': 'Token is invalid or expired',
        });
      return json(200, {'access': 'A2', 'refresh': 'R2'});
    }
    seenPaths.add(o.path);
    if (dropNext > 0) {
      dropNext--;
      throw DioException(
        requestOptions: o,
        type: DioExceptionType.connectionTimeout,
      );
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
      retryDelays: const [Duration.zero, Duration.zero],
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

  group('weak connection', () {
    setUp(() => tokens.save(access: 'A2', refresh: 'R2'));

    test('a GET with no answer is sent again', () async {
      server.dropNext = 2;
      final r = await dio.get('/a');
      expect(r.statusCode, 200);
      expect(server.seenPaths, ['/a', '/a', '/a']);
    });

    test('gives up after two retries', () async {
      server.dropNext = 3;
      await expectLater(dio.get('/a'), throwsA(isA<DioException>()));
      expect(server.seenPaths, hasLength(3));
    });

    test('a POST is sent again only with an Idempotency-Key', () async {
      server.dropNext = 1;
      await expectLater(dio.post('/plain'), throwsA(isA<DioException>()));
      expect(server.seenPaths, ['/plain']);

      server.dropNext = 1;
      await dio.post(
        '/cmd',
        options: Options(headers: {'Idempotency-Key': 'K-2'}),
      );
      expect(server.seenKeys, ['K-2']);
      expect(server.seenPaths.where((p) => p == '/cmd'), hasLength(2));
    });
  });

  test('a refresh with no answer keeps the session', () async {
    server.refreshOffline = true;
    await expectLater(
      dio.get('/a'),
      throwsA(
        isA<DioException>().having(
          (e) => e.type,
          'type',
          DioExceptionType.connectionError,
        ),
      ),
    );
    expect(expired, 0);
    expect(await tokens.refresh, 'R1');
    // One refresh per failed request: a resend could use a refresh token
    // the server already rotated.
    expect(server.refreshCalls, 1);

    // Signal is back: the next call refreshes and succeeds.
    server.refreshOffline = false;
    expect((await dio.get('/a')).statusCode, 200);
  });

  test('a server fault on refresh keeps the session', () async {
    server.refreshStatus = 500;
    await expectLater(dio.get('/a'), throwsA(isA<DioException>()));
    expect(expired, 0);
    expect(await tokens.refresh, 'R1');
  });

  test('a 404 or 407 on refresh keeps the session', () async {
    for (final code in [404, 407]) {
      server.refreshStatus = code;
      await expectLater(dio.get('/a'), throwsA(isA<DioException>()));
    }
    expect(expired, 0);
    expect(await tokens.refresh, 'R1');
  });

  test('a throttled refresh (429) keeps the session', () async {
    server.refreshStatus = 429;
    await expectLater(dio.get('/a'), throwsA(isA<DioException>()));
    expect(expired, 0);
    expect(await tokens.refresh, 'R1');
  });

  test('JSON refresh answers without a token end the session on the '
      'third in a row', () async {
    // The server never answers 200 without a token: a proxy or firewall did.
    server.refreshEmpty = true;
    for (var i = 1; i < AuthInterceptor.maxNoToken; i++) {
      await expectLater(dio.get('/a'), throwsA(isA<DioException>()));
    }
    expect(expired, 0);
    expect(await tokens.refresh, 'R1');
    // Not stuck on "No connection" for good.
    await expectLater(dio.get('/a'), throwsA(isA<DioException>()));
    expect(expired, 1);
    expect(await tokens.refresh, isNull);
  });

  test('a captive portal redirect on refresh keeps the session', () async {
    server.refreshStatus = 302;
    await expectLater(dio.get('/a'), throwsA(isA<DioException>()));
    expect(expired, 0);
    expect(await tokens.refresh, 'R1');
  });

  test('a captive portal page on refresh keeps the session', () async {
    // 200, or a refusal status, as an HTML page: not the server's answer.
    for (final code in [200, 200, 200, 401, 403]) {
      server.refreshPortal = code;
      await expectLater(dio.get('/a'), throwsA(isA<DioException>()));
    }
    expect(expired, 0);
    expect(await tokens.refresh, 'R1');
  });
}
