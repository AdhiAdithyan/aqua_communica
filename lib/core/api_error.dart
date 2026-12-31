import 'dart:io' show SocketException, TlsException;

import 'package:dio/dio.dart';

/// Text for the codes the server sends on pump and Bluetooth control (task
/// A-6). The server message is kept for any other code.
const _codeTexts = <String, String>{
  'receiver_offline':
      'The Receiver is not connected to the server. Use Bluetooth next to it.',
  'pump_command_not_sent': 'The command could not be sent. Try again.',
  'pump_control_disabled':
      'Pump control over the internet is not available yet.',
  'profile_transmitter_mismatch':
      'This receiver follows another transmitter. Check its profile.',
  'pump_limit_out_of_range': 'Change the run limit in the site settings first.',
  'ble_signing_disabled':
      'Bluetooth control is not available on this server yet.',
  'receiver_not_on_site': 'This receiver is not on your sites.',
  // Integration check 30-12-2026 (product decision D3): texts for the codes
  // production staff see. The server message stays for the other codes.
  'secret_unreadable':
      'The record of this device cannot be read. Contact support.',
  'device_not_cleared':
      'Clear the unit over Bluetooth first, or confirm that it is dead or lost. '
      'Nothing was changed.',
  'bluetooth_names_used_up':
      'No Bluetooth names are left for this device type. Contact support. '
      'Nothing was issued.',
  'old_unit_not_cleared':
      'The old unit still holds its number. Clear it over Bluetooth first, '
      'or confirm that it is out of service. Nothing was changed.',
  'pump_running':
      'The pump is running or still stopping. Wait until it has stopped, '
      'then try again.',
  'already_reissued':
      'This unit already has a new number. Start Give Life again without the '
      'old number. Nothing was changed.',
  'device_in_use':
      'A registered or assigned device cannot be deleted. Nothing was changed.',
  'device_type_mismatch':
      'This serial number belongs to another device type. Choose the right '
      'type. Nothing was changed.',
  'number_allocation_failed': 'No device number could be given. Try again.',
  'reissue_open':
      'A new number is already being set up for this device. Finish or reset '
      'that number first. Nothing was changed.',
  'transmitter_needs_new_number':
      'This transmitter has already sent readings, so this unit cannot take '
      'its number. Clear the new unit, give it a new number with Give Life, '
      'then replace the transmitter on the site. Nothing was changed.',
};

/// One error type for the UI. [message] is what the server said, ready to show.
class ApiError implements Exception {
  ApiError(
    this.message, {
    this.code,
    this.status,
    this.fieldErrors = const {},
    this.offline = false,
  });

  final String message;
  final String? code;
  final int? status;

  /// The server could not be reached: no connection, or no answer in time.
  /// Errors the app raises itself (such as a bad frame) have no status
  /// either, so this, not a missing status, says "no internet".
  final bool offline;
  final Map<String, List<String>> fieldErrors;

  /// Whether [e] means the server could not be reached: no connection, no
  /// answer in time, or a socket error dio did not classify. A cancelled
  /// request or a bad certificate is not a weak connection.
  static bool unreachable(DioException e) => switch (e.type) {
    DioExceptionType.connectionTimeout ||
    DioExceptionType.sendTimeout ||
    DioExceptionType.receiveTimeout ||
    DioExceptionType.connectionError => true,
    DioExceptionType.unknown =>
      e.response == null && e.error is SocketException,
    _ => false,
  };

  /// Only the code decides when the server sends one: 409 is also used for
  /// device conflicts (assigned, wrong type, tank-linked).
  bool get isSessionActive =>
      code == 'session_active' || (code == null && status == 409);

  /// Reads the envelopes in use:
  /// - APK: {success:false, message, errors|data:{field:[..]}, code}
  /// - spec v1.1: {error:{code, message}}
  /// - DRF: {detail} or top-level field errors {field:[..]}
  factory ApiError.fromDio(DioException e) {
    final res = e.response;
    final body = res?.data;
    if (body is Map) {
      if (body['error'] is Map) {
        final err = body['error'] as Map;
        final code = err['code']?.toString();
        return ApiError(
          _codeTexts[code] ?? '${err['message'] ?? 'Request failed'}',
          code: code,
          status: res?.statusCode,
        );
      }
      final fields = <String, List<String>>{};
      for (final src in [body['errors'], body['data']]) {
        if (src is Map) {
          src.forEach((k, v) {
            if (v is List && v.isNotEmpty) {
              fields['$k'] = v.map((x) => '$x').toList();
            }
          });
        }
      }
      final msg = body['message'] ?? body['detail'];
      if (msg != null) {
        final code = body['code']?.toString();
        return ApiError(
          _codeTexts[code] ?? '$msg',
          code: code,
          status: res?.statusCode,
          fieldErrors: fields,
        );
      }
      // DRF style (staff customers API): field errors at the top level,
      // {"email": ["..."]} or {"non_field_errors": ["..."]}.
      if (fields.isEmpty) {
        body.forEach((k, v) {
          if (v is List && v.isNotEmpty) {
            fields['$k'] = v.map((x) => '$x').toList();
          }
        });
      }
      if (fields.isNotEmpty) {
        return ApiError(
          fields.values.first.first,
          code: body['code']?.toString(),
          status: res?.statusCode,
          fieldErrors: fields,
        );
      }
    }
    switch (e.type) {
      case DioExceptionType.connectionTimeout:
      case DioExceptionType.receiveTimeout:
      case DioExceptionType.sendTimeout:
        return ApiError(
          'The server did not answer in time. Check your connection.',
          offline: true,
        );
      case DioExceptionType.connectionError:
        return ApiError('No connection to the server.', offline: true);
      default:
        // dio reports a refused certificate as "unknown" too.
        if (e.type == DioExceptionType.badCertificate ||
            e.error is TlsException) {
          return ApiError(
            'The server\'s security certificate (https) is not valid, so the '
            'app did not connect.',
          );
        }
        return ApiError(
          'Request failed (${res?.statusCode ?? 'no response'}).',
          status: res?.statusCode,
          offline: unreachable(e),
        );
    }
  }

  /// First field error, or the message.
  String get display =>
      fieldErrors.isEmpty ? message : fieldErrors.values.first.first;

  @override
  String toString() => message;
}
