/// Per-app Softland license configuration.
///
/// Host apps create one instance (e.g. in DI) and pass it to
/// [LicenseRepository] / [DeviceIdService].
class SilLicenseConfig {
  const SilLicenseConfig({
    required this.projectName,
    required this.appVersion,
    this.isLive = false,
    this.storageKeyPrefix = 'sil_license',
    this.liveBaseUrl =
        'https://licencemanagement.softlandindia.net/public/api/',
    this.qaBaseUrl = 'https://202.88.237.210:8093/LicenceMgmt/public/api/',
    this.connectTimeout = const Duration(seconds: 25),
    this.receiveTimeout = const Duration(seconds: 25),
    this.logApiCalls = false,
    this.enableFailover = false,
    this.allowHttpFallback = true,
    this.httpFallbackOnCertificateError = false,
  });

  /// Softland `ProjectName` (must match Softland product registration).
  final String projectName;

  /// Softland `Version` field.
  final String appVersion;

  /// When true, LIVE is primary and QA is failover (and vice versa).
  final bool isLive;

  /// Prefix for device-id keys in prefs / secure storage (unique per app).
  final String storageKeyPrefix;

  final String liveBaseUrl;
  final String qaBaseUrl;
  final Duration connectTimeout;
  final Duration receiveTimeout;

  /// When true, request/response (service, parameters, body) are logged (tag: `SoftlandAPI`).
  final bool logApiCalls;

  /// When true, failed calls also retry the other environment (QA ↔ LIVE).
  /// Scheme failover (HTTPS → HTTP) always runs for the primary env.
  final bool enableFailover;

  /// When true, a failed HTTPS call is retried over plain HTTP. Turn off for
  /// production: plain HTTP lets anyone on the network read and change the
  /// license reply (including the app API `BaseUrl`).
  final bool allowHttpFallback;

  /// When true (and [allowHttpFallback] is on), an HTTPS certificate failure
  /// also moves on to the next URL (plain HTTP) instead of failing. For
  /// servers whose certificate is wrong (e.g. a hostname mismatch). This
  /// trusts an unauthenticated server: anyone on the network can read and
  /// change the license reply. Off by default.
  final bool httpFallbackOnCertificateError;

  static const productRegEndpoint = 'ProductRegistration';
  static const productAuthEndpoint = 'ProductAuthentication';
  static const deviceRegEndpoint = 'DeviceRegistration';
  static const checkStatusEndpoint = 'CheckDeviceStatus';
  static const deviceTypeMobile = 3;

  /// Softland ProductRegistration `DeviceModel` (SecureCast parity).
  static const deviceModelRegistration = 'Android';

  /// Softland DeviceRegistration `DeviceModel` (SecureCast parity).
  static const deviceModelDeviceRegistration = 'ANDROID';

  String get licenseBaseUrl => isLive ? liveBaseUrl : qaBaseUrl;

  String get environmentLabel => isLive ? 'LIVE' : 'QA';

  /// HTTPS first, then HTTP for the active env (SecureCast parity).
  /// Optionally appends the other env when [enableFailover] is true.
  List<String> get orderedBaseUrls {
    List<String> variants(String url) =>
        allowHttpFallback ? schemeVariants(url) : [toHttps(url)];
    final urls = <String>[...variants(licenseBaseUrl)];
    if (enableFailover) {
      final secondary = isLive ? qaBaseUrl : liveBaseUrl;
      for (final url in variants(secondary)) {
        if (!urls.contains(url)) urls.add(url);
      }
    }
    return urls;
  }

  /// HTTPS then HTTP variants of [url].
  static List<String> schemeVariants(String url) {
    final https = toHttps(url);
    final http = toHttp(url);
    if (https == http) return [https];
    return [https, http];
  }

  static String toHttps(String url) => _swapScheme(url, 'https://');

  static String toHttp(String url) => _swapScheme(url, 'http://');

  static String _swapScheme(String url, String targetScheme) {
    final u = url.trim();
    final lower = u.toLowerCase();
    if (lower.startsWith('https://') || lower.startsWith('http://')) {
      final path = u.substring(u.indexOf('://') + 3);
      return '$targetScheme$path';
    }
    return '$targetScheme${u.replaceFirst(RegExp(r'^/+'), '')}';
  }

  String environmentForBaseUrl(String baseUrl) {
    final normalized = baseUrl.trim().toLowerCase();
    final qaHost = Uri.parse(qaBaseUrl).host.toLowerCase();
    final liveHost = Uri.parse(liveBaseUrl).host.toLowerCase();
    if (normalized.contains(qaHost)) return 'QA';
    if (normalized.contains(liveHost)) return 'LIVE';
    return 'UNKNOWN';
  }

  String endpointUrl(String baseUrl, String path) {
    final base = baseUrl.endsWith('/') ? baseUrl : '$baseUrl/';
    return '$base$path';
  }

  String get persistentDeviceIdKey => '${storageKeyPrefix}_persistent_udid';

  String get installDeviceIdKey => '${storageKeyPrefix}_device_uuid';

  /// Cached Softland DeviceIdentifier1 (MAC or ANDROID_ID fallback).
  String get stableDeviceIdentifier1Key =>
      '${storageKeyPrefix}_stable_device_identifier';
}
