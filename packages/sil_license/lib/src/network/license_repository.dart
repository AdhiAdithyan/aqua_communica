import 'dart:io';

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:dio/dio.dart';
import 'package:dio/io.dart';

import '../config/sil_license_config.dart';
import '../device/device_identity.dart';
import '../models/license_models.dart';
import 'license_api_log_interceptor.dart';
import 'license_api_logger.dart';
import 'license_connection_interceptor.dart';
import 'internet_reachability.dart';

/// Softland Licence Management HTTP client with QA/LIVE failover.
class LicenseRepository {
  LicenseRepository({
    required SilLicenseConfig config,
    Dio? dio,
    Connectivity? connectivity,
    InternetReachability? internetReachability,
    Interceptor? extraInterceptor,
  }) : _config = config,
       _dio =
           dio ??
           Dio(
             BaseOptions(
               connectTimeout: config.connectTimeout,
               receiveTimeout: config.receiveTimeout,
               headers: {'Content-Type': 'application/json'},
               validateStatus: (code) => code != null && code < 500,
             ),
           ),
       _internetReachability =
           internetReachability ??
           InternetReachability(connectivity: connectivity ?? Connectivity()) {
    if (dio == null) {
      _dio.interceptors.add(LicenseConnectionInterceptor());
      if (extraInterceptor != null) {
        _dio.interceptors.add(extraInterceptor);
      }
    }
    if (config.logApiCalls && dio == null) {
      LicenseApiLogger.configure(on: true);
      _dio.interceptors.add(LicenseApiLogInterceptor());
    }
  }

  final SilLicenseConfig _config;
  final Dio _dio;
  final InternetReachability _internetReachability;

  /// Radio only. A failed HTTP probe (low coverage) must not skip Softland.
  Future<bool> get hasInternet => _internetReachability.hasInterface();

  Future<CustomerRegistrationResult> registerCustomer({
    required CustomerRegistrationForm form,
    required DeviceIdentity device,
  }) async {
    if (!await hasInternet) {
      return const CustomerRegistrationResult(
        success: false,
        message:
            'No internet connection. Customer registration requires internet.',
      );
    }

    final body = {
      // SecureCast sends literal "Android" on ProductRegistration.
      'DeviceModel': Platform.isIOS ? 'iOS' : SilLicenseConfig.deviceModelRegistration,
      'DeviceIdentifier1': device.identifier1,
      'DeviceIdentifier2': '',
      'DeviceIdentifier3': '',
      'DeviceIdentifier4': '',
      'DeviceIdentifier5': '',
      'PhoneNumber': form.phoneNumber,
      'GSTNumber': form.gstNumber,
      'CustomerName': form.customerName,
      'CustomerContactPerson': form.customerContactPerson,
      'CustomerAddress': form.customerAddress,
      'CustomerAddress2': form.customerAddress2,
      'CustomerCity': form.customerCity,
      'CustomerState': form.customerState,
      'CustomerCityId': '',
      'CustomerZip': form.customerZip,
      'CustomerContact': form.customerContact,
      'CustomerEmail': form.customerEmail,
      'CustomerURL': '',
      'UniqueIDentifier': '',
      'DeviceType': SilLicenseConfig.deviceTypeMobile,
      'Version': _config.appVersion,
      'ProjectName': _config.projectName,
    };

    try {
      final response = await _postWithFailover(
        SilLicenseConfig.productRegEndpoint,
        body,
        // Creates a customer: resending after a lost reply makes duplicates.
        idempotent: false,
      );
      final data = _asMap(response.data);
      final status = data['status']?.toString() ?? '';
      final customerId = _asInt(data['CustomerId']);
      final baseUrl = _readNonEmptyString(data['BaseUrl']);
      if (status.toLowerCase() == 'success' &&
          customerId != null &&
          customerId > 0) {
        return CustomerRegistrationResult(
          success: true,
          customerId: customerId,
          rawResponse: data,
          baseUrl: baseUrl,
        );
      }
      return CustomerRegistrationResult(
        success: false,
        message:
            data['Message']?.toString() ??
            'Customer registration not approved yet.',
        rawResponse: data.isEmpty ? null : data,
        baseUrl: baseUrl,
      );
    } on DioException catch (e) {
      return CustomerRegistrationResult(
        success: false,
        message: _dioMessage(e),
      );
    } catch (e) {
      return CustomerRegistrationResult(success: false, message: e.toString());
    }
  }

