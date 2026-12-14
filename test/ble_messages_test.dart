import 'dart:async';

import 'package:aqua_communica/core/api_error.dart';
import 'package:aqua_communica/features/common/widgets.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('a denied Bluetooth permission is explained, not dumped', () {
    final e = PlatformException(
      code: 'startScan',
      message: 'Permission android.permission.BLUETOOTH_SCAN required',
    );
    expect(scanErrorText(e), startsWith('Allow Nearby devices'));
    expect(
      scanErrorText('Turn Bluetooth on and try again.'),
      'Turn Bluetooth on and try again.',
    );
  });

  test('Bluetooth control without internet says why', () {
    expect(
      bleErrorText(ApiError('No connection to the server.', offline: true)),
      startsWith('No internet. Bluetooth control still needs the internet'),
    );
    // An error the app raised itself is not "no internet".
    expect(
      bleErrorText(ApiError('Server returned a bad frame.')),
      'Server returned a bad frame.',
    );
    // A server answer is shown as the server gave it.
    expect(bleErrorText(ApiError('Not allowed', status: 403)), 'Not allowed');
    expect(
      bleErrorText(TimeoutException('x')),
      'No answer from the receiver. Move closer and try again.',
    );
  });

  testWidgets('a written message is shown as it is, with Reconnect', (t) async {
    await t.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ErrorView(bleLostText, onRetry: () {}, retryLabel: 'Reconnect'),
        ),
      ),
    );
    expect(find.text(bleLostText), findsOneWidget);
    expect(find.textContaining('Something went wrong'), findsNothing);
    expect(find.text('Reconnect'), findsOneWidget);
  });
}
