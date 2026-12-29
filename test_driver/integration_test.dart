// Host side of `flutter drive`: saves each binding.takeScreenshot(name) as a PNG
// in $SCREENSHOT_DIR (default build/screenshots).
// Run: flutter drive --driver=test_driver/integration_test.dart \
//   --target=integration_test/screenshots_test.dart -d <device> --flavor customer
import 'dart:convert';
import 'dart:io';

import 'package:integration_test/integration_test_driver.dart';

Future<void> main() {
  final out = Platform.environment['SCREENSHOT_DIR'] ?? 'build/screenshots';
  return integrationDriver(
    responseDataCallback: (data) async {
      final shots = (data?['screenshots'] as List?) ?? const [];
      Directory(out).createSync(recursive: true);
      for (final (i, s) in shots.indexed) {
        final m = s as Map;
        final name = m['screenshot_name'] ?? m['screenshotName'] ?? 'shot_$i';
        File('$out/$name.png')
            .writeAsBytesSync(List<int>.from(m['bytes'] as List));
      }
      stdout.writeln('saved ${shots.length} screenshots to $out');
      await writeResponseData(data, testOutputFilename: 'screenshots_response');
      return;
    },
    writeResponseOnFailure: true,
  );
}
