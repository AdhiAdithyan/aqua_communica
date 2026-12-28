import 'package:aqua_communica/ble/device_activation.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  // The server's address came from the phone that did the replacement.
  const registered = RegisteredDevice(null, currentAddress: 'AA:AA');

  tearDown(() => debugDefaultTargetPlatformOverride = null);

  test('A-25: elsewhere the server address decides, as before', () {
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    expect(replacedHere(registered, 'BB:BB', localNewAddress: null), isTrue);
    expect(replacedHere(registered, 'AA:AA', localNewAddress: null), isFalse);
  });

  test('A-25: on iPhone a working unit is not "replaced" by another phone', () {
    debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
    // This phone never replaced anything: the server's address is ignored.
    expect(replacedHere(registered, 'BB:BB', localNewAddress: null), isFalse);
    expect(replacedHere(registered, 'AA:AA', localNewAddress: null), isFalse);
  });

  test('A-25: on iPhone the address this phone recorded decides', () {
    debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
    // This phone replaced the old unit with the one at CC:CC.
    expect(replacedHere(registered, 'AA:AA', localNewAddress: 'CC:CC'), isTrue);
    expect(replacedHere(registered, 'CC:CC', localNewAddress: 'CC:CC'), isFalse);
  });
}
