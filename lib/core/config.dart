import 'package:flutter_blue_plus/flutter_blue_plus.dart' show License;

/// Build-time configuration. Nothing secret lives here.
///
/// flutter run \
///   --dart-define=API_ORIGIN=https://aqua.example.in \
///   --dart-define=USE_FAKE_DATA=true
class AppConfig {
  AppConfig._();

  /// Server origin, without a path. The APK auth endpoints live under
  /// `/AQUACOMMUNICA/apk-1/`, the token refresh under `/AQUACOMMUNICA/web/core/`.
  static const apiOrigin =
      String.fromEnvironment('API_ORIGIN', defaultValue: 'https://aqua.example.in');

  /// Base path of the spec v1.1 section 12 data API (sites, levels, alerts,
  /// commands). Pending on the server: see Pending_API_List.
  static const dataApiPath =
      String.fromEnvironment('DATA_API_PATH', defaultValue: '/api/v1');

  /// While the server's data endpoints are pending, the app reads tanks,
  /// alerts, history and pump commands from [FakeAquaApi].
  static const useFakeData = bool.fromEnvironment('USE_FAKE_DATA', defaultValue: true);

  /// Auth against a local fake as well (demo / UI tests without a server).
  static const useFakeAuth = bool.fromEnvironment('USE_FAKE_AUTH', defaultValue: false);

  static const apkPrefix = '/AQUACOMMUNICA/apk-1';
  static const refreshPath = '/AQUACOMMUNICA/web/core/token/refresh/';

  /// flutter_blue_plus 2.x requires a licence choice on connect. Softland is a
  /// for-profit company, so a commercial FlutterBluePlus licence must be bought.
  static const bleLicense = License.commercial;

  static const pollInterval = Duration(seconds: 30);
  static const staleAfterS = 600;
}
