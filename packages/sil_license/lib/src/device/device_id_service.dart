// Public ctor parameter names (`config`, `prefs`, …) must stay non-private so
// the app package can construct this service; fields remain private.
// ignore_for_file: prefer_initializing_formals

import 'dart:async';
import 'dart:io';

import 'package:device_info_plus/device_info_plus.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_udid/flutter_udid.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:uuid/uuid.dart';

import '../config/sil_license_config.dart';
import 'device_identity.dart';

/// Resolves Softland device identifiers (SecureCast parity).
///
/// - [DeviceIdentity.identifier1]: MAC (Android), else ANDROID_ID / vendor id
/// - [DeviceIdentity.identifier2]: ANDROID_ID (Android) / vendor id (iOS)
///
/// Cold starts after "Clear data" must not show a random UUID while a later
/// warm start shows ANDROID_ID. [resolve] is single-flight + memoized, prefers
/// ANDROID_ID / prefs cache over install-scoped UUID on timeout, and bounds
/// MAC / secure-storage work so the 5s overall budget is not wasted.
class DeviceIdService {
  DeviceIdService({
    required SilLicenseConfig config,
    FlutterSecureStorage? secureStorage,
    DeviceInfoPlugin? deviceInfo,
    SharedPreferences? prefs,
    MethodChannel? deviceChannel,
    @visibleForTesting bool? debugForceAndroid,
    @visibleForTesting Future<String> Function()? debugAndroidId,
    @visibleForTesting Future<String> Function()? debugMacId,
    @visibleForTesting Future<String> Function()? debugDeviceModel,
  }) : _config = config,
       _secure = secureStorage ?? const FlutterSecureStorage(),
       _deviceInfo = deviceInfo ?? DeviceInfoPlugin(),
       _prefs = prefs,
       _deviceChannel =
           deviceChannel ??
           const MethodChannel('com.softland.sil_whatsapp/device'),
       _debugForceAndroid = debugForceAndroid,
       _debugAndroidId = debugAndroidId,
       _debugMacId = debugMacId,
       _debugDeviceModel = debugDeviceModel;

  static const _resolveTimeout = Duration(seconds: 5);
  static const _channelTimeout = Duration(seconds: 2);

  final SilLicenseConfig _config;
  final FlutterSecureStorage _secure;
  final DeviceInfoPlugin _deviceInfo;
  final SharedPreferences? _prefs;
  final MethodChannel _deviceChannel;
  final bool? _debugForceAndroid;
  final Future<String> Function()? _debugAndroidId;
  final Future<String> Function()? _debugMacId;
  final Future<String> Function()? _debugDeviceModel;

  DeviceIdentity? _memoized;
  Future<DeviceIdentity>? _inFlight;

  String get _deviceIdKey => _config.installDeviceIdKey;
  String get _identifier1Key => _config.stableDeviceIdentifier1Key;

  bool get _isAndroid => _debugForceAndroid ?? Platform.isAndroid;

  /// Stable Softland device identity for this process (and install when cached).
  Future<DeviceIdentity> resolve() async {
    final cached = _memoized;
    if (cached != null) return cached;

    final existing = _inFlight;
    if (existing != null) return existing;

    final future = _resolveOnce();
    _inFlight = future;
    try {
      final resolved = await future;
      _memoized = resolved;
      return resolved;
    } finally {
      if (identical(_inFlight, future)) {
        _inFlight = null;
      }
    }
  }

  Future<DeviceIdentity> _resolveOnce() async {
    // ANDROID_ID is sync on the platform side — fetch early so timeout fallback
    // never invents a UUID when a real device id is already available.
    var androidId = '';
    if (_isAndroid) {
      androidId = await _androidIdBestEffort();
    }

    try {
      return await _resolveUnbounded(androidIdHint: androidId)
          .timeout(_resolveTimeout);
    } catch (_) {
      return _fallbackIdentity(androidIdHint: androidId);
    }
  }

  Future<DeviceIdentity> _resolveUnbounded({
    required String androidIdHint,
  }) async {
    if (_isAndroid) {
      final androidId =
          androidIdHint.isNotEmpty ? androidIdHint : await _androidId();
      final identifier1 = await _androidIdentifier1(androidId);
      final model = await _androidModelLabel();
      return DeviceIdentity(
        identifier1: identifier1,
        identifier2: androidId.isNotEmpty ? androidId : identifier1,
        // Softland registration uses literal "Android"; keep real model for UI.
        deviceModel: model,
      );
    }

    if (Platform.isIOS) {
      final vendorId = await _platformUdid();
      final info = await _deviceInfo.iosInfo;
      return DeviceIdentity(
        identifier1: vendorId,
        identifier2: vendorId,
        deviceModel: info.modelName.isNotEmpty ? info.modelName : 'iOS',
      );
    }

    final id = await _platformUdid();
    return DeviceIdentity(
      identifier1: id,
      identifier2: id,
      deviceModel: Platform.operatingSystem,
    );
  }

  Future<DeviceIdentity> _fallbackIdentity({
    required String androidIdHint,
  }) async {
    final fromStableCache = _readStableCachedIdentifier1();
    if (fromStableCache != null) {
      return DeviceIdentity(
        identifier1: fromStableCache,
        identifier2:
            androidIdHint.isNotEmpty ? androidIdHint : fromStableCache,
        deviceModel: _isAndroid
            ? SilLicenseConfig.deviceModelRegistration
            : Platform.operatingSystem,
      );
    }

    if (androidIdHint.isNotEmpty) {
      await _prefs?.setString(_identifier1Key, androidIdHint);
      return DeviceIdentity(
        identifier1: androidIdHint,
        identifier2: androidIdHint,
        deviceModel: _isAndroid
            ? SilLicenseConfig.deviceModelRegistration
            : Platform.operatingSystem,
      );
    }

    final fallback = await _stableInstallScopedIdBestEffort();
    return DeviceIdentity(
      identifier1: fallback,
      identifier2: fallback,
      deviceModel: _isAndroid
          ? SilLicenseConfig.deviceModelRegistration
          : Platform.operatingSystem,
    );
  }

