// Dummy HTTP server: checks that HttpAuthRepository and HttpAquaApi send
// exactly what the server docs / spec v1.1 section 12 expect, and read the
// documented replies (APK API PDFs of 9 Dec 2026).
import 'dart:convert';
import 'dart:typed_data';

import 'package:aqua_communica/ble/device_activation.dart';
import 'package:aqua_communica/core/api_client.dart';
import 'package:aqua_communica/core/api_error.dart';
import 'package:aqua_communica/core/config.dart';
import 'package:aqua_communica/core/token_store.dart';
import 'package:aqua_communica/data/aqua_api.dart';
import 'package:aqua_communica/data/auth_repository.dart';
import 'package:aqua_communica/data/models.dart';
import 'package:dio/dio.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';

class Req {
  Req(this.method, this.path, this.query, this.headers, this.body);
  final String method, path;
  final Map<String, dynamic> query, headers;
  final dynamic body;
}

typedef Handler = (int, Object?) Function(Req r);

class DummyServer implements HttpClientAdapter {
  final routes = <String, Handler>{};
  final log = <Req>[];

  void on(String method, String path, Handler h) => routes['$method $path'] = h;

  @override
  Future<ResponseBody> fetch(
    RequestOptions o,
    Stream<Uint8List>? body,
    Future<void>? cancel,
  ) async {
    final raw = body == null
        ? ''
        : utf8.decode(await body.expand((c) => c).toList());
    final r = Req(
      o.method,
      o.path,
      o.queryParameters,
      o.headers,
      raw.isEmpty ? null : jsonDecode(raw),
    );
    log.add(r);
    final h = routes['${o.method} ${o.path}'];
    final (code, data) = h == null
        ? (
            404,
            {
              'error': {'code': 'NOT_FOUND', 'message': 'Not found'},
            },
          )
        : h(r);
    return ResponseBody.fromString(
      data == null ? '' : jsonEncode(data),
      code,
      headers: {
        Headers.contentTypeHeader: [Headers.jsonContentType],
      },
    );
  }

  @override
  void close({bool force = false}) {}
}

const apk = AppConfig.apkPrefix;
const v1 = AppConfig.dataApiPath;

