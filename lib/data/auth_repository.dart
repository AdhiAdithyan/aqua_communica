import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:dio/dio.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:intl/intl.dart';
import 'package:uuid/uuid.dart';

import '../ble/device_activation.dart';
import '../core/api_client.dart';
import '../core/api_error.dart';
import '../core/config.dart';
import '../core/token_store.dart';
import 'models.dart';

/// Live APK auth endpoints (AquaCommunica server, 9 Dec 2026):
/// - POST /AQUACOMMUNICA/apk/login/            -> emails a 4-digit OTP
/// - POST /AQUACOMMUNICA/apk/login/verify-otp/ -> user + tokens
/// - POST /AQUACOMMUNICA/apk/create-parent-user/ -> new customer account
/// - POST /AQUACOMMUNICA/apk/logout/           -> blacklists refresh
/// - POST /AQUACOMMUNICA/apk/create-device/  -> production role only
///
/// On the server, not yet verified against the app (docs/API.md), production
/// role only:
/// - POST /AQUACOMMUNICA/apk/device-details/
/// - POST /AQUACOMMUNICA/apk/recreate-device/
/// - POST /AQUACOMMUNICA/apk/reset-device/
/// - POST /AQUACOMMUNICA/apk/replace-device/
abstract class AuthRepository {
  /// Creates a customer account (parent_user) without signing in. Returns the
  /// email to sign in with, as the server stored it.
  Future<String> registerCustomer(CustomerRegistration r);

  /// Email + password sign-in. Returns the user when the server signs in
  /// directly (staff: no OTP), or null when it emailed an OTP (customers, and
  /// today's live server for everyone): then call [verifyOtp].
  /// Throws [ApiError]; `isSessionActive` means ask, then retry with force.
  Future<AppUser?> login({
    required String email,
    String? password,
    bool force = false,
  });

  /// Role of the account an OTP was just emailed to, when the login response
  /// names it (null otherwise). Lets the app turn away an account that
  /// belongs to the other app before the user waits for a code.
  UserRole? get pendingRole;

  Future<AppUser> verifyOtp({required String email, required String otp});
  Future<void> logout();
  Future<AppUser?> restore();

  /// Product types for "Give Life To Device", with their Bluetooth names.
  Future<List<ActivationType>> activationTypes();

  /// Asks the server for a new device identity. Every call uses one up.
  /// With [previous], the details the device holds now, the server deletes
  /// those and creates the new ones in their place. With only [previousSerial]
  /// (a device that cannot be read over Bluetooth), the server gets the serial
  /// number alone as `previous`.
  Future<CreatedDevice> createDevice(
    String deviceType, {
    CreatedDevice? previous,
    String? previousSerial,
  });

  /// What is registered under [serialNumber].
  Future<RegisteredDevice> deviceDetails(String serialNumber);

  /// Tells the server that the device at Bluetooth [address] now holds
  /// [identity], in place of the one before. [oldUnit] says what happened to
  /// that one: `cleared` (it answered the clear) or `released` (dead or lost);
  /// the server refuses the replace without it (409 old_unit_not_cleared) while
  /// [RegisteredDevice.unitHoldsNumber]. Safe to repeat.
  Future<void> deviceReplaced(
    CreatedDevice identity,
    String address, {
    String? oldUnit,
  });

  /// Tells the server that the device holding [identity] was cleared: it
  /// leaves its mapping and becomes unregistered (dead). Safe to repeat.
  /// Only after the unit answered the clear, or its check showed it is blank:
  /// the call tells the server so (`cleared`: true).
  /// [deadOrLost]: the user confirmed that the unit cannot be cleared.
  Future<void> resetDevice(CreatedDevice identity, {bool deadOrLost = false});

  /// Releases a device that belongs to a customer or dealer, so that it can be
  /// reset. [cleared]: the unit answered the clear over Bluetooth.
  /// [deadOrLost]: the user confirmed that it cannot be cleared. Safe to repeat.
  Future<void> releaseDevice(
    CreatedDevice identity, {
    required bool cleared,
    bool deadOrLost = false,
  });

