import 'package:aqua_communica/ble/device_mapping.dart';
import 'package:aqua_communica/ble/rx_frames.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('A11: a blank Receiver (UID 0) is refused for signed commands', () {
    expect(
      () => checkedRxUid('00000000'),
      throwsA(
        isA<MappingException>().having(
          (e) => e.message,
          'message',
          contains('not configured yet'),
        ),
      ),
    );
  });

  test('A11: a configured UID passes through unchanged', () {
    expect(checkedRxUid('50000001'), '50000001');
  });
}