  Future<LicenseValidationResult> validateMobileLicense({
    required int customerId,
    required DeviceIdentity device,
  }) async {
    if (!await hasInternet) {
      return const LicenseValidationResult(
        valid: false,
        message:
            'No internet connection. Mobile app needs internet to validate license.',
      );
    }

    try {
      final authRes = await _postWithFailover(
        SilLicenseConfig.productAuthEndpoint,
        {'UniqueIDentifier': device.identifier1, 'CustomerId': customerId},
      );
      final authData = _asMap(authRes.data);
      final authStatus = authData['Authenticationstatus']?.toString() ?? '';
      if (authStatus.toLowerCase() != 'approve') {
        return LicenseValidationResult(
          valid: false,
          message:
              authData['QMS']?.toString() ?? 'Product authentication failed',
          authStatus: authStatus,
          productAuthResponse: authData.isEmpty ? null : authData,
        );
      }

      final productRegistrationId =
          _asInt(authData['ProductRegistrationId']) ?? 0;
      final uniqueId =
          authData['UniqueIDentifier']?.toString() ?? device.identifier1;
      final projectCode = authData['ProjectCode']?.toString();

      if (_config.logApiCalls && projectCode != null) {
        LicenseApiLogger.log(
          'Auth ProjectCode=$projectCode (app ProjectName=${_config.projectName})',
        );
      }

      final regRes = await _postWithFailover(
        SilLicenseConfig.deviceRegEndpoint,
        _deviceRegistrationBody(
          device: device,
          uniqueId: uniqueId,
          productRegistrationId: productRegistrationId,
        ),
        maxTries: 3,
      );
      final regData = _asMap(regRes.data);
      final regStatus = regData['status']?.toString() ?? '';
      if (regStatus == 'Block') {
        return LicenseValidationResult(
          valid: false,
          message: regData['Message']?.toString() ?? 'Device awaiting approval',
          authStatus: authStatus,
          uniqueIdentifier: uniqueId,
          projectCode: projectCode,
          productRegistrationId: productRegistrationId,
          productAuthResponse: authData,
          deviceRegResponse: regData.isEmpty ? null : regData,
        );
      }
      if (regStatus != 'Success') {
        return LicenseValidationResult(
          valid: false,
          message:
              regData['Message']?.toString() ?? 'Device registration failed',
          authStatus: authStatus,
          uniqueIdentifier: uniqueId,
          projectCode: projectCode,
          productRegistrationId: productRegistrationId,
          productAuthResponse: authData,
          deviceRegResponse: regData.isEmpty ? null : regData,
        );
      }

      final deviceRegistrationId = _asInt(regData['DeviceRegistrationId']) ?? 0;
      final statusRes =
          await _postWithFailover(SilLicenseConfig.checkStatusEndpoint, {
            'UniqueIDentifier': regData['UniqueIDentifier'] ?? uniqueId,
            'ProductRegistrationId': productRegistrationId.toString(),
            'DeviceRegistrationId': deviceRegistrationId,
            'CustomerId': customerId.toString(),
            'ProjectName': regData['ProjectName'] ?? _config.projectName,
            'ProductTypeId': SilLicenseConfig.deviceTypeMobile,
          });
      final statusData = _asMap(statusRes.data);
      final statusCode = _asInt(statusData['status']) ?? 0;
      final licenceActiveTo = statusData['LicenceActiveTo']?.toString();
      final message = statusData['Message']?.toString();
      final checkFields = _checkDeviceStatusFields(statusData);

      if (statusCode == 1 || statusCode == 3) {
        return LicenseValidationResult(
          valid: true,
          licenseActiveTo: licenceActiveTo,
          licenseActiveFrom: checkFields.licenseActiveFrom,
          message: message,
          deviceRegistrationId: deviceRegistrationId,
          productRegistrationId: productRegistrationId,
          projectName: regData['ProjectName']?.toString(),
          baseUrl: checkFields.baseUrl,
          projectUrl: checkFields.projectUrl,
          deviceStatus: statusCode,
          customerName: checkFields.customerName,
          customerContactPerson: checkFields.customerContactPerson,
          customerContact: checkFields.customerContact,
          numberOfLicence: checkFields.numberOfLicence,
          isMandatoryUpdate: checkFields.isMandatoryUpdate,
          apkVersion: checkFields.apkVersion,
          apkVersionCode: checkFields.apkVersionCode,
          downloadUrl: checkFields.downloadUrl,
          mandDataSync: checkFields.mandDataSync,
          notificationIdentifier: checkFields.notificationIdentifier,
          partnerCode: checkFields.partnerCode,
          merchantInfo: checkFields.merchantInfo,
          upiId: checkFields.upiId,
          bankingName: checkFields.bankingName,
          currency: checkFields.currency,
          gprsEnable: checkFields.gprsEnable,
          authStatus: authStatus,
          uniqueIdentifier: uniqueId,
          projectCode: projectCode,
          productAuthResponse: authData,
          deviceRegResponse: regData,
          checkStatusResponse: statusData,
        );
      }
      if (statusCode == 7) {
        return LicenseValidationResult(
          valid: false,
          licenseActiveTo: licenceActiveTo,
          licenseActiveFrom: checkFields.licenseActiveFrom,
          message: message ?? 'License expired',
          deviceRegistrationId: deviceRegistrationId,
          productRegistrationId: productRegistrationId,
          projectName: regData['ProjectName']?.toString(),
          baseUrl: checkFields.baseUrl,
          projectUrl: checkFields.projectUrl,
          deviceStatus: statusCode,
          authStatus: authStatus,
          uniqueIdentifier: uniqueId,
          projectCode: projectCode,
          productAuthResponse: authData,
          deviceRegResponse: regData,
          checkStatusResponse: statusData,
        );
      }
      return LicenseValidationResult(
        valid: false,
        message: message ?? 'License status check failed',
        licenseActiveTo: licenceActiveTo,
        licenseActiveFrom: checkFields.licenseActiveFrom,
        deviceRegistrationId: deviceRegistrationId,
        productRegistrationId: productRegistrationId,
        projectName: regData['ProjectName']?.toString(),
        baseUrl: checkFields.baseUrl,
        projectUrl: checkFields.projectUrl,
        deviceStatus: statusCode,
        authStatus: authStatus,
        uniqueIdentifier: uniqueId,
        projectCode: projectCode,
        productAuthResponse: authData,
        deviceRegResponse: regData,
        checkStatusResponse: statusData.isEmpty ? null : statusData,
      );
    } on DioException catch (e) {
      return LicenseValidationResult(valid: false, message: _dioMessage(e));
    } catch (e) {
      return LicenseValidationResult(valid: false, message: e.toString());
    }
  }