  /// Reports the result of giving [serialNumber] its details. success keeps
  /// the device registered. fail deletes the device row on the server: only
  /// for a number the device never took (it still holds nothing).
  /// A repeated report is accepted: 409 already_registered after success,
  /// 404 after fail. See [RegistrationReply].
  Future<RegistrationReply> reportRegistration({
    required String serialNumber,
    required String deviceType,
    required bool success,
    required String email,
  });
}

/// The server's answer to a registration report. [replaces] is the old serial
/// number when the server moved owner and tanks to this device (a re-issue).
/// [repeat] is set when an earlier report was already accepted, so the server
/// does not repeat [replaces]: the move happened then.
class RegistrationReply {
  const RegistrationReply({
    this.replaces,
    this.repeat = false,
    this.reset = false,
  });
  final String? replaces;
  final bool repeat;

  /// The number was reset on the server: the report can never be accepted (A-10).
  final bool reset;
}

/// A new customer's details. Only the GST number may be empty: not every
/// customer has one. Without a password it is the new owner of a transfer:
/// the server creates the password and emails it.
class CustomerRegistration {
  const CustomerRegistration({
    required this.firstName,
    required this.lastName,
    required this.email,
    required this.phoneNumber,
    required this.address,
    required this.district,
    required this.state,
    required this.pincode,
    required this.gstNumber,
    this.password,
    this.confirmPassword,
  });
  final String firstName, lastName, email, phoneNumber, address;
  final String district, state, pincode, gstNumber;
  final String? password, confirmPassword;

  Map<String, dynamic> toJson() => {
    'first_name': firstName,
    'last_name': lastName,
    'email': email.trim().toLowerCase(),
    'state': state,
    'district': district,
    'phone_number': phoneNumber,
    'address': address,
    'pincode': pincode,
    if (gstNumber.isNotEmpty) 'gst_number': gstNumber,
    if (password != null) ...{
      'password': password,
      'confirm_password': confirmPassword,
      // Customers who register themselves are not a dealer's.
      'client_type': 'direct',
    },
  };

  factory CustomerRegistration.fromJson(Map j) => CustomerRegistration(
    firstName: '${j['first_name']}',
    lastName: '${j['last_name']}',
    email: '${j['email']}',
    phoneNumber: '${j['phone_number']}',
    address: '${j['address']}',
    district: '${j['district']}',
    state: '${j['state']}',
    pincode: '${j['pincode']}',
    gstNumber: '${j['gst_number'] ?? ''}',
    password: j['password'] as String?,
    confirmPassword: j['confirm_password'] as String?,
  );
}

/// Labels for the device types. The server sends `repeater` for both repeater
/// levels; `repeater_l1` and `repeater_l2` are display names only.
const deviceTypes = <String, String>{
  'transmitter': 'Transmitter (TX)',
  'repeater': 'Repeater',
  'repeater_l1': 'Repeater FR#1',
  'repeater_l2': 'Repeater FR#2',
  'gateway': 'Gateway',
  'receiver': 'Receiver',
};

/// The server's `device_type` for [t]. Repeater FR#1 and FR#2 are one type on
/// the server; `create-device`, `recreate-device` and
/// `device-registration-status` accept only `repeater`.
String serverDeviceType(String t) =>
    t == 'repeater_l1' || t == 'repeater_l2' ? 'repeater' : t;

class HttpAuthRepository implements AuthRepository {
  HttpAuthRepository(this._dio, this._tokens, [FlutterSecureStorage? s])
    : _store = s ?? const FlutterSecureStorage();

  final Dio _dio;
  final TokenStore _tokens;
  final FlutterSecureStorage _store;
  static const _kUser = 'aqua.user';
  static const _kInstall = 'aqua.installId';

  /// Stable per-install identifier, sent as `uid` so the server can tell
  /// this phone's session from another one.
  Future<String> _installId() async {
    var id = await _store.read(key: _kInstall);
    if (id == null) {
      id = const Uuid().v4();
      await _store.write(key: _kInstall, value: id);
    }
    return id;
  }

  Future<Map> _post(
    String path,
    Object body, {
    bool auth = true,
    bool noReply = false,
  }) async {
    try {
      final r = await _dio.post(
        path,
        data: body,
        options: auth ? null : AuthInterceptor.noAuth(),
      );
      final data = r.data;
      if (data is Map) return data;
      // noReply: the caller ignores the body, so an empty 2xx (204) is success.
      // A captive portal page or any other body is not.
      if (noReply && (data == null || data == '')) return {};
      throw ApiError(
        'The server sent an unexpected reply.',
        status: r.statusCode,
      );
    } on DioException catch (e) {
      throw ApiError.fromDio(e);
    }
  }

