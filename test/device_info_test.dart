import 'package:aqua_communica/data/models.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('reporting defaults to true and false is read from the server', () {
    final rx = DeviceInfo.fromJson({
      'uid': '50000001',
      'cls': 'RX',
      'online': false,
      'lastSeen': null,
      'reporting': false,
    });
    expect(rx.reporting, isFalse);
    expect(rx.online, isFalse);

    final tx = DeviceInfo.fromJson({
      'uid': '10000001',
      'cls': 'TX',
      'online': true,
      'lastSeen': null,
    });
    expect(tx.reporting, isTrue);
  });
}