void main() {
  late DummyServer server;
  late MemoryTokenStore tokens;
  late Dio dio;
  late HttpAuthRepository auth;
  late HttpAquaApi api;

  setUp(() {
    FlutterSecureStorage.setMockInitialValues({});
    server = DummyServer();
    tokens = MemoryTokenStore();
    dio = buildDio(
      tokens: tokens,
      onSessionExpired: () {},
      baseUrl: 'https://dummy',
      adapter: server,
    );
    auth = HttpAuthRepository(dio, tokens);
    api = HttpAquaApi(dio);
  });

  group('APK auth API', () {
    const ravi = CustomerRegistration(
      firstName: 'Ravi',
      lastName: 'Kumar',
      email: ' Ravi.Kumar@example.com ',
      phoneNumber: '9876543210',
      address: '12, Gandhi Street, RS Puram',
      district: 'Coimbatore',
      state: 'Tamil Nadu',
      pincode: '641002',
      gstNumber: '33ABCDE1234F1Z5',
      password: 'Secret@123',
      confirmPassword: 'Secret@123',
    );

    test('register sends the create-parent-user body, no token', () async {
      server.on(
        'POST',
        '$apk/create-parent-user/',
        (r) => (
          201,
          {
            'success': true,
            'message': 'Parent user created successfully.',
            'data': {
              'user': {
                'id': 12,
                'email': 'ravi.kumar@example.com',
                'role': 'parent_user',
              },
            },
          },
        ),
      );
      expect(await auth.registerCustomer(ravi), 'ravi.kumar@example.com');
      expect(server.log.single.headers['Authorization'], isNull);
      expect(server.log.single.body, {
        'first_name': 'Ravi',
        'last_name': 'Kumar',
        'email': 'ravi.kumar@example.com',
        'state': 'Tamil Nadu',
        'district': 'Coimbatore',
        'phone_number': '9876543210',
        'address': '12, Gandhi Street, RS Puram',
        'pincode': '641002',
        'gst_number': '33ABCDE1234F1Z5',
        'password': 'Secret@123',
        'confirm_password': 'Secret@123',
        'client_type': 'direct',
      });
      expect(await tokens.refresh, isNull, reason: 'not signed in yet');
    });

    test('register leaves out an empty GST number', () {
      final j = CustomerRegistration.fromJson(
        {...ravi.toJson()}..remove('gst_number'),
      ).toJson();
      expect(j.containsKey('gst_number'), isFalse);
      expect(j['email'], 'ravi.kumar@example.com');
    });

    test('register errors carry the field messages', () async {
      server.on(
        'POST',
        '$apk/create-parent-user/',
        (r) => (
          400,
          {
            'success': false,
            'message': 'Validation failed.',
            'errors': {
              'email': ['Email already exists.'],
            },
          },
        ),
      );
      await expectLater(
        auth.registerCustomer(ravi),
        throwsA(
          isA<ApiError>().having((e) => e.fieldErrors['email'], 'email', [
            'Email already exists.',
          ]),
        ),
      );
    });

    test('login sends email, password, install uid, force; no token', () async {
      server.on(
        'POST',
        '$apk/login/',
        (r) => (
          200,
          {
            'success': true,
            'message': 'Login verification code sent to your email.',
            'data': {'otp_required': true},
          },
        ),
      );
      await auth.login(email: ' user@example.com ', password: 'pw');
      await auth.login(email: 'user@example.com', password: 'pw', force: true);
      final a = server.log[0], b = server.log[1];
      expect(a.body['email'], 'user@example.com');
      expect(a.body['password'], 'pw');
      expect(a.body['force'], false);
      expect(b.body['force'], true);
      expect(a.body['uid'], isNotEmpty);
      expect(a.body['uid'], b.body['uid'], reason: 'install id is stable');
      expect(a.headers['Authorization'], isNull);
    });

    test('login errors carry the server message and code', () async {
      final cases = <(int, Map<String, Object?>, String)>[
        (
          401,
          {
            'success': false,
            'message': 'Invalid email or password.',
            'errors': null,
            'code': 'authentication_failed',
          },
          'Invalid email or password.',
        ),
        (
          403,
          {
            'success': false,
            'message': 'Your account is inactive.',
            'errors': null,
            'code': 'permission_denied',
          },
          'Your account is inactive.',
        ),
        (
          503,
          {
            'success': false,
            'message': 'Unable to send the login verification code.',
            'errors': null,
            'code': 'email_delivery_unavailable',
          },
          'Unable to send the login verification code.',
        ),
      ];
      for (final (code, body, msg) in cases) {
        server.on('POST', '$apk/login/', (_) => (code, body));
        await expectLater(
          auth.login(email: 'a@b.co', password: 'x'),
          throwsA(isA<ApiError>().having((e) => e.message, 'message', msg)),
        );
      }
    });

    test('409 session_active is detected', () async {
      server.on(
        'POST',
        '$apk/login/',
        (_) => (
          409,
          {
            'success': false,
            'message': 'This account is already logged in on another device.',
            'errors': null,
            'code': 'session_active',
          },
        ),
      );
      await expectLater(
        auth.login(email: 'a@b.co', password: 'x'),
        throwsA(
          isA<ApiError>().having((e) => e.isSessionActive, 'session', isTrue),
        ),
      );
    });

    test('400 validation errors expose field messages', () async {
      server.on(
        'POST',
        '$apk/login/',
        (_) => (
          400,
          {
            'success': false,
            'message': 'Validation failed.',
            'errors': {
              'email': ['Enter a valid email address.'],
            },
          },
        ),
      );
      try {
        await auth.login(email: 'bad', password: 'x');
        fail('should throw');
      } on ApiError catch (e) {
        expect(e.display, 'Enter a valid email address.');
      }
    });

    test(
      'OTP-pending login exposes the role when the server sends it',
      () async {
        server.on(
          'POST',
          '$apk/login/',
          (_) => (
            200,
            {
              'success': true,
              'message': 'OTP sent',
              'data': {
                'user': {'email': 'user@example.com', 'role': 'parent_user'},
              },
            },
          ),
        );
        expect(
          await auth.login(email: 'user@example.com', password: 'x'),
          isNull,
        );
        expect(auth.pendingRole, UserRole.parentUser);

        // No role in the response: unknown, the app checks after the OTP.
        server.on(
          'POST',
          '$apk/login/',
          (_) => (200, {'success': true, 'message': 'OTP sent', 'data': {}}),
        );
        expect(
          await auth.login(email: 'user@example.com', password: 'x'),
          isNull,
        );
        expect(auth.pendingRole, isNull);
      },
    );

    test('verify-otp stores tokens and user; restore after restart', () async {
      server.on('POST', '$apk/login/verify-otp/', (r) {
        expect(r.body, {'email': 'user@example.com', 'otp': '0427'});
        return (
          200,
          {
            'success': true,
            'message': 'Login successful',
            'data': {
              'user': {
                'id': 27,
                'email': 'user@example.com',
                'first_name': 'Sam',
                'last_name': 'Example',
                'role': 'parent_user',
                'is_verified': true,
              },
              'tokens': {'refresh': 'R1', 'access': 'A1'},
            },
          },
        );
      });
      final u = await auth.verifyOtp(email: 'user@example.com', otp: '0427');
      expect(u.name, 'Sam Example');
      expect(u.role, UserRole.parentUser);
      expect(await tokens.access, 'A1');
      expect(await tokens.refresh, 'R1');
      // "App restart": a new repository over the same storage.
      final again = await HttpAuthRepository(dio, tokens).restore();
      expect(again?.email, 'user@example.com');
      expect(again?.role, UserRole.parentUser);
    });

    test('logout sends Bearer + refresh and clears local session', () async {
      await tokens.save(access: 'A1', refresh: 'R1');
      server.on('POST', '$apk/logout/', (r) {
        expect(r.headers['Authorization'], 'Bearer A1');
        expect(r.body, {'refresh': 'R1'});
        return (
          200,
          {'success': true, 'message': 'Logout successful.', 'data': null},
        );
      });
      await auth.logout();
      expect(await tokens.refresh, isNull);
      expect(await auth.restore(), isNull);
    });

    test('logout after the access token expired ends the session', () async {
      await tokens.save(access: 'A1', refresh: 'R1');
      final ended = <Object?>[];
      server.on('POST', '$apk/logout/', (r) {
        if (r.headers['Authorization'] != 'Bearer A2') {
          return (401, {'success': false, 'message': 'Token expired'});
        }
        final token = (r.body as Map)['refresh'];
        // R1 was blacklisted by the rotation.
        if (token != 'R2') {
          return (400, {'success': false, 'message': 'Validation failed.'});
        }
        ended.add(token);
        return (200, {'success': true, 'data': null});
      });
      server.on(
        'POST',
        AppConfig.refreshPath,
        (_) => (200, {'access': 'A2', 'refresh': 'R2'}),
      );
      await auth.logout();
      expect(ended, ['R2']);
      expect(await tokens.refresh, isNull);
    });

    test(
      'logout still clears locally when the server says the token is dead',
      () async {
        await tokens.save(access: 'A1', refresh: 'R1');
        server.on(
          'POST',
          '$apk/logout/',
          (_) => (
            401,
            {
              'success': false,
              'message': 'Token is invalid or expired',
              'code': 'token_not_valid',
            },
          ),
        );
        server.on(
          'POST',
          AppConfig.refreshPath,
          (_) => (401, {'detail': 'Token is blacklisted'}),
        );
        await auth.logout();
        expect(await tokens.refresh, isNull);
      },
    );

    test('device-types: reads the types and their Bluetooth names', () async {
      await tokens.save(access: 'A1', refresh: 'R1');
      Map<String, Object?> type(String t, String label, String? name) => {
        'device_type': t,
        'label': label,
        'default_bt_name': name,
      };
      server.on('GET', '$apk/device-types/', (r) {
        expect(r.headers['Authorization'], 'Bearer A1');
        return (
          200,
          {
            'success': true,
            'message': 'Device types fetched successfully.',
            'data': [
              type('repeater_l1', 'Repeater Level 1', 'SILRP'),
              type('transmitter', 'Transmitter', 'SILTX'),
              type('new_type', 'New type', 'SILBTNW'),
              // Without a name every device would pass the scan filter.
              type('gateway', 'Gateway', ''),
              type('receiver', 'Receiver', null),
            ],
          },
        );
      });
      final types = await auth.activationTypes();
      expect(
        [for (final t in types) (t.deviceType, t.label, t.bluetoothName)],
        [
          ('repeater_l1', 'Repeater FR#1', 'SILRP'),
          ('transmitter', 'Transmitter (TX)', 'SILTX'),
          ('new_type', 'New type', 'SILBTNW'),
        ],
      );
    });

    test('device-types: 403 keeps the message; an empty list fails', () async {
      await tokens.save(access: 'A1', refresh: 'R1');
      Matcher fails(String m) =>
          throwsA(isA<ApiError>().having((e) => e.message, 'message', m));
      const inactive = 'Your profile is not active. Contact admin.';
      server.on(
        'GET',
        '$apk/device-types/',
        (_) => (403, {'success': false, 'message': inactive, 'data': null}),
      );
      await expectLater(auth.activationTypes(), fails(inactive));
      server.on(
        'GET',
        '$apk/device-types/',
        (_) => (200, {'success': true, 'message': '', 'data': []}),
      );
      await expectLater(
        auth.activationTypes(),
        fails('The server sent no device types.'),
      );
    });

    test('create-device: sends type and time, reads the identity', () async {
      await tokens.save(access: 'A1', refresh: 'R1');
      server.on('POST', '$apk/create-device/', (r) {
        expect(r.headers['Authorization'], 'Bearer A1');
        expect(r.body['device_type'], 'transmitter');
        expect(
          r.body['date_time'],
          matches(r'^\d{4}-\d\d-\d\dT\d\d:\d\d:\d\dZ$'),
        );
        return (
          201,
          {
            'success': true,
            'message': 'Device created successfully.',
            'data': {
              'id': 42,
              'device_type': 'transmitter',
              'sl_no': '202612TX00000001',
              'uid': '10000001',
              'secret_code': '0123456789ABCDEF0123456789ABCDEF0123456789ABCDEF0123456789ABCDEF',
              'bt_name': 'SILTX0001',
              'validity_from': '2026-12-16',
              'validity_to': '2031-12-16',
              'licence_check_enable': 0,
            },
          },
        );
      });
      final d = await auth.createDevice('transmitter');
      expect(d.serialNumber, '202612TX00000001');
      expect(d.uid, '10000001');
      expect(
        d.secretCode,
        '0123456789ABCDEF0123456789ABCDEF0123456789ABCDEF0123456789ABCDEF',
      );
      expect(d.bluetoothName, 'SILTX0001');
      expect(d.validTo, '2031-12-16');
    });

    test('create-device: 409 keeps the message and is not repeated', () async {
      await tokens.save(access: 'A1', refresh: 'R1');
      server.on(
        'POST',
        '$apk/create-device/',
        (_) => (
          409,
          {
            'success': false,
            'message': 'No UID left for this device class.',
            'data': null,
          },
        ),
      );
      await expectLater(
        auth.createDevice('gateway'),
        throwsA(
          isA<ApiError>().having(
            (e) => e.message,
            'message',
            'No UID left for this device class.',
          ),
        ),
      );
      expect(server.log, hasLength(1));
    });

    test('create-device: 400 data envelope gives field errors', () async {
      await tokens.save(access: 'A1', refresh: 'R1');
      server.on(
        'POST',
        '$apk/create-device/',
        (_) => (
          400,
          {
            'success': false,
            'message': 'Device creation failed.',
            'data': {
              'device_type': ['"x" is not a valid choice.'],
            },
          },
        ),
      );
      try {
        await auth.createDevice('x');
        fail('should throw');
      } on ApiError catch (e) {
        expect(e.fieldErrors['device_type'], ['"x" is not a valid choice.']);
      }
    });

    test('device-details of an unknown number: 404 device_not_found gets its own message', () async {
      await tokens.save(access: 'A1', refresh: 'R1');
      server.on(
        'POST',
        '$apk/device-details/',
        (_) => (
          404,
          {
            'success': false,
            'message': 'Device not found.',
            'code': 'device_not_found',
            'data': null,
          },
        ),
      );
      await expectLater(
        auth.deviceDetails('NOPE1'),
        throwsA(
          isA<ApiError>()
              .having((e) => e.code, 'code', 'device_not_found')
              .having((e) => e.status, 'status', 404),
        ),
      );
    });
    test(
      'device-registration-status: success and fail, repeats accepted',
      () async {
        await tokens.save(access: 'A1', refresh: 'R1');
        final bodies = <Map<String, Object?>>[];
        server.on('POST', '$apk/device-registration-status/', (r) {
          bodies.add(Map<String, Object?>.from(r.body as Map));
          return (201, {'success': true, 'message': 'ok', 'data': {}});
        });
        await auth.reportRegistration(
          serialNumber: 'TX1',
          deviceType: 'transmitter',
          success: true,
          email: 'prod@example.com',
        );
        expect(bodies.single, {
          'serial_number': 'TX1',
          'registration_status': 'success',
          'device_type': 'transmitter',
          'email': 'prod@example.com',
        });
      },
    );
    test(
      'device-registration-status: the reply names a re-issued serial',
      () async {
        await tokens.save(access: 'A1', refresh: 'R1');
        server.on('POST', '$apk/device-registration-status/', (r) {
          return (
            201,
            {
              'success': true,
              'message': 'ok',
              'data': {'replaces': 'OLD1'},
            },
          );
        });
        final old = await auth.reportRegistration(
          serialNumber: 'NEW1',
          deviceType: 'transmitter',
          success: true,
          email: 'prod@example.com',
        );
        expect(old.replaces, 'OLD1');
        expect(old.repeat, isFalse);
      },
    );
    test(
      'device-registration-status: a repeated success is flagged as repeat',
      () async {
        await tokens.save(access: 'A1', refresh: 'R1');
        server.on('POST', '$apk/device-registration-status/', (r) {
          return (
            409,
            {'success': false, 'message': 'x', 'code': 'already_registered'},
          );
        });
        final reply = await auth.reportRegistration(
          serialNumber: 'NEW1',
          deviceType: 'transmitter',
          success: true,
          email: 'prod@example.com',
        );
        expect(reply.replaces, isNull);
        expect(reply.repeat, isTrue);
      },
    );
    test(
      'device-registration-status: a repeated success (409) counts as done',
      () async {
        await tokens.save(access: 'A1', refresh: 'R1');
        server.on(
          'POST',
          '$apk/device-registration-status/',
          (_) => (
            409,
            {
              'success': false,
              'message': 'Device is already registered.',
              'code': 'already_registered',
              'data': null,
            },
          ),
        );
        await auth.reportRegistration(
          serialNumber: 'TX1',
          deviceType: 'transmitter',
          success: true,
          email: 'prod@example.com',
        );
      },
    );
    test('device-registration-status: a repeated fail (404) counts as done; other errors stay', () async {
      await tokens.save(access: 'A1', refresh: 'R1');
      server.on(
        'POST',
        '$apk/device-registration-status/',
        (_) => (
          404,
          {
            'success': false,
            'message': 'Device not found.',
            'code': null,
            'data': null,
          },
        ),
      );
      await auth.reportRegistration(
        serialNumber: 'TX1',
        deviceType: 'transmitter',
        success: false,
        email: 'prod@example.com',
      );
      server.on(
        'POST',
        '$apk/device-registration-status/',
        (_) => (
          500,
          {'success': false, 'message': 'boom', 'code': null, 'data': null},
        ),
      );
      await expectLater(
        auth.reportRegistration(
          serialNumber: 'TX1',
          deviceType: 'transmitter',
          success: true,
          email: 'prod@example.com',
        ),
        throwsA(isA<ApiError>()),
      );
    });
    test('A-10: success report for a reset number: 404 device_reset is a reply, not an error', () async {
      await tokens.save(access: 'A1', refresh: 'R1');
      server.on(
        'POST',
        '$apk/device-registration-status/',
        (_) => (
          404,
          {
            'success': false,
            'message': 'Device not found.',
            'code': 'device_reset',
            'data': null,
          },
        ),
      );
      final reply = await auth.reportRegistration(
        serialNumber: 'TX1',
        deviceType: 'transmitter',
        success: true,
        email: 'prod@example.com',
      );
      expect(reply.reset, isTrue);
    });
    test(
      'device-details of a reset number: 404 device_reset gets its own message',
      () async {
        await tokens.save(access: 'A1', refresh: 'R1');
        server.on(
          'POST',
          '$apk/device-details/',
          (_) => (
            404,
            {
              'success': false,
              'message': 'Device not found.',
              'code': 'device_reset',
              'data': {'reset': true, 'sl_no': 'OLD3'},
            },
          ),
        );
        await expectLater(
          auth.deviceDetails('OLD3'),
          throwsA(
            isA<ApiError>()
                .having((e) => e.code, 'code', 'device_reset')
                .having(
                  (e) => e.message,
                  'message',
                  startsWith('This number was reset'),
                ),
          ),
        );
      },
    );
    test(
      'device-details of an old device: no identity, the server message',
      () async {
        await tokens.save(access: 'A1', refresh: 'R1');
        server.on(
          'POST',
          '$apk/device-details/',
          (_) => (
            200,
            {
              'success': true,
              'data': {
                'sl_no': 'OLD2',
                'device_type': 'transmitter',
                'configurable': false,
                'configure_problem': 'needs_reissue',
                'configure_message': 'Re-issue this device before changing it.',
                'secret_code': null,
                'enc_uid': null,
                'proof': null,
                'assigned': true,
                'can_reset': false,
                'bt_address': 'EE:FF',
              },
            },
          ),
        );
        final found = await auth.deviceDetails('OLD2');
        expect(found.configurable, isFalse);
        expect(found.identity, isNull);
        expect(
          found.configureMessage,
          'Re-issue this device before changing it.',
        );
        expect(found.assigned, isTrue);
        expect(found.canReset, isFalse);
        expect(found.isReplaced('EE:FF'), isFalse);
      },
    );
    test('device-details, recreate-, reset-, replace-device: what is sent', () async {
      await tokens.save(access: 'A1', refresh: 'R1');
      Map<String, Object?> device(String serial) => {
        'id': 42,
        'device_type': 'transmitter',
        'sl_no': serial,
        'uid': '10000001',
        'secret_code':
            '0123456789ABCDEF0123456789ABCDEF0123456789ABCDEF0123456789ABCDEF',
        'bt_name': 'SILTX0001',
      };
      server.on('POST', '$apk/device-details/', (r) {
        expect(r.body, {'sl_no': 'OLD1'});
        return (
          200,
          {
            'success': true,
            'data': {...device('OLD1'), 'bt_address': 'AA:BB'},
          },
        );
      });
      server.on('POST', '$apk/recreate-device/', (r) {
        expect(r.body['device_type'], 'transmitter');
        // A-16: the old identity's secret, uid and proof never leave the phone.
        expect(r.body['previous'], {'sl_no': 'OLD1'});
        return (201, {'success': true, 'data': device('NEW1')});
      });
      server.on('POST', '$apk/reset-device/', (r) {
        expect(r.body['device'], {'sl_no': 'OLD1'});
        expect(r.body['cleared'], isTrue);
        expect(r.body.containsKey('date_time'), isTrue);
        return (200, {'success': true, 'data': null});
      });
      server.on('POST', '$apk/replace-device/', (r) {
        expect(r.body['device'], {'sl_no': 'OLD1'});
        expect(r.body['bt_address'], 'CC:DD');
        expect(r.body['old_unit'], 'released');
        return (200, {'success': true, 'data': null});
      });
      final found = await auth.deviceDetails('OLD1');
      expect(found.isReplaced('aa:bb'), isFalse);
      expect(found.isReplaced('CC:DD'), isTrue);
      expect(RegisteredDevice(found.identity!).isReplaced('CC:DD'), isFalse);
      final old = found.identity!;
      await auth.deviceReplaced(old, 'CC:DD', oldUnit: 'released');
      final now = await auth.createDevice('transmitter', previous: old);
      expect(now.serialNumber, 'NEW1');
      await auth.resetDevice(old);
      expect(server.log, hasLength(4));
    });

    test('release-device, device_type on reset and replace, can_release, 200 repeat', () async {
      await tokens.save(access: 'A1', refresh: 'R1');
      Map<String, Object?> device(String serial) => {
        'id': 42,
        'device_type': 'gateway',
        'sl_no': serial,
        'uid': '40000001',
        'secret_code':
            '0123456789ABCDEF0123456789ABCDEF0123456789ABCDEF0123456789ABCDEF',
        'bt_name': 'SILGW0001',
      };
      server.on('POST', '$apk/device-details/', (r) {
        return (
          200,
          {
            'success': true,
            'data': {...device('GW1'), 'can_release': true, 'cleared': false},
          },
        );
      });
      server.on('POST', '$apk/release-device/', (r) {
        expect(r.body['device'], {'sl_no': 'GW1'});
        expect(r.body['device_type'], 'gateway');
        expect(r.body['cleared'], isTrue);
        expect(r.body.containsKey('date_time'), isTrue);
        return (200, {'success': true, 'data': null});
      });
      server.on('POST', '$apk/reset-device/', (r) {
        expect(r.body['device_type'], 'gateway');
        return (200, {'success': true, 'data': null});
      });
      server.on('POST', '$apk/replace-device/', (r) {
        expect(r.body['device_type'], 'gateway');
        return (200, {'success': true, 'data': null});
      });
      server.on('POST', '$apk/device-registration-status/', (r) {
        return (
          200,
          {
            'success': true,
            'data': {'already_registered': true},
          },
        );
      });
      final found = await auth.deviceDetails('GW1');
      expect(found.canRelease, isTrue);
      expect(found.cleared, isFalse);
      final gw = found.identity!;
      await auth.releaseDevice(gw, cleared: true);
      await auth.resetDevice(gw);
      await auth.deviceReplaced(gw, 'EE:FF');
      final reply = await auth.reportRegistration(
        serialNumber: 'GW1',
        deviceType: 'gateway',
        success: true,
        email: 'p@example.com',
      );
      expect(reply.repeat, isTrue);
    });

    test('re-issue from the serial only sends sl_no as previous', () async {
      server.on('POST', '$apk/recreate-device/', (r) {
        expect(r.body['previous'], {'sl_no': 'OLD2'});
        return (
          201,
          {
            'success': true,
            'data': {
              'id': 43,
              'device_type': 'transmitter',
              'sl_no': 'NEW2',
              'uid': '10000002',
              'secret_code': '0123456789ABCDEF0123456789ABCDEF0123456789ABCDEF0123456789ABCDEF',
              'bt_name': 'SILTX0002',
            },
          },
        );
      });
      final now = await auth.createDevice(
        'transmitter',
        previousSerial: 'OLD2',
      );
      expect(now.serialNumber, 'NEW2');
    });
    test(
      'expired access token: refresh (rotating) and retry transparently',
      () async {
        await tokens.save(access: 'OLD', refresh: 'R1');
        server.on('POST', AppConfig.refreshPath, (r) {
          expect(r.body, {'refresh': 'R1'});
          return (200, {'access': 'NEW', 'refresh': 'R2'});
        });
        server.on(
          'GET',
          '$v1/sites',
          (r) => r.headers['Authorization'] == 'Bearer NEW'
              ? (200, {'items': [], 'next': null})
              : (
                  401,
                  {
                    'success': false,
                    'message': 'Token is invalid or expired',
                    'code': 'token_not_valid',
                  },
                ),
        );
        expect(await api.sites(), isEmpty);
        expect(await tokens.refresh, 'R2');
      },
    );
  });

  group('Spec v1.1 section 12 data API', () {
    setUp(() => tokens.save(access: 'A', refresh: 'R'));

    test('sites, level, device', () async {
      server.on(
        'GET',
        '$v1/sites',
        (_) => (
          200,
          [
            {
              'siteId': 'S1',
              'name': 'Home',
              'location': 'Thrissur',
              'path': '/kerala',
              'devices': [
                {'uid': '10000001', 'cls': 'TX'},
                {'uid': '50000001', 'cls': 'RX'},
              ],
            },
          ],
        ),
      );
      server.on(
        'GET',
        '$v1/sites/S1/level',
        (_) => (
          200,
          {
            'tx': '10000001',
            'lvl': 75,
            'flow': true,
            'patFault': false,
            'lowAlarm': false,
            'batt': null,
            'battMv': 3150,
            'at': '2026-12-11T10:00:00Z',
            'ageS': 12,
            'state': 'NORMAL',
            'pump': {'phase': 'RUNNING', 'leftS': 420},
          },
        ),
      );
      server.on(
        'GET',
        '$v1/devices/50000001',
        (_) => (
          200,
          {
            'uid': '50000001',
            'cls': 'RX',
            'type': 'B',
            'siteId': 'S1',
            'fw': '1.2.0',
            'online': false,
            'lastSeen': '2026-12-11T09:50:00Z',
            'status': {},
          },
        ),
      );
      final s = await api.sites();
      expect(s.single.byCls('RX')!.uid, '50000001');
      final l = await api.level('S1');
      expect(l.lvl, 75);
      expect(l.battMv, 3150);
      expect(l.pump.phase, PumpPhase.running);
      expect(l.pump.leftS, 420);
      final d = await api.device('50000001');
      expect(d.online, isFalse);
      expect(d.lastSeen, DateTime.utc(2026, 12, 11, 9, 50));
    });

    test('history query uses from/to/bucket', () async {
      server.on('GET', '$v1/devices/10000001/levels', (r) {
        expect(r.query['bucket'], '5m');
        expect(r.query['from'], endsWith('Z'));
        return (
          200,
          {
            'items': [
              {'t': '2026-12-11T10:00:00Z', 'lvl': 50, 'flow': false},
            ],
          },
        );
      });
      final pts = await api.levels(
        '10000001',
        DateTime(2026, 12, 10),
        DateTime(2026, 12, 11),
        '5m',
      );
      expect(pts.single.lvl, 50);
    });

    test('alerts and ack with note', () async {
      server.on(
        'GET',
        '$v1/alerts',
        (_) => (
          200,
          {
            'items': [
              {
                'id': 'A1',
                'type': 'COMM_LOSS',
                'severity': 'critical',
                'siteId': 'S1',
                'uid': '30000001',
                'state': 'ACTIVE',
                'raisedAt': '2026-12-11T10:00:00Z',
                'clearedAt': null,
                'detail': null,
                'ackBy': null,
                'ackAt': null,
                'note': null,
              },
            ],
            'next': null,
          },
        ),
      );
      server.on('POST', '$v1/alerts/A1/ack', (r) {
        expect(r.body, {'note': 'checked'});
        return (204, null);
      });
      final a = await api.alerts();
      expect(a.single.active, isTrue);
      expect(a.single.severity, AlertSeverity.critical);
      await api.ackAlert('A1', note: 'checked');
    });

    test(
      'pump command: body, Idempotency-Key, 202 cmdId, poll result',
      () async {
        server.on('POST', '$v1/devices/50000001/commands', (r) {
          expect(r.body, {'cmd': 'PUMP_START', 'args': {}});
          expect(r.headers['Idempotency-Key'], 'key-1');
          return (202, {'cmdId': 'C9'});
        });
        server.on(
          'GET',
          '$v1/commands/C9',
          (_) => (
            200,
            {
              'cmdId': 'C9',
              'state': 'DONE',
              'res': 2,
              'code': 'FULL',
              'leftS': 0,
            },
          ),
        );
        expect(
          await api.sendCommand(
            '50000001',
            'PUMP_START',
            idempotencyKey: 'key-1',
          ),
          'C9',
        );
        final st = await api.command('C9');
        expect(st.state, CommandState.done);
        expect(st.res, 2);
      },
    );

    test('spec error envelope {error:{code,message}} is shown', () async {
      server.on(
        'POST',
        '$v1/devices/50000001/commands',
        (_) => (
          400,
          {
            'error': {'code': 'FULL', 'message': 'Tank is full'},
          },
        ),
      );
      await expectLater(
        api.sendCommand('50000001', 'PUMP_START', idempotencyKey: 'k'),
        throwsA(
          isA<ApiError>().having((e) => e.message, 'message', 'Tank is full'),
        ),
      );
    });

    test('ble-command sends hex challenge and returns 32-byte frame', () async {
      server.on('POST', '$v1/devices/50000001/ble-command', (r) {
        expect(r.body, {
          'cmd': 1,
          'arg1': 0,
          'arg2': 0,
          'challenge': '0102030405060708',
        });
        expect(r.headers['Idempotency-Key'], 'k');
        return (200, {'frame': 'ab' * 32});
      });
      final f = await api.bleCommandFrame(
        '50000001',
        cmd: 1,
        challenge: [1, 2, 3, 4, 5, 6, 7, 8],
        idempotencyKey: 'k',
      );
      expect(f.length, 32);
    });
  });
}
