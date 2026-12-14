import 'dart:async';

import 'package:dio/dio.dart';

import 'api_error.dart';
import 'config.dart';
import 'token_store.dart';

/// Called when the session cannot be refreshed: the UI goes back to login.
typedef SessionExpired = void Function();

/// Builds the dio client: Bearer token, one refresh at a time, and retries
/// of safe requests on a weak connection ([retryDelays]).
Dio buildDio({
  required TokenStore tokens,
  required SessionExpired onSessionExpired,
  String baseUrl = AppConfig.apiOrigin,
  HttpClientAdapter? adapter,
  List<Duration> retryDelays = RetryInterceptor.defaultDelays,
}) {
  final dio = Dio(
    BaseOptions(
      baseUrl: baseUrl,
      connectTimeout: const Duration(seconds: 15),
      receiveTimeout: const Duration(seconds: 20),
      contentType: 'application/json',
    ),
  );
  if (adapter != null) dio.httpClientAdapter = adapter;
  dio.interceptors.add(AuthInterceptor(dio, tokens, onSessionExpired));
  dio.interceptors.add(RetryInterceptor(dio, delays: retryDelays));
  return dio;
}

/// Retries a request that failed on the way (no answer, timeout, or a
/// 502/503/504 from a proxy) when sending it again is safe: GET and HEAD,
/// or any request with an Idempotency-Key (the server runs it once).
class RetryInterceptor extends Interceptor {
  RetryInterceptor(this._dio, {this.delays = defaultDelays});

  static const defaultDelays = [Duration(seconds: 1), Duration(seconds: 3)];
  static const _attempt = 'retryAttempt';

  final Dio _dio;
  final List<Duration> delays;

  static bool isTransient(DioException e) =>
      ApiError.unreachable(e) ||
      (e.type == DioExceptionType.badResponse &&
          const {502, 503, 504}.contains(e.response?.statusCode));

  static bool _safe(RequestOptions o) =>
      o.method == 'GET' ||
      o.method == 'HEAD' ||
      o.headers.keys.any((k) => k.toLowerCase() == 'idempotency-key');

  @override
  Future<void> onError(
    DioException err,
    ErrorInterceptorHandler handler,
  ) async {
    final req = err.requestOptions;
    final n = (req.extra[_attempt] as int?) ?? 0;
    if (!isTransient(err) ||
        !_safe(req) ||
        n >= delays.length ||
        // The token refresh got no answer: a resend would refresh again,
        // possibly with a refresh token the server has already rotated.
        req.extra[AuthInterceptor.refreshOffline] == true) {
      return handler.next(err);
    }
    await Future<void>.delayed(delays[n]);
    req.extra[_attempt] = n + 1;
    try {
      handler.resolve(await _dio.fetch(req));
    } on DioException catch (e) {
      handler.next(e);
    }
  }
}

class AuthInterceptor extends Interceptor {
  AuthInterceptor(this._dio, this._tokens, this._onExpired);

  final Dio _dio;
  final TokenStore _tokens;
  final SessionExpired _onExpired;

  /// Single-flight: every 401 waiting at the same time shares this refresh.
  Future<_Refresh>? _refreshing;

  static const _skipAuth = 'skipAuth';

  /// Set on a request that failed because its token refresh got no answer;
  /// [RetryInterceptor] does not resend it.
  static const refreshOffline = 'refreshOffline';
  static const _retried = 'retried';

  /// Mark a request that must go without a token (login, OTP, refresh).
  static Options noAuth([Options? o]) =>
      (o ?? Options()).copyWith(extra: {...?o?.extra, _skipAuth: true});

  @override
  Future<void> onRequest(
    RequestOptions options,
    RequestInterceptorHandler handler,
  ) async {
    if (options.extra[_skipAuth] != true) {
      final t = await _tokens.access;
      if (t != null) options.headers['Authorization'] = 'Bearer $t';
    }
    handler.next(options);
  }

  @override
  Future<void> onError(
    DioException err,
    ErrorInterceptorHandler handler,
  ) async {
    final req = err.requestOptions;
    final is401 = err.response?.statusCode == 401;
    if (!is401 || req.extra[_skipAuth] == true || req.extra[_retried] == true) {
      return handler.next(err);
    }
    final r = await (_refreshing ??= _refresh().whenComplete(
      () => _refreshing = null,
    ));
    if (r == _Refresh.offline) {
      // No answer, or a server fault, from the refresh endpoint: keep the
      // session and report a connection problem; the next request
      // refreshes again.
      req.extra[refreshOffline] = true;
      return handler.next(
        DioException(
          requestOptions: req,
          type: DioExceptionType.connectionError,
          error: 'Token refresh got no answer',
        ),
      );
    }
    if (r == _Refresh.expired) {
      _onExpired();
      return handler.next(err);
    }
    try {
      // Same RequestOptions, so the Idempotency-Key header is reused.
      req.extra[_retried] = true;
      req.headers['Authorization'] = 'Bearer ${await _tokens.access}';
      handler.resolve(await _dio.fetch(req));
    } on DioException catch (e) {
      handler.next(e);
    }
  }

  Future<_Refresh> _refresh() async {
    final refresh = await _tokens.refresh;
    if (refresh == null) return _Refresh.expired;
    try {
      final res = await _dio.post(
        AppConfig.refreshPath,
        data: {'refresh': refresh},
        options: noAuth(),
      );
      // No usable token (a captive portal's page, a proxy's or firewall's
      // JSON): the server never answers 200 without one, so this did not
      // come from it. Keep the session; the next request refreshes again.
      final body = res.data is Map ? res.data as Map : const {};
      final data = body['data'] is Map ? body['data'] as Map : body;
      final tokens = data['tokens'] is Map ? data['tokens'] as Map : data;
      final access = tokens['access'];
      if (access is! String || access.isEmpty) return _Refresh.offline;
      // Rotation: the server blacklists the old refresh token.
      await _tokens.save(access: access, refresh: tokens['refresh'] as String?);
      return _Refresh.ok;
    } on DioException catch (e) {
      // Only the server refusing (a 4xx other than 408 and 429) ends the
      // session. No answer, a timeout, a redirect (a captive portal), a
      // server fault (5xx) or throttling keeps it.
      final code = e.response?.statusCode;
      final refused =
          code != null &&
          code >= 400 &&
          code < 500 &&
          code != 408 &&
          code != 429;
      if (!refused) return _Refresh.offline;
      await _tokens.clear();
      return _Refresh.expired;
    }
  }
}

enum _Refresh { ok, expired, offline }
