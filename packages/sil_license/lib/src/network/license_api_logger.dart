/// Log helper for Softland licence HTTP traffic.
///
/// Android logcat: `adb logcat | findstr SoftlandAPI`
/// Android Studio: filter by `SoftlandAPI`
class LicenseApiLogger {
  LicenseApiLogger._();

  static const tag = 'SoftlandAPI';
  static var enabled = false;

  static void configure({required bool on}) {
    enabled = on;
    if (on) {
      log('License API logging enabled');
    }
  }

  static void log(String message) {
    if (!enabled) return;
    for (final line in message.split('\n')) {
      final trimmed = line.trimRight();
      if (trimmed.isEmpty) continue;
      // print() is the most reliable way to reach Android logcat (flutter tag).
      // ignore: avoid_print
      print('[$tag] $trimmed');
    }
  }
}
