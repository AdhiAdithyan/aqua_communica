import 'dart:async';

import 'package:aqua_communica/ble/config_frames.dart';
import 'package:aqua_communica/ble/config_link.dart';
import 'package:aqua_communica/ble/device_activation.dart';
import 'package:aqua_communica/ble/device_mapping.dart'
    show DeviceMismatch, MappingException;
import 'package:flutter_test/flutter_test.dart';

/// Worked examples of "AQUA COMMUNICA production configuration over
/// Bluetooth" (17-12-2026). The secret is the made-up 01..20.
const secret =
    '0102030405060708090A0B0C0D0E0F101112131415161718191A1B1C1D1E1F20';

/// Adds the CRC32C the document puts before the closing `#`.
String signed(String body) => '$body${crcHex(body)}#';

/// Replies to each frame sent: [respond] gets the frame and its number (1-based)
/// and returns the replies to emit (none = lost).
class FakePort implements ConfigPort {
  FakePort(this.respond);

  final List<String> Function(String frame, int n) respond;
  final sent = <String>[];

  /// How many writes fail before one goes through (a full write queue).
  int sendFailures = 0;
  int connectFailures = 0;
  bool connected = false;
  final _ctl = StreamController<String>.broadcast();

  @override
  Future<void> connect(String address) async {
    if (connectFailures > 0) {
      connectFailures--;
      throw StateError('no link');
    }
    connected = true;
  }

  @override
  Future<void> send(String frame) async {
    if (sendFailures > 0) {
      sendFailures--;
      throw StateError('write failed');
    }
    sent.add(frame);
    for (final r in respond(frame, sent.length)) {
      scheduleMicrotask(() => _ctl.add(r));
    }
  }

  @override
  Stream<String> get replies => _ctl.stream;

  /// Whether a reply listener is still attached (a timed-out wait must not
  /// leave one behind).
  bool get hasListener => _ctl.hasListener;

  @override
  Future<void> disconnect() async {}
}

final tx = NearbyDevice(address: 'AA:01', name: 'SILTX0002', rssi: -50);

CreatedDevice txIdentity({
  String? encUid = '48D41E8F',
  String? secretHex,
  String? proof = '0123456789ABCDEF01234567',
  String validFrom = '2026-11-12',
  String validTo = '2029-11-12',
  int? licStart,
  int? licEnd,
  int? licenceCheck = 0,
}) => CreatedDevice(
  id: 5,
  deviceType: 'transmitter',
  serialNumber: '202611TX00000002',
  uid: '10000002',
  secretCode: secretHex ?? secret,
  bluetoothName: 'SILTX0002',
  validFrom: validFrom,
  validTo: validTo,
  // The server always sends the seconds and the flag with a proof (A-19).
  licStart: licStart ?? 1794458730,
  licEnd: licEnd ?? 1889202599,
  licenceCheck: licenceCheck ?? -1,
  encUid: encUid,
  proof: proof,
);

ConfigLink linkWith(FakePort port) => ConfigLink(
  newPort: () => port,
  replyTimeout: const Duration(milliseconds: 200),
  settle: Duration.zero,
);

/// The configured reply of the TX example.
final configuredTx = signed(
  '\$0,configured,10000002,202611TX00000002,SILTX0002,$secret,'
  '1794458730,1889202599,0,1794458765,',
);

