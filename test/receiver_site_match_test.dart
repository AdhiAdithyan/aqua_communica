import 'package:aqua_communica/features/customers/receiver_config_screen.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('only the Receiver registered at the site is accepted', () {
    expect(isSiteReceiver('50000001', '50000001'), isTrue);
    expect(isSiteReceiver('50000001', '50000002'), isFalse);
  });

  test('a site with no Receiver accepts none', () {
    expect(isSiteReceiver(null, '50000001'), isFalse);
    expect(isSiteReceiver(null, null), isFalse);
  });
}
