import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:uuid/uuid.dart';

import '../core/api_client.dart';
import '../core/api_error.dart';
import '../core/config.dart';
import '../core/token_store.dart';
import 'models.dart';

/// Live APK auth endpoints (AquaCommunica server, 9 Dec 2026):
/// - POST /AQUACOMMUNICA/apk-1/login/            -> emails a 4-digit OTP
/// - POST AppConfig.customerOtpPath                -> same, email only (customer app; pending)
/// - POST /AQUACOMMUNICA/apk-1/login/verify-otp/ -> user + tokens
/// - POST /AQUACOMMUNICA/apk-1/logout/           -> blacklists refresh
/// - POST /AQUACOMMUNICA/apk-1/register-device/  -> production role only
abstract class AuthRepository {
  /// Staff password sign-in. Returns the user when the server signs in
  /// directly (no OTP), or null when it emailed an OTP instead (the live
  /// `apk-1/login/` still does): then call [verifyOtp].
  /// Throws [ApiError]; `isSessionActive` means ask, then retry with force.
  Future<AppUser?> login({
    required String email,
    required String password,
    bool force = false,
  });

  /// Customer flavor: emails an OTP for [email] without a password.
  /// Same errors as [login], including `isSessionActive`.
  Future<void> requestOtp({required String email, bool force = false});
  Future<AppUser> verifyOtp({required String email, required String otp});
  Future<void> logout();
  Future<AppUser?> restore();
  Future<RegisteredDevice> registerDevice({
    String? uuid,
    required String serialNumber,
    required String secretCode,
    required String deviceType,
  });
}

class RegisteredDevice {
  RegisteredDevice(this.id, this.serialNumber, this.deviceType);
  final int id;
  final String serialNumber, deviceType;
}

const deviceTypes = <String, String>{
  'transmitter': 'Transmitter (TX)',
  'repeater_l1': 'Repeater FR#1',
  'repeater_l2': 'Repeater FR#2',
  'gateway': 'Gateway',
  'receiver': 'Receiver',
  'pump_controller': 'Pump controller',
};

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

  Future<Map> _post(String path, Object body, {bool auth = true}) async {
    try {
      final r = await _dio.post(
        path,
        data: body,
        options: auth ? null : AuthInterceptor.noAuth(),
      );
      return r.data as Map;
    } on DioException catch (e) {
      throw ApiError.fromDio(e);
    }
  }

  @override
  Future<AppUser?> login({
    required String email,
    required String password,
    bool force = false,
  }) async {
    final body = await _post(AppConfig.staffLoginPath, {
      'email': email.trim(),
      'password': password,
      'uid': await _installId(),
      'force': force,
    }, auth: false);
    final data = body['data'];
    if (data is Map && data['tokens'] is Map) return _signedIn(data);
    return null;
  }

  @override
  Future<void> requestOtp({required String email, bool force = false}) async {
    await _post(AppConfig.customerOtpPath, {
      'email': email.trim(),
      'uid': await _installId(),
      'force': force,
    }, auth: false);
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
    return _signedIn(body['data'] as Map);
  }

  /// Stores tokens and user from `{user, tokens}`.
  Future<AppUser> _signedIn(Map data) async {
    final tokens = data['tokens'] as Map;
    await _tokens.save(
      access: tokens['access'] as String,
      refresh: tokens['refresh'] as String,
    );
    final user = AppUser.fromJson(data['user'] as Map);
    await _store.write(key: _kUser, value: jsonEncode(user.toJson()));
    return user;
  }

  @override
  Future<void> logout() async {
    final refresh = await _tokens.refresh;
    try {
      if (refresh != null)
        await _post('${AppConfig.apkPrefix}/logout/', {'refresh': refresh});
    } on ApiError {
      // Session already gone on the server: still clear locally.
    } finally {
      await _tokens.clear();
      await _store.delete(key: _kUser);
    }
  }

  @override
  Future<AppUser?> restore() async {
    if (await _tokens.refresh == null) return null;
    final raw = await _store.read(key: _kUser);
    return raw == null ? null : AppUser.fromJson(jsonDecode(raw) as Map);
  }

  @override
  Future<RegisteredDevice> registerDevice({
    String? uuid,
    required String serialNumber,
    required String secretCode,
    required String deviceType,
  }) async {
    final body = await _post('${AppConfig.apkPrefix}/register-device/', {
      if (uuid != null && uuid.isNotEmpty) 'uuid': uuid,
      'serial_number': serialNumber,
      // Field name is spelled this way by the server.
      'secert_code': secretCode,
      'device_type': deviceType,
    });
    final d = body['data'] as Map;
    return RegisteredDevice(
      (d['id'] as num).toInt(),
      '${d['serial_number']}',
      '${d['device_type']}',
    );
  }
}

/// Offline stand-in for demos and widget tests. Any email works; OTP is 1234.
/// Staff (password) sign-in succeeds at once, with no OTP.
/// role is taken from the email prefix: production@, dealer@, ... else parent_user.
class FakeAuthRepository implements AuthRepository {
  AppUser? _user;
  String? _pendingEmail;
  final _serials = <String>{};

  @override
  Future<AppUser?> login({
    required String email,
    required String password,
    bool force = false,
  }) async {
    await Future<void>.delayed(const Duration(milliseconds: 300));
    if (password.isEmpty)
      throw ApiError('Invalid email or password.', status: 401);
    if (password == 'wrong')
      throw ApiError(
        'Invalid email or password.',
        status: 401,
        code: 'authentication_failed',
      );
    // busy@… simulates an account logged in on another phone (HTTP 409).
    if (email.startsWith('busy') && !force) {
      throw ApiError(
        'This account is already logged in on another device.',
        status: 409,
        code: 'session_active',
      );
    }
    return _user = _userFor(email);
  }

  @override
  Future<void> requestOtp({required String email, bool force = false}) async {
    await Future<void>.delayed(const Duration(milliseconds: 300));
    if (email.startsWith('unknown')) {
      throw ApiError('No account found for this email.', status: 404);
    }
    if (email.startsWith('busy') && !force) {
      throw ApiError(
        'This account is already logged in on another device.',
        status: 409,
        code: 'session_active',
      );
    }
    _pendingEmail = email.trim();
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
    return _user = _userFor(email);
  }

  /// Role from the email prefix: customer@, family@, production@, dealer@ …
  AppUser _userFor(String email) {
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
  Future<void> logout() async => _user = null;

  @override
  Future<AppUser?> restore() async => _user;

  @override
  Future<RegisteredDevice> registerDevice({
    String? uuid,
    required String serialNumber,
    required String secretCode,
    required String deviceType,
  }) async {
    await Future<void>.delayed(const Duration(milliseconds: 300));
    if (!_serials.add(serialNumber)) {
      throw ApiError(
        'Device registration failed.',
        status: 400,
        fieldErrors: {
          'serial_number': ['Device with this serial number already exists.'],
        },
      );
    }
    return RegisteredDevice(41 + _serials.length, serialNumber, deviceType);
  }
}
