import 'package:dio/dio.dart';

/// One error type for the UI. [message] is what the server said, ready to show.
class ApiError implements Exception {
  ApiError(this.message, {this.code, this.status, this.fieldErrors = const {}});

  final String message;
  final String? code;
  final int? status;
  final Map<String, List<String>> fieldErrors;

  bool get isSessionActive => code == 'session_active' || status == 409;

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
        return ApiError(
          '${err['message'] ?? 'Request failed'}',
          code: err['code']?.toString(),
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
        return ApiError(
          '$msg',
          code: body['code']?.toString(),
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
        );
      case DioExceptionType.connectionError:
        return ApiError('No connection to the server.');
      default:
        return ApiError(
          'Request failed (${res?.statusCode ?? 'no response'}).',
          status: res?.statusCode,
        );
    }
  }

  /// First field error, or the message.
  String get display =>
      fieldErrors.isEmpty ? message : fieldErrors.values.first.first;

  @override
  String toString() => message;
}