  Future<Response<dynamic>> _postWithFailover(
    String endpoint,
    Map<String, dynamic> body, {
    int maxTries = 2,
    bool idempotent = true,
  }) async {
    Object? lastError;
    var hostAttempt = 0;
    hosts:
    for (final base in _config.orderedBaseUrls) {
      hostAttempt++;
      final url = _config.endpointUrl(base, endpoint);
      final env = _config.environmentForBaseUrl(base);
      for (var tryNum = 1; tryNum <= maxTries; tryNum++) {
        if (_config.logApiCalls) {
          LicenseApiLogger.log(
            '── $endpoint · host $hostAttempt/$env · try $tryNum/$maxTries ──\nPOST $url',
          );
        }
        try {
          final response = await _dio.post<dynamic>(
            url,
            data: body,
            options: Options(extra: {'endpoint': endpoint, 'env': env}),
          );
          if (response.statusCode != null && response.statusCode! >= 400) {
            if (_config.logApiCalls) {
              LicenseApiLogger.log(
                'HTTP ${response.statusCode} on $env — failing over if another host is available',
              );
            }
            lastError = DioException(
              requestOptions: response.requestOptions,
              response: response,
              message: 'HTTP ${response.statusCode}',
            );
            // The server got a non-idempotent request; it may have applied it.
            if (!idempotent && response.statusCode! >= 500) break hosts;
            break;
          }
          return response;
        } catch (e) {
          if (_config.logApiCalls) {
            LicenseApiLogger.log('Request failed on $env (try $tryNum): $e');
          }
          // A certificate failure may mean someone is intercepting the
          // connection. Never retry the same URL, and only move on to the
          // next one (which includes plain HTTP) when the app opted in.
          if (isCertificateError(e)) {
            if (!_config.allowHttpFallback ||
                !_config.httpFallbackOnCertificateError) {
              rethrow;
            }
            // The handshake failed, so nothing was sent: safe even for
            // non-idempotent requests.
            lastError = e;
            continue hosts;
          }
          lastError = e;
          // A non-idempotent request is only resent when it never left.
          if (!idempotent && !definitelyNotSent(e)) break hosts;
          if (tryNum < maxTries && _isRetryableConnectionError(e)) {
            _resetHttpClient();
            await Future<void>.delayed(Duration(milliseconds: 600 * tryNum));
            continue;
          }
          break;
        }
      }
    }
    if (lastError is Exception) {
      throw lastError;
    }
    throw DioException(
      requestOptions: RequestOptions(path: endpoint),
      message: lastError?.toString() ?? 'License server unreachable',
    );
  }

