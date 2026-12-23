import 'dart:async';
import 'dart:convert';

import 'package:aqua_communica/core/api_client.dart';
import 'package:aqua_communica/core/api_error.dart';
import 'package:aqua_communica/core/config.dart';
import 'package:aqua_communica/core/token_store.dart';
import 'package:aqua_communica/data/auth_repository.dart';
import 'package:aqua_communica/data/license.dart';
import 'package:aqua_communica/data/providers.dart';
import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sil_license/sil_license.dart';

/// Access "A1" is expired; refresh answers [refreshCode] with [refreshBody]
/// (after [refreshGate], when set). Access "A2" is accepted.
class _Server implements HttpClientAdapter {
  int refreshCode = 200;
  Map<String, Object?> refreshBody = {
    'data': {
      'tokens': {'access': 'A2', 'refresh': 'R2'},
    },
  };
  Completer<void>? refreshGate;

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
      await refreshGate?.future;
      return json(refreshCode, refreshBody);
    }
    return o.headers['Authorization'] == 'Bearer A2'
        ? json(200, {'ok': true})
        : json(401, {
            'success': false,
            'message': 'Token is invalid or expired',
            'code': 'token_not_valid',
          });
  }

  @override
  void close({bool force = false}) {}
}

/// A token store whose storage fails on the given operation.
class _BrokenRead extends MemoryTokenStore {
  @override
  Future<String?> get refresh async => throw StateError('keychain read');
}

class _BrokenClear extends MemoryTokenStore {
  @override
  Future<void> clear() async => throw StateError('keychain delete');
}

String _jwt(DateTime exp) {
  String part(Object o) =>
      base64Url.encode(utf8.encode(jsonEncode(o))).replaceAll('=', '');
  return '${part({'alg': 'HS256'})}.'
      '${part({'exp': exp.millisecondsSinceEpoch ~/ 1000})}.sig';
}

