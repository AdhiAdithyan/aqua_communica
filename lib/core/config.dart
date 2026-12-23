import 'package:flutter/services.dart' show appFlavor;
import 'package:flutter_blue_plus/flutter_blue_plus.dart' show License;

import '../data/models.dart' show UserRole;

/// Which app this build is: `flutter run --flavor customer|staff` (Android
/// product flavors, iOS schemes of the same names).
enum AppFlavor {
  /// Parent and child customers. Email + password, then an emailed OTP.
  customer,

  /// Company executives, dealers, dealer executives and production. Email + password, no OTP.
  staff;

  static AppFlavor parse(String? s) => switch (s) {
    'staff' => staff,
    _ => customer,
  };

  /// Only customers verify sign-in with an emailed OTP; the server decides,
  /// this drives the screen texts.
  bool get usesOtp => this == customer;

  String get appName => switch (this) {
    customer => 'AQUA COMMUNICA',
    staff => 'AQUA Staff',
  };

  /// Roles this app lets in; others are told to use the other app.
  bool allows(UserRole r) => switch (this) {
    customer => r == UserRole.parentUser || r == UserRole.childUser,
    staff =>
      r == UserRole.executive ||
          r == UserRole.dealer ||
          r == UserRole.dealerExecutive ||
          r == UserRole.production,
  };
}

/// Build-time configuration. Nothing secret lives here.
///
/// flutter run \
///   --dart-define=API_ORIGIN=https://aqua.example.in \
///   --dart-define=USE_FAKE_DATA=true
class AppConfig {
  AppConfig._();

  /// Server origin, without a path. The APK auth endpoints live under
  /// `/AQUACOMMUNICA/apk/`, the token refresh under `/AQUACOMMUNICA/web/core/`.
  static const apiOrigin = String.fromEnvironment(
    'API_ORIGIN',
    defaultValue: 'https://aqua.example.in',
  );

  /// True in a release build that did not set API_ORIGIN: the placeholder
  /// origin above must never ship. Checked by `buildDio`.
  static const originMissingInRelease =
      bool.fromEnvironment('dart.vm.product') &&
      !bool.hasEnvironment('API_ORIGIN');

  /// Base path of the data API (sites, levels, alerts, commands, customers).
  static const dataApiPath = String.fromEnvironment(
    'DATA_API_PATH',
    defaultValue: '/api/v1',
  );

  /// Auth against a local fake (demo / UI tests without a server).
  static const useFakeAuth = bool.fromEnvironment(
    'USE_FAKE_AUTH',
    defaultValue: false,
  );

  /// The app reads tanks, alerts, history, customers and pump commands from
  /// the live data API. Defaults to the auth choice: the offline demo
  /// (`USE_FAKE_AUTH=true`) serves them from [FakeAquaApi] and [FakeStaffApi],
  /// so a fake session never calls the live server. Set `USE_FAKE_DATA`
  /// explicitly only to override that.
  static const useFakeData = bool.fromEnvironment(
    'USE_FAKE_DATA',
    defaultValue: useFakeAuth,
  );

  /// The flavor built (`--flavor`; always set on Android and iOS builds),
  /// else APP_FLAVOR (tests, other platforms), else customer.
  static final flavor = AppFlavor.parse(
    appFlavor ?? const String.fromEnvironment('APP_FLAVOR'),
  );

  /// `version` in pubspec.yaml; sent to the license server.
  static const appVersion = '1.0.0';

  /// Staff app: the product name at the Softland license server. Default: the
  /// name the AQUA server itself registers with.
  static const licenseProject = String.fromEnvironment(
    'LICENSE_PROJECT',
    defaultValue: 'Aqua_communica',
  );

  /// Staff app: the LIVE license server instead of the QA one.
  static const licenseLive = bool.fromEnvironment('LICENSE_LIVE');

  static const apkPrefix = '/AQUACOMMUNICA/apk';

  static const refreshPath = '/AQUACOMMUNICA/web/core/token/refresh/';

  /// flutter_blue_plus 2.x requires a licence choice on connect. Softland is a
  /// for-profit company, so a commercial FlutterBluePlus licence must be bought.
  static const bleLicense = License.commercial;

  /// Gives the identity to devices over Bluetooth (Give Life, Reset, Replace)
  /// with the real server. On by default; `--dart-define=BLE_CONFIG=false`
  /// turns it off. The demo login never uses it. The server must send
  /// `enc_uid`, a 16-character serial and a 9-character Bluetooth name, or a
  /// create uses up a number that cannot be sent.
  static const bleConfig = bool.fromEnvironment(
    'BLE_CONFIG',
    defaultValue: true,
  );

  static const pollInterval = Duration(seconds: 30);
  static const staleAfterS = 600;
}
