import 'dart:convert';

import 'package:dio/dio.dart';

import 'license_api_logger.dart';

/// Logs Softland licence HTTP request/response (service, parameters, body).
class LicenseApiLogInterceptor extends Interceptor {
  @override
  void onRequest(RequestOptions options, RequestInterceptorHandler handler) {
    final endpoint =
        options.extra['endpoint']?.toString() ?? _endpointFromUri(options.uri);
    final env = options.extra['env']?.toString() ?? _envFromUri(options.uri);
    final buffer = StringBuffer()
      ..writeln('>>> REQUEST [$endpoint] ($env)')
      ..writeln('Service: $endpoint')
      ..writeln('${options.method} ${options.uri}')
      ..writeln('Headers: ${_format(_redactHeaders(options.headers))}')
      ..writeln('Parameters: ${_format(_queryMap(options))}')
      ..writeln('Body: ${_format(options.data)}');
    LicenseApiLogger.log(buffer.toString().trimRight());
    handler.next(options);
  }

  @override
  void onResponse(
    Response<dynamic> response,
    ResponseInterceptorHandler handler,
  ) {
    final endpoint =
        response.requestOptions.extra['endpoint']?.toString() ??
        _endpointFromUri(response.requestOptions.uri);
    final env =
        response.requestOptions.extra['env']?.toString() ??
        _envFromUri(response.requestOptions.uri);
    final buffer = StringBuffer()
      ..writeln('<<< RESPONSE [$endpoint] ($env) HTTP ${response.statusCode}')
      ..writeln('Service: $endpoint')
      ..writeln(
        '${response.requestOptions.method} ${response.requestOptions.uri}',
      )
      ..writeln('Headers: ${_format(response.headers.map)}')
      ..writeln('Body: ${_format(response.data)}');
    LicenseApiLogger.log(buffer.toString().trimRight());
    handler.next(response);
  }

  @override
  void onError(DioException err, ErrorInterceptorHandler handler) {
    final options = err.requestOptions;
    final endpoint =
        options.extra['endpoint']?.toString() ?? _endpointFromUri(options.uri);
    final env = options.extra['env']?.toString() ?? _envFromUri(options.uri);
    final buffer = StringBuffer()
      ..writeln('!!! ERROR [$endpoint] ($env)')
      ..writeln('Service: $endpoint')
      ..writeln('${options.method} ${options.uri}')
      ..writeln('Type: ${err.type}  Message: ${err.message}')
      ..writeln('Parameters: ${_format(_queryMap(options))}')
      ..writeln('RequestBody: ${_format(options.data)}')
      ..writeln('Headers: ${_format(err.response?.headers.map)}')
      ..writeln('Body: ${_format(err.response?.data)}');
    LicenseApiLogger.log(buffer.toString().trimRight());
    handler.next(err);
  }

  String _endpointFromUri(Uri uri) {
    final segments = uri.pathSegments.where((s) => s.isNotEmpty);
    return segments.isEmpty ? uri.path : segments.last;
  }

  String _envFromUri(Uri uri) {
    if (uri.host.contains('202.88.237.210')) return 'QA';
    if (uri.host.contains('softlandindia.net')) return 'LIVE';
    return uri.host;
  }

  Map<String, dynamic> _queryMap(RequestOptions options) {
    final merged = <String, dynamic>{};
    if (options.queryParameters.isNotEmpty) {
      merged.addAll(options.queryParameters);
    }
    final fromUri = options.uri.queryParameters;
    if (fromUri.isNotEmpty) {
      fromUri.forEach((key, value) {
        merged.putIfAbsent(key, () => value);
      });
    }
    return merged;
  }

  Map<String, dynamic> _redactHeaders(Map<String, dynamic> headers) {
    return headers.map((key, value) {
      if (key.toLowerCase() == 'authorization') {
        return MapEntry(key, '***');
      }
      return MapEntry(key, value);
    });
  }

  String _format(dynamic data) {
    if (data == null) return '(none)';
    if (data is Map && data.isEmpty) return '(none)';
    if (data is List && data.isEmpty) return '[]';
    final encoded = _asPrettyJson(data);
    if (encoded != null) return encoded;
    final text = data.toString();
    return text.isEmpty ? '(none)' : text;
  }

  String? _asPrettyJson(dynamic data) {
    Object? value = data;
    if (data is String) {
      final trimmed = data.trim();
      if (trimmed.isEmpty) return '(none)';
      if (!(trimmed.startsWith('{') || trimmed.startsWith('['))) {
        return null;
      }
      try {
        value = jsonDecode(trimmed);
      } catch (_) {
        return null;
      }
    }
    if (value is Map || value is List) {
      try {
        return const JsonEncoder.withIndent('  ').convert(value);
      } catch (_) {
        return null;
      }
    }
    return null;
  }
}