void main() {
  // APP-10: the reply timeouts match the firmware; do not shorten them.
  test('reply timeouts: TX and Receiver 3 s, repeater and Gateway 6 s', () {
    expect(ConfigLink.timeoutFor('SILTX0002'), const Duration(seconds: 3));
    expect(ConfigLink.timeoutFor('SILRX0001'), const Duration(seconds: 3));
    expect(ConfigLink.timeoutFor('SILRP0001'), const Duration(seconds: 6));
    expect(ConfigLink.timeoutFor('SILGW0001'), const Duration(seconds: 6));
  });

  group('checksums and UID encryption', () {
    test('CRC32C check value', () {
      expect(crc32c('123456789'.codeUnits), 0xE3069283);
    });

    test('checksum of the clear frame text', () {
      expect(crcHex(r'$2,config_clear,10000002,202611TX00000002,'), '4E6BD221');
    });

    test('enc_uid of the TX, repeater and gateway examples', () {
      expect(
        encryptUid(
          uid: '10000002',
          secretHex: secret,
          serial: '202611TX00000002',
        ),
        '48D41E8F',
      );
      expect(
        encryptUid(
          uid: '20000001',
          secretHex: secret,
          serial: '202611RP00000001',
        ),
        '3962FB06',
      );
      expect(
        encryptUid(
          uid: '40000001',
          secretHex: secret,
          serial: '202611GW00000001',
        ),
        '1B9E97AF',
      );
    });
  });

  group('frames', () {
    // Gateway vector from the Gateway firmware test gw_test_idcfg.c, section 8
    // (made-up secret 01..20). The proof is computed by the server; the test
    // takes it as given and checks only the checksums.
    const gwSet = ConfigSet(
      encUid: '1B9E97AF',
      serial: '202611GW00000001',
      name: 'SILGW0001',
      secret: secret,
      licStart: 1794421800,
      licEnd: 1952274599,
      flag: 1,
      setTime: 1794458765,
    );
    test('Gateway vector: 12-field frame checksum', () {
      final frame = configSetFrame(
        const ConfigSet(
          encUid: '1B9E97AF',
          serial: '202611GW00000001',
          name: 'SILGW0001',
          secret: secret,
          licStart: 1794421800,
          licEnd: 1952274599,
          flag: 1,
          setTime: 1794458765,
          proof: '568CAFD07809C956123029A0',
        ),
      );
      expect(frame.length, 180);
      expect(frame, endsWith('1794458765,568CAFD07809C956123029A0,39B1D7C1#'));
    });
    // The frame builder still encodes a frame without proof (a bench vector);
    // the firmware refuses it, and ConfigLink never sends one (A-26).
    test('Gateway vector: 11-field frame checksum (bench encoding only)', () {
      final frame = configSetFrame(gwSet);
      expect(frame.length, 155);
      expect(frame, endsWith('1794458765,03247B67#'));
    });
    test('set frame equals the document example', () {
      final frame = configSetFrame(
        const ConfigSet(
          encUid: '48D41E8F',
          serial: '202611TX00000002',
          name: 'SILTX0002',
          secret: secret,
          licStart: 1794458730,
          licEnd: 1889202599,
          flag: 0,
          setTime: 1794458765,
        ),
      );
      expect(
        frame,
        '\$1,config,48D41E8F,202611TX00000002,SILTX0002,$secret,'
        '1794458730,1889202599,0,1794458765,B8ED495E#',
      );
    });

    test('clear frame equals the document example', () {
      expect(
        configClearFrame(uid: '10000002', serial: '202611TX00000002'),
        r'$2,config_clear,10000002,202611TX00000002,4E6BD221#',
      );
    });

    test('configured reply of the document parses and checks', () {
      final r = ConfigReply.parse(
        '\$0,configured,10000002,202611TX00000002,SILTX0002,$secret,'
        '1794458730,1889202599,0,1794458765,E52CD77D#',
      );
      expect(r.status, 'configured');
      expect(r.checksumOk, isTrue);
      expect(r.fields.length, 8);
      expect(r.fields[0], '10000002');
    });

    test('cleared reply of the document checks', () {
      final r = ConfigReply.parse(
        r'$2,cleared,10000002,202611TX00000002,CC56931B#',
      );
      expect(r.checksumOk, isTrue);
      expect(r.fields, ['10000002', '202611TX00000002']);
    });

    test('a reply with a wrong checksum is flagged', () {
      final r = ConfigReply.parse(
        r'$2,cleared,10000002,202611TX00000002,00000000#',
      );
      expect(r.checksumOk, isFalse);
    });

    test('India dates convert both ways', () {
      // 1794458730 = 12-11-2026 10:15:30 India time.
      expect(utcSecondsToIndiaDate(1794458730), '2026-11-12');
      expect(utcSecondsToIndiaDate(1889202599), '2029-11-12');
      expect(indiaDateToUtcSeconds('2026-11-12'), 1794421800);
      expect(
        indiaDateToUtcSeconds('2026-11-12', endOfDay: true),
        1794421800 + 86399,
      );
    });
  });

  group('CreatedDevice enc_uid', () {
    test('read from create-device and sent back only when present', () {
      final d = CreatedDevice.fromJson({
        'device_type': 'transmitter',
        'sl_no': '202611TX00000002',
        'uid': '10000002',
        'secret_code': secret,
        'bt_name': 'SILTX0002',
        'enc_uid': '48D41E8F',
      });
      expect(d.encUid, '48D41E8F');
      expect(d.toJson()['enc_uid'], '48D41E8F');
      final none = CreatedDevice.fromJson({
        'device_type': 'transmitter',
        'sl_no': 'TX0001',
        'uid': '10000001',
        'secret_code': 'a1b2c3d4',
        'bt_name': 'SILTX0001',
      });
      expect(none.encUid, isNull);
      expect(none.toJson().containsKey('enc_uid'), isFalse);
    });
  });

  group('ConfigLink', () {
    test('readIdentity: blank device gives null', () async {
      final port = FakePort((f, n) => [r'$0,not_configured#']);
      expect(await linkWith(port).readIdentity(tx), isNull);
      expect(port.sent, [configCheckFrame]);
    });

    test('readIdentity: configured device gives its identity', () async {
      final port = FakePort((f, n) => [configuredTx]);
      final d = await linkWith(port).readIdentity(tx);
      expect(d, isNotNull);
      expect(d!.deviceType, 'transmitter');
      expect(d.serialNumber, '202611TX00000002');
      expect(d.uid, '10000002');
      expect(d.bluetoothName, 'SILTX0002');
      expect(d.secretCode, secret);
      expect(d.validFrom, '2026-11-12');
      expect(d.validTo, '2029-11-12');
      expect(d.licenceCheck, 0);
    });

    test('damaged read is asked again once', () async {
      final bad = configuredTx.replaceFirst(
        RegExp(r'[0-9A-F]{8}#$'),
        '00000000#',
      );
      final port = FakePort((f, n) => [n == 1 ? bad : configuredTx]);
      final d = await linkWith(port).readIdentity(tx);
      expect(d?.serialNumber, '202611TX00000002');
      expect(port.sent.length, 2);
    });

    test(
      'writeIdentity: saved sends the frame of the server identity',
      () async {
        final port = FakePort(
          (f, n) => [r'$1,saved,10000002,202611TX00000002#'],
        );
        await linkWith(port).writeIdentity(tx, txIdentity());
        expect(port.sent.length, 1);
        expect(
          port.sent.single,
          startsWith('\$1,config,48D41E8F,202611TX00000002,SILTX0002,$secret,'),
        );
        final body = port.sent.single.substring(
          0,
          port.sent.single.lastIndexOf(',') + 1,
        );
        expect(port.sent.single, '$body${crcHex(body)}#');
      },
    );

    test('a lost reply leaves no listener behind after the answer', () async {
      final port = FakePort((f, n) => [n == 1 ? '' : r'$0,not_configured#']);
      expect(await linkWith(port).readIdentity(tx), isNull);
      expect(port.sent.length, 2);
      expect(port.hasListener, isFalse);
    });

    test(
      'configured reply with a non-number date is a clear refusal',
      () async {
        final bad = signed(
          '\$0,configured,10000002,202611TX00000002,SILTX0002,$secret,'
          'x1794458730,1889202599,0,1794458765,',
        );
        final port = FakePort((f, n) => [bad]);
        await expectLater(
          linkWith(port).readIdentity(tx),
          throwsA(
            isA<MappingException>().having(
              (e) => e.message,
              'message',
              contains('not a number'),
            ),
          ),
        );
      },
    );

    test('writeIdentity: a lost reply is sent again once', () async {
      final port = FakePort(
        (f, n) => [n == 1 ? '' : r'$1,saved,10000002,202611TX00000002#'],
      );
      await linkWith(port).writeIdentity(tx, txIdentity());
      expect(port.sent.length, 2);
      expect(port.sent[1], port.sent[0]);
    });

    test('writeIdentity: checksum_error is sent again', () async {
      final port = FakePort(
        (f, n) => [
          n == 1
              ? r'$1,checksum_error#'
              : r'$1,saved,10000002,202611TX00000002#',
        ],
      );
      await linkWith(port).writeIdentity(tx, txIdentity());
      expect(port.sent.length, 2);
    });

    test(
      'writeIdentity: already_configured with the same identity is saved',
      () async {
        final port = FakePort(
          (f, n) => [n == 1 ? r'$1,already_configured#' : configuredTx],
        );
        await linkWith(port).writeIdentity(tx, txIdentity());
        expect(port.sent.length, 2);
        expect(port.sent[1], configCheckFrame);
      },
    );

    test(
      'writeIdentity: already_configured with another identity fails',
      () async {
        final port = FakePort(
          (f, n) => [
            n == 1
                ? r'$1,already_configured#'
                : signed(
                    '\$0,configured,10000002,202611TX00000002,SILTX0002,'
                    '${'FF' * 32},1794458730,1889202599,0,1794458765,',
                  ),
          ],
        );
        expect(
          linkWith(port).writeIdentity(tx, txIdentity()),
          throwsA(isA<MappingException>()),
        );
      },
    );

    test('A1: an all-zero or all-F secret is refused before anything is sent', () async {
      for (final bad in ['0' * 64, 'F' * 64]) {
        final port = FakePort((f, n) => [r'$1,saved,10000002,202611TX00000002#']);
        await expectLater(
          linkWith(port).writeIdentity(tx, txIdentity(secretHex: bad)),
          throwsA(
            isA<MappingException>().having(
              (e) => e.message,
              'message',
              'The secret is not valid. Generate a new one.',
            ),
          ),
        );
        expect(port.sent, isEmpty);
      }
    });

    test('A2: a check reply store_failed says the record cannot be read', () async {
      final port = FakePort((f, n) => [r'$0,store_failed#']);
      await expectLater(
        linkWith(port).readIdentity(tx),
        throwsA(
          isA<MappingException>().having(
            (e) => e.message,
            'message',
            isNot(contains('Send again')),
          ),
        ),
      );
    });

    test('A5: a busy read-back is not taken as blank; the set is not sent again', () async {
      final port = FakePort((f, n) => [n == 1 ? r'$1,already_configured#' : r'$0,busy#']);
      await expectLater(
        linkWith(port).writeIdentity(tx, txIdentity()),
        throwsA(isA<MappingException>()),
      );
      expect(port.sent.where((f) => f.startsWith(r'$1,')).length, 1);
    });

    test('writeIdentity: format_error is not sent again', () async {
      final port = FakePort((f, n) => [r'$1,format_error#']);
      await expectLater(
        linkWith(port).writeIdentity(tx, txIdentity()),
        throwsA(isA<MappingException>()),
      );
      expect(port.sent.length, 1);
    });

    test('busy is sent again once, then saved', () async {
      final port = FakePort(
        (f, n) => [
          n == 1 ? r'$1,busy#' : r'$1,saved,10000002,202611TX00000002#',
        ],
      );
      await linkWith(port).writeIdentity(tx, txIdentity());
      expect(port.sent.length, 2);
    });

    test('A-12: store_failed then mismatch is sent again with the same set time', () async {
      final port = FakePort(
        (f, n) => f.startsWith(r'$0')
            ? [r'$0,mismatch#']
            : [
                n == 1
                    ? r'$1,store_failed#'
                    : r'$1,saved,10000002,202611TX00000002#',
              ],
      );
      await linkWith(port).writeIdentity(tx, txIdentity());
      final sets = port.sent.where((f) => f.startsWith(r'$1')).toList();
      expect(sets.length, 2);
      expect(sets[1], sets[0]);
    });

    test('a failed write is tried once more, then saved', () async {
      final port = FakePort((f, n) => [r'$1,saved,10000002,202611TX00000002#'])
        ..sendFailures = 1;
      await linkWith(port).writeIdentity(tx, txIdentity());
      expect(port.sent.length, 1);
    });
    test('a failed write twice fails', () async {
      final port = FakePort((f, n) => [r'$1,saved,10000002,202611TX00000002#'])
        ..sendFailures = 2;
      await expectLater(
        linkWith(port).writeIdentity(tx, txIdentity()),
        throwsA(isA<MappingException>()),
      );
    });
    test('the agreed packet size must carry the reply (A-9)', () {
      expect(() => checkReplyMtu(161), throwsA(isA<MappingException>()));
      expect(() => checkReplyMtu(162), returnsNormally);
      expect(() => checkReplyMtu(247), returnsNormally);
    });
    test('A-19: a set without licence start is refused, nothing sent', () async {
      final port = FakePort((f, n) => [r'$1,saved,10000002,202611TX00000002#']);
      final bad = CreatedDevice(
        id: 5,
        deviceType: 'transmitter',
        serialNumber: '202611TX00000002',
        uid: '10000002',
        secretCode: secret,
        bluetoothName: 'SILTX0002',
        validFrom: '2026-11-12',
        validTo: '2029-11-12',
        licenceCheck: 0,
        encUid: '48D41E8F',
        proof: '0123456789ABCDEF01234567',
      );
      await expectLater(
        linkWith(port).writeIdentity(tx, bad),
        throwsA(isA<MappingException>()),
      );
      expect(port.sent, isEmpty);
    });
    test('A-21: the flag as a JSON boolean is read; a missing flag is refused', () async {
      Map<String, Object?> json(Object? flag) => {
        'id': 5,
        'device_type': 'transmitter',
        'sl_no': '202611TX00000002',
        'uid': '10000002',
        'secret_code': secret,
        'bt_name': 'SILTX0002',
        'validity_from': '2026-11-12',
        'validity_to': '2029-11-12',
        'lic_start': 1794458730,
        'lic_end': 1889202599,
        'licence_check_enable': flag,
        'enc_uid': '48D41E8F',
        'proof': '0123456789ABCDEF01234567',
      };
      expect(CreatedDevice.fromJson(json(true)).licenceCheck, 1);
      expect(CreatedDevice.fromJson(json(false)).licenceCheck, 0);
      expect(CreatedDevice.fromJson(json(1)).licenceCheck, 1);
      final missing = CreatedDevice.fromJson(json(null));
      final port = FakePort((f, n) => [r'$1,saved,10000002,202611TX00000002#']);
      await expectLater(
        linkWith(port).writeIdentity(tx, missing),
        throwsA(isA<MappingException>()),
      );
      expect(port.sent, isEmpty);
    });
    test('A-22: a blank check does not wait for a restart', () async {
      final port = FakePort((f, n) => [r'$0,not_configured#']);
      // The real settle (2 s) is kept here: the test measures it.
      final link = ConfigLink(
        newPort: () => port,
        replyTimeout: const Duration(milliseconds: 200),
      );
      final sw = Stopwatch()..start();
      await link.clearIdentity(tx);
      sw.stop();
      expect(sw.elapsed, lessThan(const Duration(seconds: 1)));
      expect(port.sent.length, 1);
    });
    test('A-23: after a set with no answer, the next try reads the unit first', () async {
      // The first set gets no answer (both sends); then the unit holds it.
      final port = FakePort((f, n) => n <= 2 ? const [] : [configuredTx]);
      final link = linkWith(port);
      await expectLater(
        link.writeIdentity(tx, txIdentity()),
        throwsA(isA<MappingException>()),
      );
      await link.writeIdentity(tx, txIdentity());
      // Two set frames, then a check; no set is sent again.
      expect(port.sent.length, 3);
      expect(port.sent.last, configCheckFrame);
    });
    test('A-24: the details refusal names its possible causes', () async {
      final port = FakePort((f, n) => [r'$1,format_error#']);
      await expectLater(
        linkWith(port).writeIdentity(tx, txIdentity()),
        throwsA(
          isA<MappingException>().having(
            (e) => e.message,
            'message',
            allOf(contains('licence range is reversed'), contains('proof is wrong')),
          ),
        ),
      );
    });
    test('A-4: an end before the start is refused, nothing sent', () async {
      final port = FakePort((f, n) => [r'$1,saved,10000002,202611TX00000002#']);
      final bad = txIdentity(licStart: 2000000000, licEnd: 1000000000);
      await expectLater(
        linkWith(port).writeIdentity(tx, bad),
        throwsA(isA<MappingException>()),
      );
      expect(port.sent, isEmpty);
    });
    test(
      'A-10: a proof that is not 24 capital hex is refused, nothing sent',
      () async {
        for (final proof in [
          '0123456789ABCDEF0123456',
          '0123456789abcdef01234567',
        ]) {
          final port = FakePort(
            (f, n) => [r'$1,saved,10000002,202611TX00000002#'],
          );
          await expectLater(
            linkWith(port).writeIdentity(tx, txIdentity(proof: proof)),
            throwsA(isA<MappingException>()),
          );
          expect(port.sent, isEmpty);
        }
      },
    );
    test('A-26: a set without proof is never sent', () async {
      final port = FakePort((f, n) => [r'$1,saved,10000002,202611TX00000002#']);
      await expectLater(
        linkWith(port).writeIdentity(tx, txIdentity(proof: null)),
        throwsA(isA<MappingException>()),
      );
      expect(port.sent, isEmpty);
    });
    test('busy twice: the user is asked to wait and try again', () async {
      final port = FakePort((f, n) => [r'$1,busy#']);
      await expectLater(
        linkWith(port).writeIdentity(tx, txIdentity()),
        throwsA(
          isA<MappingException>().having(
            (e) => e.message,
            'message',
            contains('busy'),
          ),
        ),
      );
      expect(port.sent.length, 2);
    });

    test('already_configured on a blank read stops: no loop', () async {
      final port = FakePort(
        (f, n) => [n == 1 ? r'$1,already_configured#' : r'$0,not_configured#'],
      );
      await expectLater(
        linkWith(port).writeIdentity(tx, txIdentity()),
        throwsA(
          isA<MappingException>().having(
            (e) => e.message,
            'message',
            contains('support'),
          ),
        ),
      );
      expect(port.sent.length, 2);
    });

    test('a read-back with other validity dates or flag does not match', () {
      final sent = txIdentity();
      expect(sent.matches(txIdentity()), isTrue);
      final otherEnd = CreatedDevice(
        id: 5,
        deviceType: 'transmitter',
        serialNumber: '202611TX00000002',
        uid: '10000002',
        secretCode: secret,
        bluetoothName: 'SILTX0002',
        validFrom: '2026-11-12',
        validTo: '2030-11-12',
      );
      expect(sent.matches(otherEnd), isFalse);
      final flagged = CreatedDevice(
        id: 5,
        deviceType: 'transmitter',
        serialNumber: '202611TX00000002',
        uid: '10000002',
        secretCode: secret,
        bluetoothName: 'SILTX0002',
        validFrom: '2026-11-12',
        validTo: '2029-11-12',
        licenceCheck: 1,
      );
      expect(sent.matches(flagged), isFalse);
    });

    test('A-20: the read-back compares seconds: same date, other seconds does not match', () {
      final sent = txIdentity();
      final sameDate = CreatedDevice(
        id: 5,
        deviceType: 'transmitter',
        serialNumber: '202611TX00000002',
        uid: '10000002',
        secretCode: secret,
        bluetoothName: 'SILTX0002',
        validFrom: '2026-11-12',
        validTo: '2029-11-12',
        licStart: sent.licStart! + 1,
        licEnd: sent.licEnd,
        licenceCheck: 0,
      );
      expect(sent.matches(sameDate), isFalse);
    });
    test('A-20: the seconds are enough: no date text needed to match', () {
      final sent = txIdentity();
      final noDates = CreatedDevice(
        id: 5,
        deviceType: 'transmitter',
        serialNumber: '202611TX00000002',
        uid: '10000002',
        secretCode: secret,
        bluetoothName: 'SILTX0002',
        licStart: sent.licStart,
        licEnd: sent.licEnd,
        licenceCheck: 0,
      );
      expect(sent.matches(noDates), isTrue);
    });

    test('writeIdentity: no answer twice fails with send again', () async {
      final port = FakePort((f, n) => const []);
      await expectLater(
        linkWith(port).writeIdentity(tx, txIdentity()),
        throwsA(
          isA<MappingException>().having(
            (e) => e.message,
            'message',
            contains('No answer'),
          ),
        ),
      );
      expect(port.sent.length, 2);
    });

    test(
      'writeIdentity: a wrong identity is refused before any link',
      () async {
        final port = FakePort((f, n) => const []);
        final link = linkWith(port);
        await expectLater(
          link.writeIdentity(tx, txIdentity(encUid: null)),
          throwsA(isA<MappingException>()),
        );
        await expectLater(
          link.writeIdentity(tx, txIdentity(secretHex: 'a1b2c3d4')),
          throwsA(isA<MappingException>()),
        );
        expect(port.connected, isFalse);
        expect(port.sent, isEmpty);
      },
    );

    test('clearIdentity: reads, clears with the device numbers', () async {
      final cleared = signed(r'$2,cleared,10000002,202611TX00000002,');
      expect(cleared, r'$2,cleared,10000002,202611TX00000002,CC56931B#');
      final port = FakePort((f, n) => [n == 1 ? configuredTx : cleared]);
      await linkWith(port).clearIdentity(tx);
      expect(port.sent, [
        configCheckFrame,
        r'$2,config_clear,10000002,202611TX00000002,4E6BD221#',
      ]);
    });

    test(
      'clearIdentity: a mismatch is cleared with the server identity',
      () async {
        final cleared = signed(r'$2,cleared,10000002,202611TX00000002,');
        final mismatch = signed(r'$0,mismatch,');
        final port = FakePort((f, n) => [n == 1 ? mismatch : cleared]);
        await linkWith(port).clearIdentity(tx, identity: txIdentity());
        expect(port.sent, [
          configCheckFrame,
          r'$2,config_clear,10000002,202611TX00000002,4E6BD221#',
        ]);
      },
    );

    test(
      'clearIdentity: a mismatch without the server identity is refused',
      () async {
        final mismatch = signed(r'$0,mismatch,');
        final port = FakePort((f, n) => [mismatch]);
        await expectLater(
          linkWith(port).clearIdentity(tx),
          throwsA(isA<DeviceMismatch>()),
        );
        expect(port.sent, [configCheckFrame]);
      },
    );

    test(
      'clearIdentity: wrong_device after a mismatch is the mismatch error',
      () async {
        final mismatch = signed(r'$0,mismatch,');
        final wrong = signed(r'$2,wrong_device,');
        final port = FakePort((f, n) => [n == 1 ? mismatch : wrong]);
        await expectLater(
          linkWith(port).clearIdentity(tx, identity: txIdentity()),
          throwsA(isA<DeviceMismatch>()),
        );
      },
    );

    test(
      'clearIdentity: waits settle after cleared, the Gateway restarts',
      () async {
        final cleared = signed(r'$2,cleared,10000002,202611TX00000002,');
        final port = FakePort((f, n) => [n == 1 ? configuredTx : cleared]);
        final link = ConfigLink(
          newPort: () => port,
          replyTimeout: const Duration(milliseconds: 200),
          settle: const Duration(milliseconds: 300),
        );
        final sw = Stopwatch()..start();
        await link.clearIdentity(tx);
        expect(
          sw.elapsed,
          greaterThanOrEqualTo(const Duration(milliseconds: 300)),
        );
      },
    );

    test(
      'clearIdentity: a lost cleared reply still waits for the restart',
      () async {
        // Send 1: check, 2: clear (reply lost), 3: the resend finds it cleared.
        final port = FakePort(
          (f, n) => n == 1
              ? [configuredTx]
              : n == 2
              ? const <String>[]
              : [r'$2,not_configured#'],
        );
        final link = ConfigLink(
          newPort: () => port,
          replyTimeout: const Duration(milliseconds: 200),
          settle: const Duration(milliseconds: 300),
        );
        final sw = Stopwatch()..start();
        await link.clearIdentity(tx);
        expect(
          sw.elapsed,
          greaterThanOrEqualTo(const Duration(milliseconds: 300)),
        );
      },
    );

    test('clearIdentity: no wait when nothing was cleared', () async {
      final port = FakePort((f, n) => [r'$0,not_configured#']);
      final link = ConfigLink(
        newPort: () => port,
        replyTimeout: const Duration(milliseconds: 200),
        settle: const Duration(milliseconds: 300),
      );
      final sw = Stopwatch()..start();
      await link.clearIdentity(tx);
      expect(sw.elapsed, lessThan(const Duration(milliseconds: 300)));
    });

    test('clearIdentity: nothing to clear sends only the read', () async {
      final port = FakePort((f, n) => [r'$0,not_configured#']);
      await linkWith(port).clearIdentity(tx);
      expect(port.sent.length, 1);
    });

    test('clearIdentity: wrong_device fails', () async {
      final port = FakePort(
        (f, n) => [n == 1 ? configuredTx : r'$2,wrong_device#'],
      );
      await expectLater(
        linkWith(port).clearIdentity(tx),
        throwsA(isA<MappingException>()),
      );
    });

    test('clearIdentity: format_error is reported, not sent again', () async {
      final port = FakePort(
        (f, n) => [n == 1 ? configuredTx : r'$2,format_error#'],
      );
      await expectLater(
        linkWith(port).clearIdentity(tx),
        throwsA(
          isA<MappingException>().having(
            (e) => e.message,
            'message',
            contains('Check the UID and serial'),
          ),
        ),
      );
      expect(port.sent.length, 2);
    });

    test('clearIdentity: store_failed says nothing was cleared', () async {
      final port = FakePort(
        (f, n) => [n == 1 ? configuredTx : r'$2,store_failed#'],
      );
      await expectLater(
        linkWith(port).clearIdentity(tx),
        throwsA(
          isA<MappingException>().having(
            (e) => e.message,
            'message',
            contains('Nothing was cleared'),
          ),
        ),
      );
      expect(port.sent.length, 2);
    });

    test('an unreachable device names itself and the switch hint', () async {
      final port = FakePort((f, n) => const [])..connectFailures = 2;
      await expectLater(
        linkWith(port).readIdentity(tx),
        throwsA(
          isA<MappingException>().having(
            (e) => e.message,
            'message',
            allOf(
              contains('SILTX0002'),
              contains('within 2 minutes'),
              contains('SW1'),
            ),
          ),
        ),
      );
    });
  });
}