  String? _readStableCachedIdentifier1() {
    final cached = _prefs?.getString(_identifier1Key)?.trim() ?? '';
    if (cached.isEmpty || cached == '00:00:00:00:00:00') return null;
    // Never treat an install-scoped UUID as the Softland stable id when we can
    // still recover ANDROID_ID on the next successful resolve.
    if (_looksLikeGeneratedUuid(cached)) return null;
    return cached;
  }

  static bool _looksLikeGeneratedUuid(String value) {
    return RegExp(
      r'^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$',
    ).hasMatch(value);
  }

  /// Android 6+ returns `02:00:00:00:00:00` to apps instead of the real MAC,
  /// so it (like all-zero) is the same on every phone and must not be used
  /// as a device identifier.
  static bool isPlaceholderMac(String mac) {
    final normalized = mac.trim().toLowerCase().replaceAll('-', ':');
    return normalized == '00:00:00:00:00:00' ||
        normalized == '02:00:00:00:00:00';
  }

  /// SecureCast: MAC preferred, ANDROID_ID fallback; cached once resolved.
  Future<String> _androidIdentifier1(String androidId) async {
    final cached = _readStableCachedIdentifier1();
    if (cached != null) return cached;

    var mac = '';
    try {
      final reader = _debugMacId;
      if (reader != null) {
        mac = (await reader().timeout(_channelTimeout)).trim();
      } else {
        mac = ((await _deviceChannel
                    .invokeMethod<String>('getMacId')
                    .timeout(_channelTimeout)) ??
                '')
            .trim();
      }
    } catch (_) {
      // Channel missing / slow NIC scan — fall through to ANDROID_ID.
    }

    final resolved = (mac.isNotEmpty &&
            !isPlaceholderMac(mac) &&
            !_looksLikeGeneratedUuid(mac))
        ? mac
        : (androidId.isNotEmpty ? androidId : await _stableInstallScopedId());

    // Do not persist a random UUID as Softland DeviceIdentifier1; next launch
    // should still be able to bind ANDROID_ID / MAC.
    if (!_looksLikeGeneratedUuid(resolved)) {
      await _prefs?.setString(_identifier1Key, resolved);
    }
    return resolved;
  }

  Future<String> _androidIdBestEffort() async {
    try {
      return await _androidId().timeout(_channelTimeout);
    } catch (_) {
      return '';
    }
  }

  Future<String> _androidId() async {
    final override = _debugAndroidId;
    if (override != null) {
      return (await override()).trim();
    }
    try {
      final fromChannel =
          ((await _deviceChannel
                      .invokeMethod<String>('getAndroidId')
                      .timeout(_channelTimeout)) ??
                  '')
              .trim();
      if (fromChannel.isNotEmpty) return fromChannel;
    } catch (_) {}
    return _platformUdid();
  }

  Future<String> _androidModelLabel() async {
    final override = _debugDeviceModel;
    if (override != null) {
      final model = (await override()).trim();
      return model.isNotEmpty
          ? model
          : SilLicenseConfig.deviceModelRegistration;
    }
    try {
      final info = await _deviceInfo.androidInfo.timeout(_channelTimeout);
      final model = [
        if (info.brand.isNotEmpty) info.brand,
        if (info.model.isNotEmpty) info.model,
      ].join(' ').trim();
      return model.isNotEmpty
          ? model
          : SilLicenseConfig.deviceModelRegistration;
    } catch (_) {
      return SilLicenseConfig.deviceModelRegistration;
    }
  }

  Future<String> _platformUdid() async {
    try {
      final udid = (await FlutterUdid.udid.timeout(_channelTimeout)).trim();
      if (udid.isNotEmpty) return udid;
    } catch (_) {}
    return _stableInstallScopedId();
  }

  Future<String> _stableInstallScopedIdBestEffort() async {
    try {
      return await _stableInstallScopedId().timeout(const Duration(seconds: 2));
    } catch (_) {
      final fromPrefs = _prefs?.getString(_deviceIdKey);
      if (fromPrefs != null && fromPrefs.isNotEmpty) return fromPrefs;
      final created = const Uuid().v4();
      await _prefs?.setString(_deviceIdKey, created);
      return created;
    }
  }

  Future<String> _stableInstallScopedId() async {
    try {
      final fromSecure = await _secure
          .read(key: _deviceIdKey)
          .timeout(const Duration(seconds: 2));
      if (fromSecure != null && fromSecure.isNotEmpty) {
        await _mirrorIdToPrefs(_deviceIdKey, fromSecure);
        return fromSecure;
      }
    } catch (_) {}

    final fromPrefs = _prefs?.getString(_deviceIdKey);
    if (fromPrefs != null && fromPrefs.isNotEmpty) {
      unawaited(_secure.write(key: _deviceIdKey, value: fromPrefs));
      return fromPrefs;
    }

    final created = const Uuid().v4();
    try {
      await _secure
          .write(key: _deviceIdKey, value: created)
          .timeout(const Duration(seconds: 2));
    } catch (_) {}
    await _mirrorIdToPrefs(_deviceIdKey, created);
    return created;
  }

  Future<void> _mirrorIdToPrefs(String key, String id) async {
    final prefs = _prefs;
    if (prefs == null) return;
    if (prefs.getString(key) == id) return;
    await prefs.setString(key, id);
  }
}
