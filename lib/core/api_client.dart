import 'dart:async';

import 'package:dio/dio.dart';

import 'config.dart';
import 'token_store.dart';

/// Called when the session cannot be refreshed: the UI goes back to login.
typedef SessionExpired = void Function();

/// Builds the dio client: Bearer token, one refresh at a time, one retry.
Dio buildDio({
  required TokenStore tokens,
  required SessionExpired onSessionExpired,
  String baseUrl = AppConfig.apiOrigin,
  HttpClientAdapter? adapter,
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
  return dio;
}

class AuthInterceptor extends Interceptor {
  AuthInterceptor(this._dio, this._tokens, this._onExpired);

  final Dio _dio;
  final TokenStore _tokens;
  final SessionExpired _onExpired;

  /// Single-flight: every 401 waiting at the same time shares this refresh.
  Future<bool>? _refreshing;

  static const _skipAuth = 'skipAuth';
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
    final bool ok;
    try {
      ok = await (_refreshing ??= _refresh().whenComplete(
        () => _refreshing = null,
      ));
    } on DioException catch (e) {
      // The refresh did not reach a verdict (offline, timeout, 5xx): keep the
      // session and report that problem, not the 401.
      return handler.next(e);
    }
    if (!ok) {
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

  /// True with new tokens saved, false when the session is over. Throws the
  /// [DioException] when the server could not decide; the tokens stay.
  Future<bool> _refresh() async {
    final refresh = await _tokens.refresh;
    if (refresh == null) return false;
    try {
      final res = await _dio.post(
        AppConfig.refreshPath,
        data: {'refresh': refresh},
        options: noAuth(),
      );
      final body = res.data is Map ? res.data as Map : const {};
      final data = body['data'] is Map ? body['data'] as Map : body;
      final tokens = data['tokens'] is Map ? data['tokens'] as Map : data;
      final access = tokens['access'] as String?;
      if (access == null) return false;
      // Rotation: the server blacklists the old refresh token.
      await _tokens.save(access: access, refresh: tokens['refresh'] as String?);
      return true;
    } on DioException catch (e) {
      // Only the server turning the token down ends the session (it answers
      // 401, or 400 for a malformed one).
      if (!const {400, 401}.contains(e.response?.statusCode)) rethrow;
      await _tokens.clear();
      return false;
    }
  }
}
