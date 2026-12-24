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

  test('crc32Ieee matches the standard check value', () {
    expect(crc32Ieee('123456789'.codeUnits), 0xCBF43926);
  });

  test('profileBodyWith makes the body checksum again', () {
    final profile = List<int>.filled(26, 0)
      ..[2] = 1
      ..[5] = 0x02
      ..[16] = 2
      ..[17] = 10;
    final body = profileBodyWith(
      profile,
      const RxConfig(startHold: false, stopUntilStart: true, pulseS: 5),
    );
    final crc = crc32Ieee(body.sublist(0, 20));
    expect(body.sublist(20, 24), [
      crc & 0xFF,
      (crc >> 8) & 0xFF,
      (crc >> 16) & 0xFF,
      (crc >> 24) & 0xFF,
    ]);
    expect(body[3], 0x02);
    expect(body[14], 5);
  });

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