  /// Minimal Softland DeviceRegistration payload (extra fields can hang QA server).
  Map<String, dynamic> _deviceRegistrationBody({
    required DeviceIdentity device,
    required String uniqueId,
    required int productRegistrationId,
  }) {
    return {
      // SecureCast sends literal "ANDROID" on DeviceRegistration.
      'DeviceModel': Platform.isIOS ? 'IOS' : SilLicenseConfig.deviceModelDeviceRegistration,
      'UniqueIDentifier': uniqueId,
      'ProductRegistrationId': productRegistrationId,
      'DeviceIdentifier1': device.identifier1,
      'DeviceType': SilLicenseConfig.deviceTypeMobile,
      'CreatedBy': 1,
    };
  }

  void _resetHttpClient() {
    // Requests here are sequential, so the old adapter is idle: release its
    // sockets before swapping in a fresh one.
    final previous = _dio.httpClientAdapter;
    _dio.httpClientAdapter = IOHttpClientAdapter();
    previous.close(force: true);
  }

  /// TLS certificate / handshake failures (possible interception).
  ///
  /// A handshake cut short by a flaky network is not counted: only errors
  /// that mention the certificate are.
  static bool isCertificateError(Object error) {
    if (error is DioException) {
      if (error.type == DioExceptionType.badCertificate) return true;
      final text = '${error.message ?? ''} ${error.error ?? ''}'.toLowerCase();
      return text.contains('certificate');
    }
    if (error is TlsException) {
      return error.toString().toLowerCase().contains('certificate');
    }
    return false;
  }

  /// True when [error] happened before the request could reach the server.
  ///
  /// A failed TLS handshake (other than a certificate failure, which never
  /// falls back) means no request bytes were written, e.g. `https://` against
  /// a plain-HTTP port (`WRONG_VERSION_NUMBER`), so falling back to the next
  /// URL cannot create a duplicate.
  static bool definitelyNotSent(Object error) {
    if (error is! DioException) return false;
    if (error.type == DioExceptionType.connectionTimeout) return true;
    if (error.error is HandshakeException && !isCertificateError(error)) {
      return true;
    }
    if (error.type != DioExceptionType.connectionError) return false;
    final text = '${error.message ?? ''} ${error.error ?? ''}'.toLowerCase();
    return !text.contains('before full header');
  }

  bool _isRetryableConnectionError(Object error) {
    if (error is! DioException) return false;
    if (isCertificateError(error)) return false;
    if (error.type == DioExceptionType.connectionError ||
        error.type == DioExceptionType.connectionTimeout ||
        error.type == DioExceptionType.receiveTimeout) {
      return true;
    }
    final message = '${error.message ?? ''} ${error.error ?? ''} ${error.type}'
        .toLowerCase();
    return message.contains('connection closed before full header') ||
        message.contains('cleartext') ||
        message.contains('connection reset') ||
        message.contains('failed to connect') ||
        message.contains('timeout');
  }

