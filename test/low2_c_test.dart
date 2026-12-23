import 'dart:convert';

import 'package:aqua_communica/core/api_error.dart';
import 'package:aqua_communica/ble/device_activation.dart';
import 'package:aqua_communica/data/customers.dart';
import 'package:aqua_communica/data/given_devices.dart';
import 'package:aqua_communica/data/label_printer.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';

CreatedDevice _identity({String serial = '202612TX00000001', String? bt}) =>
    CreatedDevice(
      id: 42,
      deviceType: 'transmitter',
      serialNumber: serial,
      uid: '10000001',
      secretCode:
          '0123456789ABCDEF0123456789ABCDEF0123456789ABCDEF0123456789ABCDEF',
      bluetoothName: bt ?? 'SILTX0001',
    );

Map<String, dynamic> _settings({Object? pump = 30, Object? alarm = 25}) => {
  'pumpMaxRunMin': pump,
  'lowAlarmPct': alarm,
  'offlineAlertMin': 15,
};

void main() {
  group('SiteSettings.fromJson', () {
    test('a fractional value is refused, not truncated', () {
      expect(
        () => SiteSettings.fromJson(_settings(pump: 25.9)),
        throwsA(
          isA<ApiError>().having(
            (e) => e.message,
            'message',
            contains('pumpMaxRunMin'),
          ),
        ),
      );
    });

    test('a whole number as a double is accepted', () {
      expect(SiteSettings.fromJson(_settings(pump: 30.0)).pumpMaxRunMin, 30);
    });

    test('a value out of the contract range is refused', () {
      expect(
        () => SiteSettings.fromJson(_settings(pump: 4)),
        throwsA(isA<ApiError>()),
      );
      expect(
        () => SiteSettings.fromJson(_settings(alarm: 30)),
        throwsA(isA<ApiError>()),
      );
    });
  });

  group('CustomerSite.fromJson', () {
    Map<String, dynamic> site({bool withId = true, Object? id = 'S1'}) => {
      if (withId) 'siteId': id,
      'name': 'Lake House',
      'settings': _settings(),
    };

    test('a missing or empty siteId is an error, not "null"', () {
      expect(
        () => CustomerSite.fromJson(site(withId: false)),
        throwsA(isA<ApiError>()),
      );
      expect(
        () => CustomerSite.fromJson(site(id: '')),
        throwsA(isA<ApiError>()),
      );
      expect(
        () => CustomerSite.fromJson(site(id: null)),
        throwsA(isA<ApiError>()),
      );
    });

    test('a valid siteId is kept', () {
      expect(CustomerSite.fromJson(site()).siteId, 'S1');
    });
  });

  group('FakeStaffApi.addUser', () {
    test('the stored email is lowercase, so later lookups match', () async {
      final api = FakeStaffApi(delay: Duration.zero);
      final u = await api.addUser(
        'C2',
        email: '  RAVI@Example.in ',
        firstName: 'Ravi',
      );
      expect(u.email, 'ravi@example.in');
      final users = (await api.customer('C2')).users;
      expect(users.any((x) => x.email == 'ravi@example.in'), isTrue);
    });
  });

  group('PrinterDevice.fromMap', () {
    test('a missing or empty address gives no device', () {
      expect(PrinterDevice.fromMap({'name': 'P'}), isNull);
      expect(PrinterDevice.fromMap({'address': '', 'name': 'P'}), isNull);
      expect(PrinterDevice.fromMap({'address': null}), isNull);
    });

    test('an address is kept', () {
      final p = PrinterDevice.fromMap({'address': 'AA:BB', 'name': 'P'});
      expect(p?.address, 'AA:BB');
      expect(p?.name, 'P');
    });
  });

  group('labelBytes', () {
    test(
      'a non-ASCII character is one "?", and wrapping counts characters',
      () {
        // 17 X and one emoji: 18 characters, so the row must wrap at 32 only
        // when it is longer than the line. One '?' per character, never '??'.
        final g = GivenDevice(
          _identity(bt: 'X' * 17 + '\u{1F600}'),
          DateTime(2026, 12, 16, 10, 30),
        );
        final lines = latin1
            .decode(labelBytes(g))
            .replaceAll(
              RegExp('\x1B@|\x1B[aEd][\x00-\x03]|\x1D![\x00-\x11]'),
              '',
            )
            .split('\n');
        expect(lines, contains('XXXXXXXXXXXXXXXXX?'));
        expect(lines.any((l) => l.contains('??')), isFalse);
      },
    );
  });

  group('GivenDeviceStore.markEnded', () {
    test('memory store ends only the newest record in use', () async {
      final store = MemoryGivenDeviceStore();
      await store.add(GivenDevice(_identity(), DateTime(2026, 12, 1)));
      await store.add(GivenDevice(_identity(), DateTime(2026, 12, 2)));
      expect(await store.markEnded('202612TX00000001', GivenEnd.reset), isTrue);
      final all = await store.all();
      expect(all[0].at, DateTime(2026, 12, 2));
      expect(all[0].end, GivenEnd.reset);
      expect(all[1].end, isNull);
    });

    test('memory store reports when no record matches', () async {
      final store = MemoryGivenDeviceStore();
      expect(await store.markEnded('NOPE', GivenEnd.reset), isFalse);
    });

    test('secure store ends only the newest record in use', () async {
      FlutterSecureStorage.setMockInitialValues({});
      final store = SecureGivenDeviceStore();
      await store.add(GivenDevice(_identity(), DateTime(2026, 12, 1)));
      await store.add(GivenDevice(_identity(), DateTime(2026, 12, 2)));
      expect(
        await store.markEnded('202612TX00000001', GivenEnd.replaced),
        isTrue,
      );
      final all = await store.all();
      expect(all[0].end, GivenEnd.replaced);
      expect(all[1].end, isNull);
      expect(await store.markEnded('NOPE', GivenEnd.reset), isFalse);
    });
  });
}