  @override
  Future<AppUser?> login({
    required String email,
    String? password,
    bool force = false,
  }) async {
    pendingRole = null;
    final body = await _post('${AppConfig.apkPrefix}/login/', {
      'email': email.trim(),
      'password': ?password,
      'uid': await _installId(),
      'force': force,
    }, auth: false);
    final data = body['data'];
    if (data is Map && data['tokens'] is Map) return _signedIn(data);
    pendingRole = _roleOf(data);
    return null;
  }

  @override
  Future<String> registerCustomer(CustomerRegistration r) async {
    final sent = r.toJson();
    final body = await _post(
      '${AppConfig.apkPrefix}/create-parent-user/',
      sent,
      auth: false,
    );
    final data = body['data'];
    final user = data is Map ? data['user'] : null;
    return '${(user is Map ? user['email'] : null) ?? sent['email']}';
  }

  @override
  UserRole? pendingRole;

  /// `data.role` or `data.user.role` of an OTP-pending login response.
  static UserRole? _roleOf(Object? data) {
    if (data is! Map) return null;
    final user = data['user'];
    final raw = data['role'] ?? (user is Map ? user['role'] : null);
    if (raw is! String) return null;
    final r = UserRole.parse(raw);
    return r == UserRole.unknown ? null : r;
  }

  @override
  Future<AppUser> verifyOtp({
    required String email,
    required String otp,
  }) async {
    final body = await _post('${AppConfig.apkPrefix}/login/verify-otp/', {
      'email': email.trim(),
      'otp': otp,
    }, auth: false);
    final data = body['data'];
    if (data is! Map) throw ApiError('The server sent no session.');
    return _signedIn(data);
  }

  /// Stores tokens and user from `{user, tokens}`.
  Future<AppUser> _signedIn(Map data) async {
    const unexpected = 'The server sent an unexpected reply.';
    final tokens = data['tokens'];
    final access = tokens is Map ? tokens['access'] : null;
    final refresh = tokens is Map ? tokens['refresh'] : null;
    if (access is! String || access.isEmpty) throw ApiError(unexpected);
    if (refresh is! String || refresh.isEmpty) throw ApiError(unexpected);
    // Parse the user before anything is saved.
    final userJson = data['user'];
    if (userJson is! Map) throw ApiError(unexpected);
    final AppUser user;
    try {
      user = AppUser.fromJson(userJson);
    } catch (_) {
      throw ApiError(unexpected);
    }
    try {
      await _tokens.save(access: access, refresh: refresh);
    } catch (_) {
      await _clearQuietly();
      throw ApiError(
        'The sign-in could not be saved on this phone. Try again.',
      );
    }
    try {
      await _store.write(key: _kUser, value: jsonEncode(user.toJson()));
    } catch (_) {
      // New tokens with the old account's user record would show the wrong user.
      await _clearQuietly();
      throw ApiError(
        'The sign-in could not be saved on this phone. Try again.',
      );
    }
    return user;
  }

  Future<void> _clearQuietly() async {
    try {
      await _tokens.clear();
    } catch (_) {
      // Nothing more to do: the caller reports the failed sign-in.
    }
  }

  @override
  Future<void> logout() async {
    final refresh = await _tokens.refresh;
    Future<void> end(String token) =>
        _post('${AppConfig.apkPrefix}/logout/', {'refresh': token});
    try {
      if (refresh != null) {
        try {
          await end(refresh);
        } on ApiError {
          // An expired access token was refreshed on the way, which replaced
          // the refresh token in the body: end the session with the new one,
          // or the server keeps it open and the next login gets a 409.
          final rotated = await _tokens.refresh;
          if (rotated == null || rotated == refresh) rethrow;
          await end(rotated);
        }
      }
    } catch (_) {
      // Session already gone on the server, no connection, or a reply without
      // a body: still clear locally.
    } finally {
      await _tokens.clear();
      await _store.delete(key: _kUser);
    }
  }

