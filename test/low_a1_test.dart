import 'dart:async';
import 'dart:convert';

import 'package:aqua_communica/core/api_client.dart';
import 'package:aqua_communica/core/api_error.dart';
import 'package:aqua_communica/core/config.dart';
import 'package:aqua_communica/core/token_store.dart';
import 'package:aqua_communica/data/auth_repository.dart';
import 'package:aqua_communica/data/license.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';

const _storageChannel = MethodChannel(
  'plugins.it_nomads.com/flutter_secure_storage',
);

/// In-memory secure storage. Writes to [failWriteKey] throw.
final _secure = <String, String>{};
String? failWriteKey;

void _mockSecureStorage() {
  _secure.clear();
  failWriteKey = null;
  TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
      .setMockMethodCallHandler(_storageChannel, (call) async {
        final args = call.arguments as Map;
        final key = args['key'] as String?;
        switch (call.method) {
          case 'read':
            return _secure[key];
          case 'write':
            if (key == failWriteKey) throw PlatformException(code: 'disk full');
            _secure[key!] = args['value'] as String;
            return null;
          case 'delete':
            _secure.remove(key);
            return null;
        }
        return null;
      });
}

/// Answers the refresh with [refreshBody] and every other call with 200.
class _Adapter implements HttpClientAdapter {
  _Adapter({this.refreshBody, this.body});
  final Map<String, Object?>? refreshBody;
  final Object? body;
  int refreshCalls = 0;
  final seenAuth = <String?>[];

  @override
  Future<ResponseBody> fetch(
    RequestOptions o,
    Stream<Uint8List>? b,
    Future<void>? c,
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
      return json(200, refreshBody ?? {'access': 'A2', 'refresh': 'R2'});
    }
    if (body != null) return json(200, body!);
    seenAuth.add(o.headers['Authorization'] as String?);
    if (o.headers['Authorization'] != 'Bearer A2') {
      return json(401, {'success': false, 'code': 'token_not_valid'});
    }
    return json(200, body ?? {'ok': true});
  }

  @override
  void close({bool force = false}) {}
}

