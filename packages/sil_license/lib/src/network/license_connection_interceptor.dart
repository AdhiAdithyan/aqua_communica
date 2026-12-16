import 'package:dio/dio.dart';

/// Forces a new TCP connection per request (QA HTTP server drops keep-alive).
class LicenseConnectionInterceptor extends Interceptor {
  @override
  void onRequest(RequestOptions options, RequestInterceptorHandler handler) {
    options.persistentConnection = false;
    options.headers['Connection'] = 'close';
    handler.next(options);
  }
}