  @override
  Future<AppUser?> restore() async {
    final refresh = await _tokens.refresh;
    // An expired refresh token would be refused: no session to restore.
    if (refresh == null || AuthInterceptor.jwtExpired(refresh)) return null;
    final raw = await _store.read(key: _kUser);
    return raw == null ? null : AppUser.fromJson(jsonDecode(raw) as Map);
  }

  @override
  Future<List<ActivationType>> activationTypes() async {
    final Object? body;
    try {
      final r = await _dio.get('${AppConfig.apkPrefix}/device-types/');
      body = r.data;
    } on DioException catch (e) {
      throw ApiError.fromDio(e);
    }
    final items = body is Map ? body['data'] : null;
    final types = [
      if (items is List)
        for (final j in items)
          if (j is Map) ?ActivationType.fromJson(j),
    ];
    if (types.isEmpty) throw ApiError('The server sent no device types.');
    return types;
  }

  /// Whole seconds, UTC: 2026-12-16T10:30:00Z
  static String _now() =>
      '${DateTime.now().toUtc().toIso8601String().substring(0, 19)}Z';

  Future<Map> _postForDevice(String path, Object body) async {
    final d = (await _post('${AppConfig.apkPrefix}/$path/', body))['data'];
    if (d is! Map) throw ApiError('The server sent no device details.');
    return d;
  }

  /// A path of its own for [previous]: a server without it answers 404,
  /// instead of creating a number and silently keeping the old one.
  @override
  Future<CreatedDevice> createDevice(
    String deviceType, {
    CreatedDevice? previous,
    String? previousSerial,
  }) async => CreatedDevice.fromJson(
    await _postForDevice(
      previous == null && previousSerial == null
          ? 'create-device'
          : 'recreate-device',
      {
        'device_type': serverDeviceType(deviceType),
        'date_time': _now(),
        // Only the serial number: the server reads nothing else (A-16).
        if (previous != null) 'previous': {'sl_no': previous.serialNumber},
        // [previous] was read from this unit and cleared before this call.
        if (previous != null) 'cleared': true,
        if (previous == null && previousSerial != null)
          'previous': {'sl_no': previousSerial},
      },
    ),
  );

  @override
  Future<RegisteredDevice> deviceDetails(String serialNumber) async {
    final Map d;
    try {
      d = await _postForDevice('device-details', {'sl_no': serialNumber});
    } on ApiError catch (e) {
      // A reset number answers 404 with code device_reset: it is not
      // registered any more, and the number cannot be used again.
      if (e.code == 'device_not_found') {
        throw ApiError(
          'No device is registered with this serial number. Check the number '
          'on the device label.',
          status: 404,
          code: 'device_not_found',
        );
      }
      if (e.code == 'device_reset') {
        throw ApiError(
          'This number was reset. Give the device a new number with Give Life.',
          status: 404,
          code: 'device_reset',
        );
      }
      rethrow;
    }
    final address = '${d['bt_address'] ?? ''}'.trim();
    final configurable = d['configurable'] != false;
    final message = '${d['configure_message'] ?? ''}'.trim();
    return RegisteredDevice(
      // Only a configurable device has the secret, enc_uid and proof to build.
      configurable ? CreatedDevice.fromJson(d) : null,
      currentAddress: address.isEmpty ? null : address,
      assigned: d['assigned'] == true,
      tankLinked: d['tank_linked'] == true,
      canReset: d['can_reset'] != false,
      canRecreate: d['can_recreate'] != false,
      recreateProblem: d['recreate_problem'] as String?,
      canRelease: d['can_release'] == true,
      cleared: d['cleared'] == true,
      unitHoldsNumber: d['unit_holds_number'] == true,
      canReplace: d['can_replace'] != false,
      configurable: configurable,
      configureMessage: configurable
          ? null
          : (message.isEmpty
                ? 'This device was made before secret codes. It must be re-issued.'
                : message),
    );
  }

  @override
  Future<void> deviceReplaced(
    CreatedDevice identity,
    String address, {
    String? oldUnit,
  }) => _post('${AppConfig.apkPrefix}/replace-device/', {
    'date_time': _now(),
    'device': {'sl_no': identity.serialNumber},
    'device_type': serverDeviceType(identity.deviceType),
    'bt_address': address,
    'old_unit': ?oldUnit,
  }, noReply: true);