/// Clears the access token right after a refresh stores it: a concurrent
/// logout between the refresh and the retry.
class _ClearingStore extends MemoryTokenStore {
  bool clearOnSave = false;
  @override
  Future<void> save({required String access, String? refresh}) async {
    await super.save(access: access, refresh: refresh);
    if (clearOnSave) await clear();
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  group('AuthInterceptor', () {
    test(
      'a concurrent logout during refresh does not send "Bearer null"',
      () async {
        final tokens = _ClearingStore();
        await tokens.save(access: 'A1', refresh: 'R1');
        tokens.clearOnSave = true;
        final adapter = _Adapter();
        var expired = 0;
        final dio = buildDio(
          tokens: tokens,
          onSessionExpired: () => expired++,
          baseUrl: 'https://x',
          adapter: adapter,
          retryDelays: const [Duration.zero],
        );
        await expectLater(
          dio.get('/a'),
          throwsA(
            isA<DioException>().having(
              (e) => e.response?.statusCode,
              'status',
              401,
            ),
          ),
        );
        expect(expired, 1);
        expect(adapter.seenAuth, ['Bearer A1']);
      },
    );

    test(
      'a refresh answer with a non-string refresh is no answer, not a crash',
      () async {
        final tokens = MemoryTokenStore();
        await tokens.save(access: 'A1', refresh: 'R1');
        final adapter = _Adapter(refreshBody: {'access': 'A2', 'refresh': 123});
        var expired = 0;
        final dio = buildDio(
          tokens: tokens,
          onSessionExpired: () => expired++,
          baseUrl: 'https://x',
          adapter: adapter,
          retryDelays: const [Duration.zero],
        );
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
        expect(adapter.refreshCalls, 1);
        expect(expired, 0);
        expect(await tokens.access, 'A1');
        expect(await tokens.refresh, 'R1');
      },
    );
  });

  group('verifyOtp session', () {
    const user = {
      'id': 7,
      'email': 'a@b.in',
      'first_name': 'A',
      'last_name': 'B',
      'role': 'parent_user',
    };

    setUp(_mockSecureStorage);

    HttpAuthRepository repo(MemoryTokenStore tokens, Object body) =>
        HttpAuthRepository(
          buildDio(
            tokens: tokens,
            onSessionExpired: () {},
            baseUrl: 'https://x',
            adapter: _Adapter(body: body),
          ),
          tokens,
        );

    test('a reply without data is an ApiError, not a TypeError', () async {
      final tokens = MemoryTokenStore();
      await expectLater(
        repo(tokens, {'success': true}).verifyOtp(email: 'a@b.in', otp: '1234'),
        throwsA(
          isA<ApiError>().having(
            (e) => e.message,
            'message',
            'The server sent no session.',
          ),
        ),
      );
      expect(await tokens.access, isNull);
    });

    test('an unreadable user keeps the old tokens', () async {
      final tokens = MemoryTokenStore();
      await tokens.save(access: 'OLD', refresh: 'OLDR');
      await expectLater(
        repo(tokens, {
          'data': {
            'tokens': {'access': 'NEW', 'refresh': 'NEWR'},
          },
        }).verifyOtp(email: 'a@b.in', otp: '1234'),
        throwsA(isA<TypeError>()),
      );
      expect(await tokens.access, 'OLD');
      expect(await tokens.refresh, 'OLDR');
    });

    test('a failed user write leaves no new tokens behind', () async {
      final tokens = MemoryTokenStore();
      await tokens.save(access: 'OLD', refresh: 'OLDR');
      failWriteKey = 'aqua.user';
      await expectLater(
        repo(tokens, {
          'data': {
            'user': user,
            'tokens': {'access': 'NEW', 'refresh': 'NEWR'},
          },
        }).verifyOtp(email: 'a@b.in', otp: '1234'),
        throwsA(isA<PlatformException>()),
      );
      expect(await tokens.access, isNull);
      expect(await tokens.refresh, isNull);
    });
  });

  test('a demo registration stores a hash, not the password', () async {
    _mockSecureStorage();
    const store = FlutterSecureStorage();
    const reg = CustomerRegistration(
      firstName: 'New',
      lastName: 'Owner',
      email: 'newowner@example.in',
      phoneNumber: '9999999999',
      address: 'Street',
      district: 'D',
      state: 'S',
      pincode: '600001',
      gstNumber: '',
      password: 'Secret#1',
      confirmPassword: 'Secret#1',
    );
    await FakeAuthRepository(store: store).registerCustomer(reg);
    expect(_secure['aqua.demoAccounts'], isNot(contains('Secret#1')));
    expect(_secure['aqua.demoAccounts'], isNot(contains('password"')));

    // A restored session (new repository, same store) still checks the password.
    final again = FakeAuthRepository(store: store);
    await expectLater(
      again.login(email: 'newowner@example.in', password: 'nope'),
      throwsA(isA<ApiError>().having((e) => e.status, 'status', 401)),
    );
    expect(
      await again.login(email: 'newowner@example.in', password: 'Secret#1'),
      isNull, // customers: OTP step follows
    );
  });

  group('auto time check', () {
    const channel = MethodChannel('in.co.softland.aquacommunica/device');

    tearDown(() {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, null);
      debugDefaultTargetPlatformOverride = null;
    });

    Future<bool> autoTime() => ProviderContainer().read(autoTimeProvider)();

    test('a timeout on Android is not shown to be automatic', () async {
      debugDefaultTargetPlatformOverride = TargetPlatform.android;
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(
            channel,
            (_) => Completer<Object?>().future,
          );
      expect(await autoTime(), isFalse);
    });

    test('the answer is used when given', () async {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, (_) async => false);
      expect(await autoTime(), isFalse);
    });

    test('a platform error on iOS counts as automatic', () async {
      debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(
            channel,
            (_) async => throw PlatformException(code: 'x'),
          );
      expect(await autoTime(), isTrue);
    });
  });
}
