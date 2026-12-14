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

  /// Refresh answers in a row that were neither a token nor the server's
  /// refusal (a captive portal, a proxy, a broken refresh path).
  int _unclear = 0;

  /// The refresh token [_unclear] counts for: a new sign-in starts again.
  String? _unclearFor;

  /// After this many unclear answers in a row the session ends, so a
  /// refresh path that never gives a token cannot leave the app stuck on
  /// "No connection".
  static const maxUnclear = 3;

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

  /// One rule for the refresh answer:
  /// - a token: saved, the session goes on;
  /// - the server refusing the token (SimpleJWT, see [_isRefusal]): signed
  ///   out at once;
  /// - no answer at all (no connection, a timeout): session kept;
  /// - anything else (an HTML page or redirect from a captive portal, 404,
  ///   407, 408, 429, 5xx, other JSON, JSON without a token): session kept
  ///   [maxUnclear] - 1 times in a row, then signed out.
  Future<_Refresh> _refresh() async {
    final refresh = await _tokens.refresh;
    if (refresh == null) return _Refresh.expired;
    if (refresh != _unclearFor) {
      _unclear = 0;
      _unclearFor = refresh;
    }
    try {
      final res = await _dio.post(
        AppConfig.refreshPath,
        data: {'refresh': refresh},
        options: noAuth(),
      );
      final body = res.data is Map ? res.data as Map : const {};
      final data = body['data'] is Map ? body['data'] as Map : body;
      final tokens = data['tokens'] is Map ? data['tokens'] as Map : data;
      final access = tokens['access'];
      if (access is! String || access.isEmpty) return await _unclearAnswer();
      _unclear = 0;
      // Rotation: the server blacklists the old refresh token.
      await _tokens.save(access: access, refresh: tokens['refresh'] as String?);
      return _Refresh.ok;
    } on DioException catch (e) {
      if (_isRefusal(e.response)) return _signOut();
      if (e.response == null) {
        // No answer: nothing is known, so it does not count.
        _unclear = 0;
        return _Refresh.offline;
      }
      return _unclearAnswer();
    }
  }

  /// SimpleJWT refusing the refresh token: 401 `{"code":
  /// "token_not_valid", "detail": …}`, or 400 for a missing or bad field
  /// (`{"refresh": [...]}`). A gateway's or proxy's JSON block page has
  /// neither shape.
  static bool _isRefusal(Response<dynamic>? r) {
    final code = r?.statusCode;
    if (code != 400 && code != 401 && code != 403) return false;
    final body = r!.data;
    if (body is! Map) return false;
    return body['code'] == 'token_not_valid' || body['refresh'] is List;
  }

  Future<_Refresh> _unclearAnswer() async {
    if (++_unclear < maxUnclear) return _Refresh.offline;
    return _signOut();
  }

  Future<_Refresh> _signOut() async {
    _unclear = 0;
    await _tokens.clear();
    return _Refresh.expired;
  }
}

enum _Refresh { ok, expired, offline }
