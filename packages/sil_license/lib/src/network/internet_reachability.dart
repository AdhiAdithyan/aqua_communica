import 'dart:async';
import 'dart:io';

import 'package:connectivity_plus/connectivity_plus.dart';

typedef InternetProbe = Future<bool> Function(Uri uri, Duration timeout);

typedef ConnectivityChecker = Future<List<ConnectivityResult>> Function();

/// Confirms outbound internet access — not only a local Wi‑Fi or mobile link.
class InternetReachability {
  InternetReachability({
    Connectivity? connectivity,
    InternetProbe? probe,
    ConnectivityChecker? checkConnectivity,
    this.probeTimeout = const Duration(seconds: 3),
  }) : _checkConnectivity =
           checkConnectivity ??
           (() => (connectivity ?? Connectivity()).checkConnectivity()),
       _probe = probe ?? _defaultProbe;

  final ConnectivityChecker _checkConnectivity;
  final InternetProbe _probe;
  final Duration probeTimeout;

  /// User-facing message when registration / license checks cannot reach the web.
  static const noInternetMessage =
      'No internet connection. Check your network and try again.';

  /// HTTP probes used to confirm real internet (captive-portal style, then fallback).
  static const probeUrls = <String>[
    'https://connectivitycheck.gstatic.com/generate_204',
    'https://one.one.one.one/cdn-cgi/trace',
  ];

  /// Returns `true` only when a network interface is up **and** a probe succeeds.
  Future<bool> hasAccess() async {
    if (!await hasInterface()) return false;
    return _probeInternet();
  }

  /// Fast radio check only — no HTTP probe.
  ///
  /// App API and license HTTP use this so a slow or failing probe (low
  /// coverage) does not delay or block the real request. The shell banner
  /// still uses [hasAccess] / [probeInternetOnly].
  Future<bool> hasInterface() async {
    try {
      final results = await _checkConnectivity();
      return results.any((r) => r != ConnectivityResult.none);
    } catch (_) {
      return false;
    }
  }

  /// Probes the network without re-reading [Connectivity] (for banner polling).
  Future<bool> probeInternetOnly() => _probeInternet();

  Future<bool> _probeInternet() async {
    for (final url in probeUrls) {
      if (await _probe(Uri.parse(url), probeTimeout)) {
        return true;
      }
    }
    return false;
  }

  static Future<bool> _defaultProbe(Uri uri, Duration timeout) async {
    final client = HttpClient();
    client.connectionTimeout = timeout;
    try {
      // GET matches Android captive-portal checks; HEAD is unreliable on 204 URLs.
      final request = await client.getUrl(uri).timeout(timeout);
      final response = await request.close().timeout(timeout);
      final code = response.statusCode;
      await response.drain<void>();
      return code == 204 || (code >= 200 && code < 400);
    } catch (_) {
      return false;
    } finally {
      client.close(force: true);
    }
  }
}