  @override
  Future<void> resetDevice(CreatedDevice identity, {bool deadOrLost = false}) =>
      _post('${AppConfig.apkPrefix}/reset-device/', {
        'date_time': _now(),
        'device': {'sl_no': identity.serialNumber},
        'device_type': serverDeviceType(identity.deviceType),
        if (deadOrLost) 'old_unit': 'released' else 'cleared': true,
      }, noReply: true);

  @override
  Future<void> releaseDevice(
    CreatedDevice identity, {
    required bool cleared,
    bool deadOrLost = false,
  }) => _post('${AppConfig.apkPrefix}/release-device/', {
    'date_time': _now(),
    'device': {'sl_no': identity.serialNumber},
    'device_type': serverDeviceType(identity.deviceType),
    if (deadOrLost) 'old_unit': 'released' else 'cleared': cleared,
  }, noReply: true);

  @override
  Future<RegistrationReply> reportRegistration({
    required String serialNumber,
    required String deviceType,
    required bool success,
    required String email,
  }) async {
    try {
      final body = await _post(
        '${AppConfig.apkPrefix}/device-registration-status/',
        {
          'serial_number': serialNumber,
          'registration_status': success ? 'success' : 'fail',
          'device_type': serverDeviceType(deviceType),
          'email': email,
        },
      );
      // The reply may carry it at the top or inside the usual `data` envelope.
      final data = body['data'];
      final replaces =
          body['replaces'] ?? (data is Map ? data['replaces'] : null);
      // A repeated success report is answered 200 with already_registered: true.
      final repeated =
          body['already_registered'] == true ||
          (data is Map && data['already_registered'] == true);
      return RegistrationReply(
        replaces: replaces is String && replaces.trim().isNotEmpty
            ? replaces.trim()
            : null,
        repeat: repeated,
      );
    } on ApiError catch (e) {
      // The first answer was lost and this is a repeat: the server already has it.
      if (success && e.code == 'already_registered') {
        return const RegistrationReply(repeat: true);
      }
      if (!success && e.status == 404) {
        return const RegistrationReply(repeat: true);
      }
      // A success report for a reset number: stop, do not keep it (A-10).
      if (success && e.status == 404 && e.code == 'device_reset') {
        return const RegistrationReply(reset: true);
      }
      rethrow;
    }
  }
}

/// Offline stand-in for demos and widget tests. Any email works; OTP is 1234.
/// Staff sign in with the password alone; customers then need the OTP.
/// role is taken from the email prefix: production@, dealer@, ... else parent_user.
class FakeAuthRepository implements AuthRepository {
  /// With [store], the demo session survives an app restart like a real one.
  /// Tests leave it out and keep the session in memory.
  FakeAuthRepository({this.store});

  final FlutterSecureStorage? store;
  static const _kUser = 'aqua.demoUser';
  AppUser? _user;

  Future<AppUser> _save(AppUser u) async {
    await store?.write(key: _kUser, value: jsonEncode(u.toJson()));
    return _user = u;
  }

  @override
  UserRole? pendingRole;
  String? _pendingEmail;

  /// Accounts created in the demo, by email. Kept in [store] too, so a
  /// restored session still knows whose account it is.
  final _registered = <String, CustomerRegistration>{};
  static const _kAccounts = 'aqua.demoAccounts';
  bool _accountsLoaded = false;

  /// Salted (by email) hash of each demo account's password. Only the hash is
  /// stored; a plain password in an older store is hashed on load.
  final _passwordHashes = <String, String>{};

  static String _hashOf(String email, String password) =>
      sha256.convert(utf8.encode('$email\n$password')).toString();

  Future<void> _loadAccounts() async {
    if (_accountsLoaded) return;
    final raw = await store?.read(key: _kAccounts);
    if (raw != null) {
      for (final j in jsonDecode(raw) as List) {
        final m = j as Map;
        final r = CustomerRegistration.fromJson(m);
        _registered[r.email] = r;
        final legacy = m['password'];
        final hash =
            m['password_hash'] ??
            (legacy is String ? _hashOf(r.email, legacy) : null);
        if (hash is String) _passwordHashes[r.email] = hash;
      }
    }
    _accountsLoaded = true;
  }