Dio _dio(TokenStore tokens, _Server server, {void Function()? expired}) =>
    buildDio(
      tokens: tokens,
      onSessionExpired: expired ?? () {},
      baseUrl: 'https://example.test',
      adapter: server,
      retryDelays: const [],
    );

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  group('refresh failures are normal failed refreshes', () {
    test('an unreadable refresh token keeps the session as a connection '
        'problem', () async {
      final tokens = _BrokenRead();
      await tokens.save(access: 'A1', refresh: 'R1');
      final dio = _dio(tokens, _Server());
      final e = await _errorOf(dio.get<dynamic>('/x'));
      expect(e, isA<DioException>());
      expect((e as DioException).type, DioExceptionType.connectionError);
      expect(await tokens.access, 'A1');
    });

    test('a refresh server error is reported as a server answer', () async {
      final server = _Server()..refreshCode = 503;
      final tokens = MemoryTokenStore()..save(access: 'A1', refresh: 'R1');
      final dio = _dio(tokens, server);
      final e = await _errorOf(dio.get<dynamic>('/x'));
      expect(e, isA<DioException>());
      final err = e as DioException;
      expect(err.type, DioExceptionType.badResponse);
      expect(err.response?.statusCode, 503);
      expect(ApiError.fromDio(err).message, 'Request failed (503).');
      expect(await tokens.refresh, 'R1');
    });

    test(
      'a failed sign-out clear still ends the session with the 401',
      () async {
        final server = _Server()
          ..refreshCode = 401
          ..refreshBody = {'success': false, 'code': 'token_not_valid'};
        final tokens = _BrokenClear()..save(access: 'A1', refresh: 'R1');
        var expired = false;
        final dio = _dio(tokens, server, expired: () => expired = true);
        final e = await _errorOf(dio.get<dynamic>('/x'));
        expect(e, isA<DioException>());
        expect((e as DioException).response?.statusCode, 401);
        expect(expired, isTrue);
      },
    );

    test(
      'a refresh that outlived a sign-out does not save its tokens',
      () async {
        final server = _Server()..refreshGate = Completer<void>();
        final tokens = MemoryTokenStore()..save(access: 'A1', refresh: 'R1');
        final dio = _dio(tokens, server);
        final f = _errorOf(dio.get<dynamic>('/x'));
        await pumpEventQueue();
        await tokens.clear(); // logout while the refresh is in flight
        server.refreshGate!.complete();
        expect(await f, isA<DioException>());
        expect(await tokens.access, isNull);
        expect(await tokens.refresh, isNull);
      },
    );
  });

  group('sign-in reply', () {
    Dio replying(Map<String, Object?> data) =>
        Dio(BaseOptions(baseUrl: 'https://example.test'))
          ..httpClientAdapter = _Fixed(jsonEncode({'data': data}));

    final user = {
      'id': 'u1',
      'email': 'a@example.in',
      'role': 'parent_user',
      'first_name': 'A',
      'last_name': 'B',
    };

    test('a reply without a refresh token is an ApiError', () async {
      final repo = HttpAuthRepository(
        replying({
          'user': user,
          'tokens': {'access': 'A'},
        }),
        MemoryTokenStore(),
      );
      await expectLater(
        repo.verifyOtp(email: 'a@example.in', otp: '1234'),
        throwsA(isA<ApiError>()),
      );
    });

    test('a reply without a user is an ApiError', () async {
      final repo = HttpAuthRepository(
        replying({
          'tokens': {'access': 'A', 'refresh': 'R'},
        }),
        MemoryTokenStore(),
      );
      await expectLater(
        repo.verifyOtp(email: 'a@example.in', otp: '1234'),
        throwsA(isA<ApiError>()),
      );
    });

    test('a reply with a null access token is an ApiError', () async {
      final repo = HttpAuthRepository(
        replying({
          'user': user,
          'tokens': {'access': null, 'refresh': 'R'},
        }),
        MemoryTokenStore(),
      );
      await expectLater(
        repo.verifyOtp(email: 'a@example.in', otp: '1234'),
        throwsA(isA<ApiError>()),
      );
    });
  });

  group('restore', () {
    test('an expired refresh token is not restored', () async {
      final tokens = MemoryTokenStore()
        ..save(
          access: 'A1',
          refresh: _jwt(DateTime.now().subtract(const Duration(minutes: 1))),
        );
      final repo = HttpAuthRepository(
        Dio(),
        tokens,
        const FlutterSecureStorage(),
      );
      expect(await repo.restore(), isNull);
    });
  });

  group('token store write order', () {
    const channel = MethodChannel(
      'plugins.it_nomads.com/flutter_secure_storage',
    );
    final writes = <String>[];
    String? failKey;

    setUp(() {
      writes.clear();
      failKey = null;
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, (call) async {
            if (call.method == 'write') {
              final key = (call.arguments as Map)['key'] as String;
              writes.add(key);
              if (key == failKey) throw PlatformException(code: 'keychain');
            }
            return null;
          });
    });

    tearDown(() {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, null);
    });

    test('the refresh token is written before the access token', () async {
      await SecureTokenStore().save(access: 'A2', refresh: 'R2');
      expect(writes, ['aqua.refresh', 'aqua.access']);
    });

    test('a failed access write keeps the new refresh token', () async {
      failKey = 'aqua.access';
      await expectLater(
        SecureTokenStore().save(access: 'A2', refresh: 'R2'),
        throwsA(isA<PlatformException>()),
      );
      expect(writes, ['aqua.refresh', 'aqua.access']);
    });
  });

  group('license without the automatic-date check (iOS)', () {
    LicenseInfo info(String to) =>
        LicenseInfo(customerId: 1234, licenseActiveTo: to);

    ProviderContainer make(LicenseGateway g, LicenseStore store) {
      final c = ProviderContainer(
        overrides: [
          flavorProvider.overrideWithValue(AppFlavor.staff),
          licenseGatewayProvider.overrideWithValue(g),
          licenseStoreProvider.overrideWithValue(store),
          licenseClockProvider.overrideWithValue(
            () => DateTime(2026, 12, 16, 10),
          ),
          autoTimeProvider.overrideWithValue(() async => true),
          autoTimeCheckedProvider.overrideWithValue(false),
        ],
      );
      addTearDown(c.dispose);
      return c;
    }

    test('a stored license is unlocked only by a server answer', () async {
      final c = make(
        _ServerLicense(
          const LicenseValidationResult(valid: false, message: 'Offline'),
        ),
        MemoryLicenseStore(info('2027-12-16')),
      );
      await c.read(licenseProvider.notifier).check();
      expect(c.read(licenseProvider), isA<LicenseRequired>());
    });

    test('a valid server answer unlocks', () async {
      final c = make(
        _ServerLicense(
          const LicenseValidationResult(
            valid: true,
            authStatus: 'approve',
            deviceStatus: 1,
            licenseActiveTo: '2027-12-16',
          ),
        ),
        MemoryLicenseStore(info('2027-12-16')),
      );
      await c.read(licenseProvider.notifier).check();
      expect(c.read(licenseProvider), isA<LicenseValid>());
    });
  });

  group('auto time check timeout', () {
    const channel = MethodChannel('in.co.softland.aquacommunica/device');

    tearDown(() {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, null);
      debugDefaultTargetPlatformOverride = null;
    });

    test('a second answer after a timeout is used', () async {
      debugDefaultTargetPlatformOverride = TargetPlatform.android;
      var calls = 0;
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, (_) {
            calls++;
            return calls == 1
                ? Completer<Object?>().future
                : Future<Object?>.value(false);
          });
      final autoTime = ProviderContainer().read(autoTimeProvider);
      expect(await autoTime(), isFalse);
      expect(calls, 2);
    }, timeout: const Timeout(Duration(seconds: 20)));
  });
}

/// A dio adapter that always answers the same JSON body with 200.
class _Fixed implements HttpClientAdapter {
  _Fixed(this.body);
  final String body;

  @override
  Future<ResponseBody> fetch(
    RequestOptions o,
    Stream<Uint8List>? b,
    Future<void>? cancel,
  ) async => ResponseBody.fromString(
    body,
    200,
    headers: {
      Headers.contentTypeHeader: [Headers.jsonContentType],
    },
  );

  @override
  void close({bool force = false}) {}
}

class _ServerLicense implements LicenseGateway {
  _ServerLicense(this.answer);
  final LicenseValidationResult answer;

  @override
  Future<LicenseValidationResult> validate(int id) async => answer;

  @override
  Future<CustomerRegistrationResult> register(
    CustomerRegistrationForm f,
  ) async => const CustomerRegistrationResult(success: true, customerId: 77);
}

/// The error [f] fails with, or null when it succeeds.
Future<Object?> _errorOf<T>(Future<T> f) async {
  try {
    await f;
    return null;
  } catch (e) {
    return e;
  }
}
