import 'package:flutter_test/flutter_test.dart';

import 'package:aqua_communica/ble/device_activation.dart';

void main() {
  test('SILRX type name matches SILRX names only', () {
    expect(bleNameMatches('SILRX', 'SILRX'), isTrue);
    expect(bleNameMatches('SILRX0001', 'SILRX'), isTrue);
  });

  // A-14: a Receiver 1.2.0 advertises AQRX-; the scan refuses it with
  // "old firmware", so the name never matches a set-up type.
  test('AQRX- names match no set-up type', () {
    expect(bleNameMatches('AQRX-1A2B3C4D', 'SILRX'), isFalse);
    expect(bleNameMatches('AQRX-1A2B3C4D', 'SILTX'), isFalse);
    expect(bleNameMatches('AQRX-1A2B3C4D', 'SILGW'), isFalse);
    expect(bleNameMatches('SILTX01', 'SILRX'), isFalse);
  });
}
