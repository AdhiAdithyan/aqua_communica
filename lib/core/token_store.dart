import 'package:flutter_secure_storage/flutter_secure_storage.dart';

/// Tokens live only in secure storage (Keychain / Android Keystore).
/// The refresh token rotates: always save the new one after a refresh.
abstract class TokenStore {
  Future<String?> get access;
  Future<String?> get refresh;
  Future<void> save({required String access, String? refresh});
  Future<void> clear();

  /// Counts every [clear]: a refresh that started before a sign-out must not
  /// save its tokens after it.
  int get epoch;
}

class SecureTokenStore implements TokenStore {
  SecureTokenStore([FlutterSecureStorage? storage])
    : _s = storage ?? const FlutterSecureStorage();

  final FlutterSecureStorage _s;
  static const _kAccess = 'aqua.access';
  static const _kRefresh = 'aqua.refresh';
  int _epoch = 0;

  @override
  Future<String?> get access => _s.read(key: _kAccess);
  @override
  Future<String?> get refresh => _s.read(key: _kRefresh);
  @override
  int get epoch => _epoch;

  @override
  Future<void> save({required String access, String? refresh}) async {
    // Refresh first: if the second write fails, the old access token is only
    // expired, not the new refresh token lost.
    if (refresh != null) await _s.write(key: _kRefresh, value: refresh);
    await _s.write(key: _kAccess, value: access);
  }

  @override
  Future<void> clear() async {
    _epoch++;
    await _s.delete(key: _kAccess);
    await _s.delete(key: _kRefresh);
  }
}

class MemoryTokenStore implements TokenStore {
  String? _a, _r;
  int _epoch = 0;
  @override
  Future<String?> get access async => _a;
  @override
  Future<String?> get refresh async => _r;
  @override
  int get epoch => _epoch;
  @override
  Future<void> save({required String access, String? refresh}) async {
    _a = access;
    if (refresh != null) _r = refresh;
  }

  @override
  Future<void> clear() async {
    _epoch++;
    _a = _r = null;
  }
}
