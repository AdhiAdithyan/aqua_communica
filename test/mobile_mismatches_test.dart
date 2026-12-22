import 'package:aqua_communica/ble/config_frames.dart';
import 'package:aqua_communica/ble/device_activation.dart';
import 'package:aqua_communica/ble/rx_frames.dart';
import 'package:aqua_communica/core/api_error.dart';
import 'package:flutter_test/flutter_test.dart';

Map<String, dynamic> _json({
  Object? proof = '0123456789ABCDEF01234567',
  Object? licStart,
  Object? licEnd,
  Object? replaces,
  Object? configurable,
}) => {
  'id': 7,
  'device_type': 'transmitter',
  'sl_no': '202611TX00000002',
  'uid': '10000002',
  'secret_code':
      '0102030405060708090A0B0C0D0E0F101112131415161718191A1B1C1D1E1F20',
  'bt_name': 'SILTX0002',
  'validity_from': '2026-11-12',
  'validity_to': '2031-11-12',
  'enc_uid': '48D41E8F',
  'proof': proof,
  'lic_start': licStart,
  'lic_end': licEnd,
  'replaces': replaces,
  'configurable': configurable,
};

void main() {
  group('APP-1 proof', () {
    test(
      'the set frame carries the proof as the 12th field, before the CRC',
      () {
        final frame = configSetFrame(
          const ConfigSet(
            encUid: '48D41E8F',
            serial: '202611TX00000002',
            name: 'SILTX0002',
            secret: '0102030405060708090A0B0C0D0E0F101112131415161718191A1B1C1D1E1F20',
            licStart: 1794421800,
            licEnd: 1952274599,
            flag: 0,
            setTime: 1800000000,
            proof: '0123456789ABCDEF01234567',
          ),
        );
        final fields = frame.substring(0, frame.length - 1).split(',');
        // $1, config, 8 values, proof, then the CRC.
        expect(fields.length, 12);
        expect(fields[10], '0123456789ABCDEF01234567');
        expect(fields.last.length, 8);
      },
    );

    test('the proof is read from the server answer', () {
      expect(CreatedDevice.fromJson(_json()).proof, '0123456789ABCDEF01234567');
    });

    test('a replace answer without a proof still parses', () {
      expect(CreatedDevice.fromJson(_json(proof: null)).proof, isNull);
    });
  });

  group('APP-2 licence seconds from the server', () {
    test('lic_start and lic_end are read', () {
      final d = CreatedDevice.fromJson(
        _json(licStart: 1794421800, licEnd: 1952274599),
      );
      expect(d.licStart, 1794421800);
      expect(d.licEnd, 1952274599);
    });
  });

  group('APP-3 old devices', () {
    test('configurable false stops with the re-issue message', () {
      expect(
        () => CreatedDevice.fromJson(_json(configurable: false)),
        throwsA(
          isA<ApiError>().having(
            (e) => e.message,
            'message',
            'This device was made before secret codes. It must be re-issued.',
          ),
        ),
      );
    });
  });

  group('APP-5 replaced device', () {
    test('replaces is read when the server sends it', () {
      expect(
        CreatedDevice.fromJson(_json(replaces: '202610TX00000001')).replaces,
        '202610TX00000001',
      );
    });
  });

  group('APP-6 409 is not always a session', () {
    ApiError withStatus(int status, String? code) =>
        ApiError('x', status: status, code: code);

    test('session_active code is a session', () {
      expect(withStatus(409, 'session_active').isSessionActive, isTrue);
    });

    test('a device 409 with its own code is not a session', () {
      expect(withStatus(409, 'device_assigned').isSessionActive, isFalse);
    });

    test('409 without a code is read as a session (no code to go by)', () {
      expect(withStatus(409, null).isSessionActive, isTrue);
    });
  });

  group('APP-7 Receiver restart', () {
    test('restart is command 0x30', () {
      expect(RxCmd.restart, 0x30);
    });
    // AQRA, version, command (byte 5), result (byte 6), then the rest.
    List<int> result(int command, int code) => [
      ...'AQRA'.codeUnits,
      1,
      command,
      code,
      0,
      0,
      0,
      0,
      0,
    ];
    test('a BAD_FRAME refusal (command 0, older firmware) is recognised', () {
      final r = RxResult.parse(result(0, 7));
      expect(isRestartUnsupported(r), isTrue);
    });
    test('a restart answer for its own command is not a refusal', () {
      final r = RxResult.parse(result(RxCmd.restart, 0));
      expect(isRestartUnsupported(r), isFalse);
    });
  });
}
