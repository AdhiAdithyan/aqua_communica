import 'dart:async';
import 'dart:convert';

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
  if (AppConfig.originMissingInRelease && baseUrl == AppConfig.apiOrigin) {
    throw StateError(
      'API_ORIGIN is not set for this release build: '
      'add --dart-define=API_ORIGIN=https://<server>',
    );
  }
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
          const {502, 503, 504}.contains(e.response?.statusCode) &&
          !_switchedOff.contains(ApiError.fromDio(e).code));

  /// Switched off on the server on purpose: sending again cannot help (A-7).
  static const _switchedOff = {'pump_control_disabled', 'ble_signing_disabled'};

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
  Future<(_Refresh, int)>? _refreshing;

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
    final (r, status) = await (_refreshing ??= _refresh().whenComplete(
      () => _refreshing = null,
    ));
    if (r == _Refresh.offline || r == _Refresh.server) {
      // No answer, or a server fault, from the refresh endpoint: keep the
      // session and report a connection problem (or the server's); the next
      // request refreshes again.
      req.extra[refreshOffline] = true;
      return handler.next(
        r == _Refresh.offline
            ? DioException(
                requestOptions: req,
                type: DioExceptionType.connectionError,
                error: 'Token refresh got no answer',
              )
            : DioException(
                requestOptions: req,
                type: DioExceptionType.badResponse,
                response: Response(requestOptions: req, statusCode: status),
                error: 'Token refresh failed on the server',
              ),
      );
    }
    if (r == _Refresh.expired) {
      _onExpired();
      return handler.next(err);
    }
    try {
      final access = await _tokens.access;
      if (access == null) {
        // Signed out while the refresh ran: nothing to retry with.
        _onExpired();
        return handler.next(err);
      }
      // Same RequestOptions, so the Idempotency-Key header is reused.
      req.extra[_retried] = true;
      req.headers['Authorization'] = 'Bearer $access';
      handler.resolve(await _dio.fetch(req));
    } on DioException catch (e) {
      handler.next(e);
    } catch (_) {
      // Storage could not be read: the request fails with its own 401.
      handler.next(err);
    }
  }

  /// One rule for the refresh answer:
  /// - a token: saved, the session goes on;
  /// - the server refusing the token ([isRefusal]): signed out at once;
  /// - the refresh token's own expiry has passed: signed out without asking,
  ///   because the server would refuse it;
  /// - anything else (no answer, a timeout, a bad certificate, a captive
  ///   portal's page or redirect, 404, 407, 408, 429, 5xx, JSON without a
  ///   token): the session is kept and the next request tries again. The
  ///   refresh token's expiry bounds how long this can last.
  Future<(_Refresh, int)> _refresh() async {
    final epoch = _tokens.epoch;
    final String? refresh;
    try {
      refresh = await _tokens.refresh;
    } catch (_) {
      // Storage could not be read: not a server answer, so keep the session.
      return (_Refresh.offline, 0);
    }
    if (refresh == null) return (_Refresh.expired, 0);
    if (jwtExpired(refresh)) return _signOut();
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
      if (access is! String || access.isEmpty) {
        return (_Refresh.server, res.statusCode ?? 0);
      }
      final rotated = tokens['refresh'];
      if (rotated != null && rotated is! String) {
        return (_Refresh.server, res.statusCode ?? 0);
      }
      // Signed out (or in again) while this refresh ran: its tokens are stale.
      if (_tokens.epoch != epoch) return (_Refresh.offline, 0);
      // Rotation: the server blacklists the old refresh token.
      await _tokens.save(access: access, refresh: rotated as String?);
      return (_Refresh.ok, 0);
    } on DioException catch (e) {
      if (isRefusal(e.response)) return _signOut();
      final status = e.response?.statusCode;
      // No answer at all (connection, timeout, certificate) keeps its own
      // message; a server answer that is not a token gets a server message.
      if (status == null) return (_Refresh.offline, 0);
      return (_Refresh.server, status);
    } catch (_) {
      // Not a server answer (e.g. a storage error): keep the session and let
      // the next request try again, instead of failing the shared refresh.
      return (_Refresh.offline, 0);
    }
  }

  /// The server refusing the refresh token: a 401 with a JSON body, or a
  /// 400 or 403 whose JSON names `token_not_valid` or the `refresh` field
  /// anywhere (SimpleJWT, or inside the server's `{success, message, …}`
  /// envelope). A gateway's JSON 403 block page names neither.
  static bool isRefusal(Response<dynamic>? r) {
    final code = r?.statusCode;
    final body = r?.data;
    if (body is! Map) return false;
    if (code == 401) return true;
    if (code != 400 && code != 403) return false;
    return _names(body);
  }

  static bool _names(Object? v) => switch (v) {
    'token_not_valid' => true,
    Map() => v.keys.contains('refresh') || v.values.any(_names),
    List() => v.any(_names),
    _ => false,
  };

  /// True when [jwt] carries an `exp` that has passed. A token that is not
  /// a JWT, or has no `exp`, is not taken as expired.
  static bool jwtExpired(String jwt, {DateTime? now}) {
    final parts = jwt.split('.');
    if (parts.length != 3) return false;
    try {
      final claims = jsonDecode(
        utf8.decode(base64Url.decode(base64Url.normalize(parts[1]))),
      );
      final exp = claims is Map ? claims['exp'] : null;
      if (exp is! num) return false;
      final at = DateTime.fromMillisecondsSinceEpoch((exp * 1000).toInt());
      return !(now ?? DateTime.now()).isBefore(at);
    } on FormatException {
      return false;
    }
  }

  Future<(_Refresh, int)> _signOut() async {
    try {
      await _tokens.clear();
    } catch (_) {
      // Storage could not be cleared: still signed out here; the tokens go on
      // the next clear.
    }
    return (_Refresh.expired, 0);
  }
}

enum _Refresh { ok, expired, offline, server }
