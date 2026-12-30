import 'package:flutter_test/flutter_test.dart';

import 'package:aqua_communica/ble/device_activation.dart';

void main() {
  test('SILRX type name matches SILRX and AQRX- advertised names', () {
    expect(bleNameMatches('SILRX', 'SILRX'), isTrue);
    expect(bleNameMatches('SILRX0001', 'SILRX'), isTrue);
    expect(bleNameMatches('AQRX-1A2B3C4D', 'SILRX'), isTrue);
  });

  test('other types do not take AQRX- names', () {
    expect(bleNameMatches('AQRX-1A2B3C4D', 'SILTX'), isFalse);
    expect(bleNameMatches('AQRX-1A2B3C4D', 'SILGW'), isFalse);
    expect(bleNameMatches('SILTX01', 'SILRX'), isFalse);
  });
}
