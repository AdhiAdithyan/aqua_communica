import 'dart:io';

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sil_license/sil_license.dart';

void main() {
  test('SilLicenseConfig QA prefers HTTPS then HTTP', () {
    const qa = SilLicenseConfig(projectName: 'Demo', appVersion: '1.0.0');
    expect(qa.environmentLabel, 'QA');
    expect(qa.qaBaseUrl.startsWith('https://'), isTrue);
    expect(qa.orderedBaseUrls, [
      'https://202.88.237.210:8093/LicenceMgmt/public/api/',
      'http://202.88.237.210:8093/LicenceMgmt/public/api/',
    ]);
  });

  test('SilLicenseConfig LIVE prefers HTTPS then HTTP', () {
    const live = SilLicenseConfig(
      projectName: 'Demo',
      appVersion: '1.0.0',
      isLive: true,
    );
    expect(live.environmentLabel, 'LIVE');
    expect(live.liveBaseUrl.startsWith('https://'), isTrue);
    expect(live.orderedBaseUrls, [
      'https://licencemanagement.softlandindia.net/public/api/',
      'http://licencemanagement.softlandindia.net/public/api/',
    ]);
  });

  test('SilLicenseConfig failovers when enableFailover is true', () {
    const qa = SilLicenseConfig(
      projectName: 'Demo',
      appVersion: '1.0.0',
      enableFailover: true,
    );
    expect(qa.orderedBaseUrls, [
      'https://202.88.237.210:8093/LicenceMgmt/public/api/',
      'http://202.88.237.210:8093/LicenceMgmt/public/api/',
      'https://licencemanagement.softlandindia.net/public/api/',
      'http://licencemanagement.softlandindia.net/public/api/',
    ]);

    const live = SilLicenseConfig(
      projectName: 'Demo',
      appVersion: '1.0.0',
      isLive: true,
      enableFailover: true,
    );
    expect(live.orderedBaseUrls.first, live.liveBaseUrl);
    expect(live.orderedBaseUrls.length, 4);
  });

  test('schemeVariants swaps http and https', () {
    expect(SilLicenseConfig.schemeVariants('http://example.com/api/'), [
      'https://example.com/api/',
      'http://example.com/api/',
    ]);
  });

  test('CustomerRegistrationForm omits passwords from JSON', () {
    const form = CustomerRegistrationForm(
      customerName: 'Acme',
      username: 'acmeuser1',
      password: 'Secret1',
      confirmPassword: 'Secret1',
    );
    final json = form.toJson();
    expect(json.containsKey('password'), isFalse);
    expect(json['customerName'], 'Acme');
    expect(form.hasUserInput, isTrue);
  });

  test('LicenseInfo parses string customer ids', () {
    final info = LicenseInfo.fromJson({
      'customerId': '42',
      'licenseActiveTo': '2027-01-01',
      'baseUrl': 'https://drone-scarcity-nectar.ngrok-free.dev',
      'projectUrl': 'http://example.com/project',
      'licenseActiveFrom': '2026-09-02 00:00:00',
    });
    expect(info.customerId, 42);
    expect(info.licenseActiveTo, '2027-01-01');
    expect(info.baseUrl, 'https://drone-scarcity-nectar.ngrok-free.dev');
    expect(info.projectUrl, 'http://example.com/project');
    expect(info.licenseActiveFrom, '2026-09-02 00:00:00');
  });

  test('LicenseInfo.fromJson accepts Softland BaseUrl key', () {
    final info = LicenseInfo.fromJson({
      'customerId': 500,
      'BaseUrl': 'https://drone-scarcity-nectar.ngrok-free.dev',
      'ProjectUrl': 'http://example.com/project',
    });
    expect(info.baseUrl, 'https://drone-scarcity-nectar.ngrok-free.dev');
    expect(info.projectUrl, 'http://example.com/project');
  });

  test('LicenseInfo.fromValidationResult maps CheckDeviceStatus BaseUrl', () {
    const result = LicenseValidationResult(
      valid: true,
      message: 'Active',
      licenseActiveTo: '2026-09-30 00:00:00',
      licenseActiveFrom: '2026-09-02 00:00:00',
      baseUrl: 'https://drone-scarcity-nectar.ngrok-free.dev',
      projectUrl: 'http://202.88.237.202:49841/PalmtecUPIpayment/api',
      deviceStatus: 1,
      customerName: 'Sil WhatsApp',
      numberOfLicence: 10,
      deviceRegistrationId: 1956,
      productRegistrationId: 486,
      projectName: 'SIL Whatsapp',
    );
    final info = LicenseInfo.fromValidationResult(
      customerId: 500,
      result: result,
    );
    expect(info.customerId, 500);
    expect(info.baseUrl, 'https://drone-scarcity-nectar.ngrok-free.dev');
    expect(info.deviceStatus, 1);
    expect(info.numberOfLicence, 10);
    expect(info.toJson()['baseUrl'], info.baseUrl);
  });

  test(
    'registerCustomer fails fast when no network interface is up',
    () async {
      const config = SilLicenseConfig(projectName: 'Demo', appVersion: '1.0.0');
      final repo = LicenseRepository(
        config: config,
        internetReachability: InternetReachability(
          checkConnectivity: () async => [ConnectivityResult.none],
          probe: (_, _) async => false,
        ),
      );

      final result = await repo.registerCustomer(
        form: const CustomerRegistrationForm(customerName: 'Acme'),
        device: const DeviceIdentity(
          identifier1: 'device-1',
          identifier2: 'device-2',
          deviceModel: 'Android',
        ),
      );

      expect(result.success, isFalse);
      expect(
        result.message,
        'No internet connection. Customer registration requires internet.',
      );
    },
  );

  group('definitelyNotSent', () {
    final req = RequestOptions(path: 'ProductRegistration');

    test('TLS handshake against a plain-HTTP port was never sent', () {
      final e = DioException(
        requestOptions: req,
        error: const HandshakeException(
          'Handshake error in client',
          OSError('WRONG_VERSION_NUMBER(tls_record.cc:127)'),
        ),
      );
      expect(LicenseRepository.definitelyNotSent(e), isTrue);
    });

    test('certificate failures are not treated as safe to resend', () {
      final e = DioException(
        requestOptions: req,
        error: const HandshakeException('CERTIFICATE_VERIFY_FAILED: bad certificate'),
      );
      expect(LicenseRepository.definitelyNotSent(e), isFalse);
    });

    test('connection closed mid-response may have been applied', () {
      final e = DioException(
        requestOptions: req,
        type: DioExceptionType.connectionError,
        message: 'Connection closed before full header was received',
      );
      expect(LicenseRepository.definitelyNotSent(e), isFalse);
    });
  });

  group('certificate error with HTTP fallback', () {
    /// HTTPS fails with a hostname-mismatch certificate error; HTTP succeeds.
    LicenseRepository repoWith(SilLicenseConfig config, List<String> calls) {
      final dio = Dio()
        ..httpClientAdapter = _FakeAdapter((options) {
          calls.add(options.uri.scheme);
          if (options.uri.scheme == 'https') {
            throw DioException(
              requestOptions: options,
              error: const HandshakeException(
                'Handshake error in client',
                OSError('CERTIFICATE_VERIFY_FAILED: Hostname mismatch'),
              ),
            );
          }
          return ResponseBody.fromString(
            '{"status":"Success","CustomerId":4321}',
            200,
            headers: {
              Headers.contentTypeHeader: ['application/json'],
            },
          );
        });
      return LicenseRepository(
        config: config,
        dio: dio,
        internetReachability: InternetReachability(
          checkConnectivity: () async => [ConnectivityResult.wifi],
          probe: (_, _) async => true,
        ),
      );
    }

    Future<CustomerRegistrationResult> register(LicenseRepository repo) =>
        repo.registerCustomer(
          form: const CustomerRegistrationForm(customerName: 'Acme'),
          device: const DeviceIdentity(
            identifier1: 'device-1',
            identifier2: 'device-2',
            deviceModel: 'Android',
          ),
        );

    test('falls back to HTTP when the app opts in', () async {
      final calls = <String>[];
      final result = await register(
        repoWith(
          const SilLicenseConfig(
            projectName: 'Demo',
            appVersion: '1.0.0',
            isLive: true,
            httpFallbackOnCertificateError: true,
          ),
          calls,
        ),
      );
      expect(calls, ['https', 'http']);
      expect(result.success, isTrue);
      expect(result.customerId, 4321);
    });

    test('fails without HTTP by default', () async {
      final calls = <String>[];
      final result = await register(
        repoWith(
          const SilLicenseConfig(
            projectName: 'Demo',
            appVersion: '1.0.0',
            isLive: true,
          ),
          calls,
        ),
      );
      expect(calls, ['https']);
      expect(result.success, isFalse);
    });

    test('never falls back when HTTP fallback is off', () async {
      final calls = <String>[];
      final result = await register(
        repoWith(
          const SilLicenseConfig(
            projectName: 'Demo',
            appVersion: '1.0.0',
            isLive: true,
            allowHttpFallback: false,
            httpFallbackOnCertificateError: true,
          ),
          calls,
        ),
      );
      expect(calls, ['https']);
      expect(result.success, isFalse);
    });
  });
}

class _FakeAdapter implements HttpClientAdapter {
  _FakeAdapter(this.handler);

  final ResponseBody Function(RequestOptions options) handler;

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<List<int>>? requestStream,
    Future<void>? cancelFuture,
  ) async => handler(options);

  @override
  void close({bool force = false}) {}
}