  /// The account created in the demo with [email], or null for the built-in
  /// demo users (customer@, family@, ...).
  CustomerRegistration? registrationOf(String? email) =>
      _registered[email?.trim().toLowerCase()];

  @override
  Future<String> registerCustomer(CustomerRegistration r) async {
    await Future<void>.delayed(const Duration(milliseconds: 300));
    await _loadAccounts();
    final email = r.email.trim().toLowerCase();
    if (_registered.containsKey(email)) {
      throw ApiError(
        'Registration failed.',
        status: 400,
        fieldErrors: {
          'email': ['A user with this email already exists.'],
        },
      );
    }
    _registered[email] = r;
    if (r.password != null) {
      _passwordHashes[email] = _hashOf(email, r.password!);
    }
    await store?.write(
      key: _kAccounts,
      value: jsonEncode([
        for (final a in _registered.entries)
          {
            ...(a.value.toJson()
              ..remove('password')
              ..remove('confirm_password')),
            if (_passwordHashes[a.key] != null)
              'password_hash': _passwordHashes[a.key],
          },
      ]),
    );
    return email;
  }

  @override
  Future<AppUser?> login({
    required String email,
    String? password,
    bool force = false,
  }) async {
    pendingRole = null;
    await Future<void>.delayed(const Duration(milliseconds: 300));
    await _loadAccounts();
    final key = email.trim().toLowerCase();
    final expected = _passwordHashes[key];
    // Staff send a password; customers send none (email, then OTP).
    if (password != null &&
        (password.isEmpty ||
            password == 'wrong' ||
            // A new owner's password was only "emailed": any password works.
            (expected != null && expected != _hashOf(key, password)))) {
      throw ApiError(
        'Invalid email or password.',
        status: 401,
        code: 'authentication_failed',
      );
    }
    // busy@… simulates an account logged in on another phone (HTTP 409).
    if (email.startsWith('busy') && !force) {
      throw ApiError(
        'This account is already logged in on another device.',
        status: 409,
        code: 'session_active',
      );
    }
    final user = _userFor(email);
    if (user.role == UserRole.parentUser || user.role == UserRole.childUser) {
      _pendingEmail = email.trim(); // customers: OTP emailed
      pendingRole = user.role;
      return null;
    }
    return _save(user);
  }

  @override
  Future<AppUser> verifyOtp({
    required String email,
    required String otp,
  }) async {
    await Future<void>.delayed(const Duration(milliseconds: 300));
    if (otp != '1234' || _pendingEmail != email.trim()) {
      throw ApiError('Invalid or expired OTP.', status: 401);
    }
    return _save(_userFor(email));
  }

  /// Role from the email prefix: customer@, family@, production@, dealer@ …
  AppUser _userFor(String email) {
    final account = registrationOf(email);
    if (account != null) {
      return AppUser(
        id: 1,
        email: email.trim(),
        firstName: account.firstName,
        lastName: account.lastName,
        role: UserRole.parentUser,
      );
    }
    final prefix = email.split('@').first;
    final role = UserRole.parse(switch (prefix) {
      'customer' => 'parent_user',
      'family' => 'child_user',
      _ => prefix,
    });
    return AppUser(
      id: 1,
      email: email,
      firstName: 'Demo',
      lastName: role == UserRole.unknown ? 'Customer' : role.label,
      role: role == UserRole.unknown ? UserRole.parentUser : role,
    );
  }

  @override
  Future<void> logout() async {
    _user = null;
    await store?.delete(key: _kUser);
  }

  @override
  Future<AppUser?> restore() async {
    final s = store;
    if (_user != null || s == null) return _user;
    await _loadAccounts();
    final raw = await s.read(key: _kUser);
    return _user = raw == null
        ? null
        : AppUser.fromJson(jsonDecode(raw) as Map);
  }

  /// The names of the server's `apk/device-types/`.
  @override
  Future<List<ActivationType>> activationTypes() async {
    await Future<void>.delayed(const Duration(milliseconds: 300));
    return [
      for (final (type, name) in const [
        ('transmitter', 'SILTX'),
        ('gateway', 'SILGW'),
        ('receiver', 'SILRX'),
        ('repeater', 'SILRP'),
      ])
        ActivationType(
          deviceType: type,
          label: deviceTypes[type]!,
          bluetoothName: name,
        ),
    ];
  }

