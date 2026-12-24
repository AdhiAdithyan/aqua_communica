import 'package:aqua_communica/ble/config_frames.dart';
import 'package:flutter_test/flutter_test.dart';

// Made-up secret 01..20, as in the firmware answers (part 4).
const _secret =
    '0102030405060708090A0B0C0D0E0F101112131415161718191A1B1C1D1E1F20';

ConfigSet _set(String encUid, String serial, String name, {String? proof}) =>
    ConfigSet(
      encUid: encUid,
      serial: serial,
      name: name,
      secret: _secret,
      licStart: 1794421800,
      licEnd: 1952274599,
      flag: 1,
      setTime: 1794458765,
      proof: proof,
    );

void main() {
  group('TX, repeater and Receiver vectors (firmware answers part 4)', () {
    test('TX: 12-field frame checksum', () {
      final f = configSetFrame(
        _set(
          '48D41E8F',
          '202611TX00000002',
          'SILTX0002',
          proof: 'AEAF391818994B95904F1FC4',
        ),
      );
      expect(f, endsWith('1794458765,AEAF391818994B95904F1FC4,F45C8050#'));
    });
    test('TX: 11-field frame checksum', () {
      final f = configSetFrame(
        _set('48D41E8F', '202611TX00000002', 'SILTX0002'),
      );
      expect(f, endsWith('1794458765,FAD45FD8#'));
    });
    test('Repeater: 12-field frame checksum', () {
      final f = configSetFrame(
        _set(
          '3962FB06',
          '202611RP00000001',
          'SILRP0001',
          proof: 'F72AF80DB33F0C86C0C81C7C',
        ),
      );
      expect(f, endsWith('1794458765,F72AF80DB33F0C86C0C81C7C,625193D9#'));
    });
    test('Repeater: 11-field frame checksum', () {
      final f = configSetFrame(
        _set('3962FB06', '202611RP00000001', 'SILRP0001'),
      );
      expect(f, endsWith('1794458765,A145AD06#'));
    });
    test('Receiver: 12-field frame checksum', () {
      final f = configSetFrame(
        _set(
          '5099FB46',
          '202611RX00000001',
          'SILRX0001',
          proof: '1A1D325720EA6ABFBF42DE65',
        ),
      );
      expect(f, endsWith('1794458765,1A1D325720EA6ABFBF42DE65,8733E157#'));
    });
    test('Receiver: 11-field frame checksum', () {
      final f = configSetFrame(
        _set('5099FB46', '202611RX00000001', 'SILRX0001'),
      );
      expect(f, endsWith('1794458765,7E33A817#'));
    });
  });
}