  Map<String, dynamic> _asMap(dynamic data) {
    if (data is Map<String, dynamic>) return data;
    if (data is Map) return Map<String, dynamic>.from(data);
    return {};
  }

  int? _asInt(dynamic value) {
    if (value is int) return value;
    if (value is num) return value.toInt();
    return int.tryParse(value?.toString() ?? '');
  }

  String? _readNonEmptyString(dynamic value) {
    final s = value?.toString().trim();
    if (s == null || s.isEmpty) return null;
    return s;
  }

  _CheckDeviceStatusFields _checkDeviceStatusFields(
    Map<String, dynamic> statusData,
  ) {
    return _CheckDeviceStatusFields(
      licenseActiveFrom: statusData['LicenceActiveFrom']?.toString(),
      baseUrl: _readNonEmptyString(statusData['BaseUrl']),
      projectUrl: _readNonEmptyString(statusData['ProjectUrl']),
      customerName: statusData['CustomerName']?.toString(),
      customerContactPerson: statusData['CustomerContactPerson']?.toString(),
      customerContact: statusData['CustomerContact']?.toString(),
      numberOfLicence: _asInt(statusData['NumberOfLicence']),
      isMandatoryUpdate: _asInt(statusData['IsMandatoryUpdate']),
      apkVersion: statusData['APKVersion']?.toString(),
      apkVersionCode: _asInt(statusData['APKVersionCode']),
      downloadUrl: _readNonEmptyString(statusData['DownloadURL']),
      mandDataSync: _asInt(statusData['MandDataSync']),
      notificationIdentifier: statusData['notificationIdentifier']?.toString(),
      partnerCode: statusData['partnerCode']?.toString(),
      merchantInfo: statusData['merchantInfo']?.toString(),
      upiId: statusData['upiId']?.toString(),
      bankingName: statusData['bankingName']?.toString(),
      currency: statusData['currency']?.toString(),
      gprsEnable: statusData['gprsEnable']?.toString(),
    );
  }

  String _dioMessage(DioException e) {
    if (e.type == DioExceptionType.connectionTimeout ||
        e.type == DioExceptionType.receiveTimeout) {
      return 'License server timed out. Please try again.';
    }
    if (e.type == DioExceptionType.connectionError ||
        e.error is SocketException) {
      final host = e.requestOptions.uri.host;
      final qaHost = Uri.parse(_config.qaBaseUrl).host;
      if (!_config.isLive && host == qaHost) {
        return 'Unable to reach the QA license server ($qaHost). '
            'Check your internet connection and try again.';
      }
      return 'Unable to reach license server. Check your internet connection.';
    }
    if (e.response?.statusCode != null) {
      return 'License server error (${e.response!.statusCode})';
    }
    return e.message ?? 'License request failed';
  }
}

class _CheckDeviceStatusFields {
  const _CheckDeviceStatusFields({
    this.licenseActiveFrom,
    this.baseUrl,
    this.projectUrl,
    this.customerName,
    this.customerContactPerson,
    this.customerContact,
    this.numberOfLicence,
    this.isMandatoryUpdate,
    this.apkVersion,
    this.apkVersionCode,
    this.downloadUrl,
    this.mandDataSync,
    this.notificationIdentifier,
    this.partnerCode,
    this.merchantInfo,
    this.upiId,
    this.bankingName,
    this.currency,
    this.gprsEnable,
  });

  final String? licenseActiveFrom;
  final String? baseUrl;
  final String? projectUrl;
  final String? customerName;
  final String? customerContactPerson;
  final String? customerContact;
  final int? numberOfLicence;
  final int? isMandatoryUpdate;
  final String? apkVersion;
  final int? apkVersionCode;
  final String? downloadUrl;
  final int? mandDataSync;
  final String? notificationIdentifier;
  final String? partnerCode;
  final String? merchantInfo;
  final String? upiId;
  final String? bankingName;
  final String? currency;
  final String? gprsEnable;
}