  int _created = 0;

  /// Registered devices of the demo, by serial number, until the app closes.
  final _devices = <String, CreatedDevice>{};

  /// Bluetooth addresses of replacements, by serial number.
  final _addresses = <String, String>{};

  /// Numbers the server marks reset: never valid again (A-28).
  final _resetSerials = <String>{};

  /// Serial numbers the fake server has released (they stay registered).
  final _released = <String>{};

  /// Numbers whose success report was accepted (A-28).
  final _reported = <String>{};

  @override
  Future<RegisteredDevice> deviceDetails(String serialNumber) async {
    await Future<void>.delayed(const Duration(milliseconds: 300));
    final key = serialNumber.toUpperCase();
    if (_resetSerials.contains(key)) {
      throw ApiError(
        'This number was reset. Give the device a new number with Give Life.',
        status: 404,
        code: 'device_reset',
      );
    }
    final d = _devices[key];
    if (d == null) {
      throw ApiError(
        'No device is registered with this serial number.',
        status: 404,
      );
    }
    return RegisteredDevice(d, currentAddress: _addresses[d.serialNumber]);
  }

  @override
  Future<void> deviceReplaced(
    CreatedDevice identity,
    String address, {
    String? oldUnit,
  }) async {
    await Future<void>.delayed(const Duration(milliseconds: 300));
    _addresses[identity.serialNumber] = address;
  }

  @override
  Future<void> releaseDevice(
    CreatedDevice identity, {
    required bool cleared,
    bool deadOrLost = false,
  }) async {
    await Future<void>.delayed(const Duration(milliseconds: 300));
    _released.add(identity.serialNumber);
  }

  @override
  Future<void> resetDevice(
    CreatedDevice identity, {
    bool deadOrLost = false,
  }) async {
    await Future<void>.delayed(const Duration(milliseconds: 300));
    _devices.remove(identity.serialNumber);
    _resetSerials.add(identity.serialNumber.toUpperCase());
  }

  @override
  Future<RegistrationReply> reportRegistration({
    required String serialNumber,
    required String deviceType,
    required bool success,
    required String email,
  }) async {
    await Future<void>.delayed(const Duration(milliseconds: 300));
    final key = serialNumber.toUpperCase();
    if (!success) {
      _devices.remove(serialNumber);
      return const RegistrationReply();
    }
    // A reset number cannot be reported (404 device_reset); a second accepted
    // report is a repeat (409 already_registered) (A-28, A-10).
    if (_resetSerials.contains(key)) {
      return const RegistrationReply(reset: true);
    }
    if (!_reported.add(key)) return const RegistrationReply(repeat: true);
    return const RegistrationReply();
  }

  @override
  Future<CreatedDevice> createDevice(
    String deviceType, {
    CreatedDevice? previous,
    String? previousSerial,
  }) async {
    await Future<void>.delayed(const Duration(milliseconds: 300));
    final n = '${++_created}'.padLeft(4, '0');
    final now = DateTime.now();
    final day = DateFormat('yyyy-MM-dd').format(now);
    final code = switch (deviceType) {
      'transmitter' => 'TX',
      'gateway' => 'GW',
      'receiver' => 'RX',
      _ => 'RP',
    };
    _devices.remove(previous?.serialNumber);
    final device = CreatedDevice(
      id: _created,
      deviceType: deviceType,
      serialNumber:
          '${DateFormat('yyyyMM').format(now)}$code${n.padLeft(8, '0')}',
      // The UID starts with the type's digit (A-27): TX 1, RP 2, GW 4, RX 5.
      uid:
          '${const {'TX': '1', 'RP': '2', 'GW': '4', 'RX': '5'}[code] ?? '5'}000$n',
      secretCode:
          '0123456789ABCDEF0123456789ABCDEF0123456789ABCDEF0123456789ABCDEF',
      // Both repeater types share one name: SIL, type, 4 digits.
      bluetoothName:
          'SIL${code.startsWith('R') && code != 'RX' ? 'RP' : code}'
          '${n.substring(n.length - 4)}',
      validFrom: day,
      validTo: '${now.year + 5}${day.substring(4)}',
    );
    return _devices[device.serialNumber] = device;
  }
}
