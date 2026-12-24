import 'package:aqua_communica/ble/rx_config.dart';
import 'package:aqua_communica/ble/rx_profile.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test(
    'profileBodyWith sets mode and pulse, keeps other bits and the limit',
    () {
      final profile = List<int>.filled(26, 0)
        ..[2] = 1
        ..[5] =
            0xF2 // body[3]: other bits set, stop-until-start on
        ..[16] =
            9 // body[14]: old pulse
        ..[17] = 30; // body[15]: run limit, must not change
      final body = profileBodyWith(
        profile,
        const RxConfig(startHold: true, pulseS: 5),
      );
      expect(body.length, 24);
      expect(body[3], 0xF1);
      expect(body[14], 5);
      expect(body[15], 30);
    },
  );

  test('profileBodyWith refuses a pulse outside 1–10 s', () {
    expect(
      () => profileBodyWith(
        List<int>.filled(26, 0)..[2] = 1,
        const RxConfig(pulseS: 0),
      ),
      throwsArgumentError,
    );
  });
}
