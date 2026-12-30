// Staff "My customers": fake API rules, Receiver CONFIG over Bluetooth, and
// the dealer's set-up flow through the UI.
import 'dart:async';

import 'package:aqua_communica/app.dart';
import 'package:aqua_communica/ble/rx_config.dart';
import 'package:aqua_communica/ble/rx_link.dart';
import 'package:aqua_communica/ble/device_mapping.dart';
import 'package:aqua_communica/core/api_error.dart';
import 'package:aqua_communica/core/config.dart';
import 'package:aqua_communica/data/auth_repository.dart';
import 'package:aqua_communica/data/customers.dart';
import 'package:aqua_communica/data/fake_aqua_api.dart';
import 'package:aqua_communica/data/models.dart';
import 'package:aqua_communica/data/providers.dart';
import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'licensed.dart';

List<int> le32(int v) => [for (var i = 0; i < 4; i++) v >> (8 * i) & 0xFF];

/// Receiver that answers CONFIG and reads the mode back in AQRA [10], [11].
class ConfigReceiver implements RxTransport {
  ConfigReceiver({
    this.firstResult = 0,
    this.storePulse,
    this.stray = false,
    this.failWrite = false,
  });
  final bool stray; // a pump result (cmd 0x02) arrives before the answer
  bool failWrite = false; // the GATT write fails (link dropped)
  int firstResult; // e.g. 5 BAD_CHALLENGE on the first try
  final int? storePulse; // simulate a device saving another value
  int _nonce = 1, mode = 0, pulse = 0;
  final writes = <List<int>>[];
  final _res = StreamController<List<int>>.broadcast();

  List<int> get challenge => List.generate(8, (i) => (_nonce * 7 + i) & 0xFF);

  @override
  Future<List<int>> readStatusBytes() async => [
    ...'AQRS'.codeUnits,
    1,
    3,
    1,
    0,
    ...le32(0x50000001),
    ...le32(0x10000001),
    ...le32(20),
    0,
    255,
    0,
    0,
    ...challenge,
  ];

  @override
  Future<void> writeCommand(List<int> f) async {
    if (failWrite) throw StateError('GATT write failed');
    writes.add(f);
    var res = firstResult;
    firstResult = 0;
    if (res == 0 && f.sublist(12, 20).toString() != challenge.toString()) {
      res = 5;
    }
    if (res == 0) {
      mode = f[6];
      pulse = storePulse ?? f[7];
    }
    _nonce++;
    scheduleMicrotask(() {
      if (stray) _res.add([...'AQRA'.codeUnits, 1, 0x02, 3, 0, 0, 0, 0, 0]);
      _res.add([...'AQRA'.codeUnits, 1, f[5], res, 0, 0, 0, mode, pulse]);
    });
  }

  @override
  Stream<List<int>> get resultBytes => _res.stream;
}

class SigningApi extends FakeAquaApi {
  final args = <(int, int, int)>[];
  @override
  Future<List<int>> bleCommandFrame(
    String rxUid, {
    required int cmd,
    int arg1 = 0,
    int arg2 = 0,
    required List<int> challenge,
    required String idempotencyKey,
  }) async {
    args.add((cmd, arg1, arg2));
    return [
      ...'AQRC'.codeUnits,
      1,
      cmd,
      arg1,
      arg2,
      ...le32(0x50000001),
      ...challenge,
      ...List.filled(12, 0xAA),
    ];
  }
}

void main() {
  test('sites are grouped by place, those without one last', () {
    CustomerSite s(String id, String? place) =>
        CustomerSite(siteId: id, name: id, location: place);
    final c = Customer(
      id: 'C',
      name: 'n',
      email: 'e',
      sites: [s('1', null), s('2', 'Farm'), s('3', 'Home'), s('4', ' farm ')],
    );
    expect(
      [for (final (p, l) in c.sitesByPlace) (p, l.map((x) => x.siteId).join())],
      [('Farm', '24'), ('Home', '3'), (null, '1')],
    );
  });

  const newOwner = CustomerRegistration(
    firstName: 'Ravi',
    lastName: 'Menon',
    email: 'Ravi@x.in',
    phoneNumber: '9847022222',
    address: '2 Lake Road',
    district: 'Kochi',
    state: 'Kerala',
    pincode: '682001',
    gstNumber: '',
  );

  test('a transfer sends the new owner, without a password', () async {
    late RequestOptions sent;
    final dio = Dio()
      ..interceptors.add(
        InterceptorsWrapper(
          onRequest: (o, h) {
            sent = o;
            h.resolve(
              Response(
                requestOptions: o,
                statusCode: o.path.endsWith('/request') ? 202 : 200,
                data: {
                  'transfer_id': 7,
                  'status': o.path.endsWith('/request')
                      ? 'pending'
                      : 'completed',
                  'otp_sent_to': 'a***@x.in',
                },
              ),
            );
          },
        ),
      );
    final api = HttpStaffApi(dio);
    await api.confirmTransfer('C1', 7, '012345', idempotencyKey: 'k2');
    expect(sent.method, 'POST');
    expect(sent.path, endsWith('/customers/C1/transfer-ownership/confirm'));
    expect(sent.headers['Idempotency-Key'], 'k2');
    expect(sent.data, {'transfer_id': 7, 'otp': '012345'});

    final r = await api.requestTransfer('C1', newOwner, idempotencyKey: 'k1');
    expect((r.id, r.sentTo, r.completed), (7, 'a***@x.in', false));
    expect(sent.method, 'POST');
    expect(sent.path, endsWith('/customers/C1/transfer-ownership/request'));
    expect(sent.headers['Idempotency-Key'], 'k1');
    expect(sent.data, {
      'first_name': 'Ravi',
      'last_name': 'Menon',
      'email': 'ravi@x.in',
      'state': 'Kerala',
      'district': 'Kochi',
      'phone_number': '9847022222',
      'address': '2 Lake Road',
      'pincode': '682001',
    });
  });

  test('a transfer moves all sites once and drops the family', () async {
    final created = <String>[];
    final api = FakeStaffApi(
      delay: Duration.zero,
      onNewOwner: (o) async => created.add(o.email),
    );
    final before = (await api.customer('C1')).sites;
    final first = await api.requestTransfer(
      'C1',
      newOwner,
      idempotencyKey: 'k0',
    );
    final r = await api.requestTransfer('C1', newOwner, idempotencyKey: 'k1');
    final same = await api.requestTransfer(
      'C1',
      newOwner,
      idempotencyKey: 'k1',
    );
    expect(same.id, r.id);
    // Nothing moves before the right code; a new request cancels the first.
    for (final (id, code) in [(first.id, '123456'), (r.id, '000000')]) {
      await expectLater(
        api.confirmTransfer('C1', id, code, idempotencyKey: 'c'),
        throwsA(isA<ApiError>()),
      );
    }
    expect((await api.customer('C1')).sites, before);
    for (var i = 0; i < 2; i++) {
      await api.confirmTransfer(
        'C1',
        r.id,
        FakeStaffApi.demoTransferCode,
        idempotencyKey: 'c',
      );
    }
    final again = await api.requestTransfer(
      'C1',
      newOwner,
      idempotencyKey: 'k1',
    );
    expect(again.completed, isTrue);
    expect(created, ['Ravi@x.in']);
    final old = await api.customer('C1');
    expect(old.sites, isEmpty);
    expect(old.users.map((u) => u.role), [UserRole.parentUser]);
    final now = (await api.customers()).where((c) => c.email == 'ravi@x.in');
    expect(now.single.sites, before);
    // A known email is refused and nothing moves.
    final other = (await api.customers())[1];
    await expectLater(
      api.requestTransfer(other.id, newOwner, idempotencyKey: 'k2'),
      throwsA(isA<ApiError>()),
    );
    expect((await api.customer(other.id)).sites, other.sites);
  });

  test('tank material, shape and width are read, sent and validated', () {
    const tank = TankInfo(
      type: 'overhead',
      material: 'other',
      materialName: 'Ferro cement',
      shape: 'cylindrical',
      widthCm: 120,
    );
    final back = TankInfo.fromJson(tank.toJson());
    expect(back.material, 'other');
    expect(back.materialName, 'Ferro cement');
    expect(back.shape, 'cylindrical');
    expect(back.widthCm, 120);
    expect(back.summary, contains('Ferro cement · Cylindrical · 120 cm wide'));
    // A named material only means something for `other`.
    expect(
      TankInfo.fromJson({'material': 'steel', 'materialName': 'x'})
          .materialName,
      isNull,
    );
    expect(
      const TankInfo(material: 'other').validate(),
      'Enter the tank material.',
    );
    expect(
      const TankInfo(material: 'wood').validate(),
      'Unknown tank material.',
    );
    expect(
      const TankInfo(shape: 'hexagonal').validate(),
      'Unknown tank shape.',
    );
    expect(
      const TankInfo(widthCm: 9).validate(),
      'Tank width must be 10–3000 cm.',
    );
    expect(const TankInfo(widthCm: 3000, material: 'steel').validate(), isNull);
  });

  test('tank details are sent to the server and read back', () async {
    final sent = <Object?>[];
    final dio = Dio()
      ..interceptors.add(
        InterceptorsWrapper(
          onRequest: (o, h) {
            sent.add(o.data);
            h.resolve(
              Response(
                requestOptions: o,
                statusCode: 200,
                // The server always sends the settings back (required).
                data: {
                  'siteId': 'S1',
                  'settings': {
                    'pumpMaxRunMin': 30,
                    'lowAlarmPct': 25,
                    'offlineAlertMin': 15,
                  },
                  ...o.data as Map,
                },
              ),
            );
          },
        ),
      );
    final api = HttpStaffApi(dio);
    const tank = TankInfo(type: 'overhead', heightCm: 150, capacityL: 1000);
    final site = await api.addSite('C1', name: 'A', tank: tank);
    expect(site.tank.toJson(), tank.toJson());
    const own = TankInfo(type: 'other', typeName: 'Fibre tank');
    expect(TankInfo.fromJson(own.toJson()).summary, 'Fibre tank');
    expect(const TankInfo(type: 'other').summary, 'Other');
    await api.addSite('C1', name: 'B');
    await api.updateSite('S1', name: 'A', tank: const TankInfo());
    const none = {
      'type': null,
      'typeName': null,
      'heightCm': null,
      'capacityL': null,
      'sensorCount': null,
      'material': null,
      'materialName': null,
      'shape': null,
      'widthCm': null,
    };
    expect(sent, [
      {
        'name': 'A',
        'tank': {
          ...none,
          'type': 'overhead',
          'typeName': null,
          'heightCm': 150,
          'capacityL': 1000,
        },
      },
      {'name': 'B', 'tank': none},
      {'name': 'A', 'location': null, 'tank': none},
    ]);
  });

  group('FakeStaffApi', () {
    test('replace needs a free device of the same class', () async {
      final api = FakeStaffApi(delay: Duration.zero);
      Future<SiteDevice> swap(String serial, String type, [String? uid]) =>
          api.replaceDevice(
            'S1',
            uid ?? '10000001',
            serialNumber: serial,
            deviceType: type,
            oldUnit: 'cleared',
          );
      Matcher status(int s) =>
          throwsA(isA<ApiError>().having((e) => e.status, 'status', s));
      await expectLater(swap('NONE-1', 'transmitter'), status(404));
      await expectLater(swap('SN-1', 'receiver'), status(400));
      await expectLater(swap('SN-1', 'transmitter', '10000002'), status(404));
      final d = await swap('SN-1', 'transmitter');
      final site = (await api.myAccount()).sites.single;
      expect(site.devices.map((x) => x.uid), [d.uid, '40000001', '50000001']);
      // Now in use, so it cannot take another device's place.
      await expectLater(swap('SN-1', 'transmitter', d.uid), status(409));
    });

    test('tanks of one customer share a Gateway or repeater only', () async {
      final api = FakeStaffApi(delay: Duration.zero);
      final a = await api.addSite('C1', name: 'A');
      final b = await api.addSite('C1', name: 'B');
      Future<SiteDevice> add(String site, String serial, String type) =>
          api.assignDevice(site, serialNumber: serial, deviceType: type);
      Matcher code(String c) =>
          throwsA(isA<ApiError>().having((e) => e.code, 'code', c));

      final before = (await api.customer('C1')).deviceCount;
      final gw = await add(a.siteId, 'GW-1', 'gateway');
      final tx = await add(a.siteId, 'TX-1', 'transmitter');
      await add(a.siteId, 'RX-1', 'receiver');

      // By serial number: the same device, counted once.
      expect((await add(b.siteId, 'gw-1', 'gateway')).uid, gw.uid);
      expect((await api.customer('C1')).deviceCount, before + 3);
      await expectLater(
        add(b.siteId, 'TX-1', 'transmitter'),
        code('device_assigned'),
      );
      await expectLater(
        add(b.siteId, 'RX-1', 'receiver'),
        code('device_assigned'),
      );
      await expectLater(
        api.shareDevice(b.siteId, tx.uid),
        code('device_assigned'),
      );
      // Not across customers.
      await expectLater(add('S4', 'GW-1', 'gateway'), code('device_assigned'));
      await expectLater(
        api.shareDevice('S4', gw.uid),
        throwsA(isA<ApiError>().having((e) => e.status, 'status', 404)),
      );
      // One Gateway per site still holds.
      await expectLater(api.shareDevice('S1', gw.uid), code('class_taken'));
    });

    late FakeStaffApi api;
    setUp(() => api = FakeStaffApi(delay: Duration.zero));

    test('lists allocated customers with sites and users', () async {
      final list = await api.customers();
      expect(list, hasLength(4));
      final joseph = list.firstWhere((c) => c.id == 'C4');
      expect(joseph.sites.single.missing, ['TX', 'RX']);
      expect(joseph.incompleteSites, 1);
      expect(list.first.matches('thrissur'), isTrue);
      expect(list.first.matches('palakkad'), isFalse);
    });

    test('assign device: one TX/GW/RX per site, repeaters and pump controllers free', () async {
      final d = await api.assignDevice(
        'S4',
        serialNumber: 'sn-tx-9',
        deviceType: 'transmitter',
      );
      expect(d.cls, 'TX');
      expect(d.name, 'SN-TX-9');
      await expectLater(
        api.assignDevice('S4', serialNumber: 'X', deviceType: 'transmitter'),
        throwsA(isA<ApiError>().having((e) => e.code, 'code', 'class_taken')),
      );
      await api.assignDevice(
        'S4',
        serialNumber: 'F1',
        deviceType: 'repeater_l1',
      );
      await api.assignDevice(
        'S4',
        serialNumber: 'F2',
        deviceType: 'repeater_l2',
      );
      await expectLater(
        api.assignDevice('S4', serialNumber: 'USED-1', deviceType: 'gateway'),
        throwsA(isA<ApiError>().having((e) => e.status, 'status', 409)),
      );
      await expectLater(
        api.assignDevice('S4', serialNumber: 'NONE-1', deviceType: 'gateway'),
        throwsA(isA<ApiError>().having((e) => e.status, 'status', 404)),
      );
      final site = (await api.customer('C4')).sites.single;
      expect(site.devices.map((d) => d.cls), ['TX', 'FR', 'FR']);
      await api.removeDevice('S4', d.uid);
      expect((await api.customer('C4')).sites.single.missing, contains('TX'));
    });

    test('settings are range-checked', () async {
      expect(const SiteSettings(pumpMaxRunMin: 4).validate(), isNotNull);
      // The server caps the run limit at 60 min (SettingsInput).
      expect(const SiteSettings(pumpMaxRunMin: 61).validate(), isNotNull);
      expect(const SiteSettings(pumpMaxRunMin: 120).validate(), isNotNull);
      expect(const SiteSettings(pumpMaxRunMin: 60).validate(), isNull);
      expect(const SiteSettings(lowAlarmPct: 30).validate(), isNotNull);
      expect(const SiteSettings(offlineAlertMin: 121).validate(), isNotNull);
      await api.saveSettings('S1', const SiteSettings(pumpMaxRunMin: 60));
      final s = (await api.customer('C1')).sites.single.settings;
      expect(s.pumpMaxRunMin, 60);
      await expectLater(
        api.saveSettings('S1', const SiteSettings(lowAlarmPct: 75)),
        throwsA(isA<ApiError>()),
      );
    });

    test('family users: add, no duplicates, holder stays', () async {
      final u = await api.addUser(
        'C2',
        email: 'ravi@example.in',
        firstName: 'Ravi',
      );
      expect(u.role, UserRole.childUser);
      await expectLater(
        api.addUser('C1', email: 'RAVI@example.in', firstName: 'R'),
        throwsA(isA<ApiError>()),
      );
      await expectLater(
        api.removeUser('C2', 21),
        throwsA(isA<ApiError>().having((e) => e.status, 'status', 403)),
      );
      await api.removeUser('C2', u.id);
      expect((await api.customer('C2')).users, hasLength(1));
    });
  });

  group('Receiver CONFIG 0x03', () {
    test('current settings come from the Profile read (0004)', () {
      // [0] source, [1] restart needed, [2..25] body: [0] version 1,
      // [3] mode bits, [14] pulse.
      List<int> profile({int version = 1, int mode = 0, int pulse = 2}) {
        final b = List<int>.filled(26, 0);
        b[2] = version;
        b[2 + 3] = mode;
        b[2 + 14] = pulse;
        return b;
      }

      expect(
        RxConfig.fromProfile(profile(mode: 1, pulse: 5)),
        const RxConfig(startHold: true, pulseS: 5),
      );
      expect(
        RxConfig.fromProfile(profile(mode: 2, pulse: 3)),
        const RxConfig(stopUntilStart: true, pulseS: 3),
      );
      expect(RxConfig.fromProfile(profile(version: 2)), isNull);
      expect(RxConfig.fromProfile(profile(pulse: 0)), isNull);
      expect(RxConfig.fromProfile(List<int>.filled(24, 0)), isNull);
    });

    test('waits for its own answer, not another command\'s result', () async {
      final rx = ConfigReceiver(stray: true);
      const c = RxConfig(startHold: true, pulseS: 3);
      final (res, back) = await runRxConfig(rx, SigningApi(), c);
      expect(res.result, 0);
      expect(back, c);
    });

    test('a failed write raises its error, no stray timeout later', () async {
      final rx = ConfigReceiver(failWrite: true);
      await expectLater(
        runRxConfig(
          rx,
          SigningApi(),
          const RxConfig(pulseS: 2),
          timeout: const Duration(milliseconds: 20),
        ),
        throwsA(isA<StateError>()),
      );
      // An unawaited timeout would fail the test as an uncaught error here.
      await Future<void>.delayed(const Duration(milliseconds: 60));
    });

    test('sends mode bits and pulse, checks the read-back', () async {
      final rx = ConfigReceiver();
      final api = SigningApi();
      const c = RxConfig(startHold: true, stopUntilStart: true, pulseS: 4);
      final (res, back) = await runRxConfig(rx, api, c);
      expect(res.result, 0);
      expect(back, c);
      expect(api.args.single, (0x03, 3, 4));
      expect(rx.writes.single[6], 3);
    });

    test('retries once on BAD_CHALLENGE with a new challenge', () async {
      final rx = ConfigReceiver(firstResult: 5);
      final api = SigningApi();
      final (res, _) = await runRxConfig(rx, api, const RxConfig(pulseS: 2));
      expect(res.result, 0);
      expect(rx.writes, hasLength(2));
      expect(rx.writes[0].sublist(12, 20), isNot(rx.writes[1].sublist(12, 20)));
    });

    test('read-back mismatch is an error', () async {
      final rx = ConfigReceiver(storePulse: 9);
      await expectLater(
        runRxConfig(rx, SigningApi(), const RxConfig(pulseS: 2)),
        throwsA(isA<RxConfigMismatch>()),
      );
    });

    test('pulse outside 1–10 is refused before sending', () {
      expect(
        () => runRxConfig(
          ConfigReceiver(),
          SigningApi(),
          const RxConfig(pulseS: 0),
        ),
        throwsArgumentError,
      );
    });
  });

  group('Dealer UI', () {
    Future<void> settle(WidgetTester t, [int n = 6]) async {
      for (var i = 0; i < n; i++) {
        await t.pump(const Duration(milliseconds: 250));
      }
    }

    Future<void> tap(WidgetTester t, Finder f) async {
      await t.ensureVisible(f);
      await t.pump();
      await t.tap(f);
      await settle(t);
    }

    Future<void> boot(
      WidgetTester t,
      String email, {
      FakeStaffApi? staff,
    }) async {
      t.view.physicalSize = const Size(1080, 2600);
      t.view.devicePixelRatio = 3;
      addTearDown(t.view.reset);
      await t.pumpWidget(
        ProviderScope(
          overrides: [
            flavorProvider.overrideWithValue(AppFlavor.staff),
            ...licensed,
            authRepositoryProvider.overrideWithValue(FakeAuthRepository()),
            deviceLinkProvider.overrideWithValue(
              const DummyDeviceLink(delay: Duration.zero),
            ),
            aquaApiProvider.overrideWithValue(FakeAquaApi()),
            staffApiProvider.overrideWithValue(staff ?? FakeStaffApi()),
          ],
          child: const AquaApp(),
        ),
      );
      await t.pumpAndSettle();
      await t.enterText(find.byKey(const Key('email')), email);
      if (find.byKey(const Key('password')).evaluate().isNotEmpty) {
        await t.enterText(find.byKey(const Key('password')), 'pw');
      }
      await t.tap(find.byKey(const Key('login')));
      await settle(t);
    }

    Future<void> done(WidgetTester t) async {
      await t.pumpWidget(const SizedBox());
      await t.pump(const Duration(seconds: 6));
    }

    testWidgets('production has no Customers tab', (t) async {
      await boot(t, 'production@x.in');
      expect(find.text('Customers'), findsNothing);
      expect(find.text('Register device'), findsOneWidget);
      await done(t);
    });

    testWidgets('a dealer executive edits like a dealer', (t) async {
      final staff = FakeStaffApi(delay: Duration.zero);
      await boot(t, 'dealer_executive@x.in', staff: staff);
      await tap(t, find.text('Anil Kumar'));
      expect(find.byKey(const Key('addSite')), findsOneWidget);
      expect(find.byKey(const Key('addUser')), findsOneWidget);
      await tap(t, find.text('Home – overhead tank'));
      expect(find.byIcon(Icons.lock_outline), findsNothing);
      for (final k in ['editSite', 'assignDevice', 'saveSettings']) {
        expect(find.byKey(Key(k)), findsOneWidget, reason: k);
      }
      expect(find.text('Receiver pump mode'), findsOneWidget);
      expect(find.byTooltip('Remove TX-10000001'), findsOneWidget);
      await tap(t, find.byTooltip('Replace TX-10000001'));
      await t.enterText(find.byKey(const Key('assignSerial')), 'SN-TX-9');
      await tap(t, find.byKey(const Key('dialogSave')));
      // The old unit's state is asked before the replace is sent.
      await tap(t, find.text('Cleared'));
      expect(
        staff.demoAccountSites.first.devices.map((d) => d.name),
        contains('SN-TX-9'),
      );
      await done(t);
    });

    testWidgets('a device that confirmed is recorded on the second try', (
      t,
    ) async {
      final staff = _SaveFailsOnce();
      await boot(t, 'dealer@x.in', staff: staff);
      await tap(t, find.text('Joseph Varghese'));
      await tap(t, find.text('New house'));
      await tap(t, find.byKey(const Key('assignDevice')));
      final serial = find.byKey(const Key('assignSerial'));
      final save = find.byKey(const Key('dialogSave'));
      await t.enterText(serial, 'FAR-1');
      await tap(t, save);
      expect(find.textContaining('not found nearby'), findsOneWidget);
      await t.enterText(serial, 'SN-TX-9');
      await tap(t, save);
      expect(find.textContaining('The device confirmed, but'), findsOneWidget);
      expect(find.text('Try again'), findsOneWidget);
      await tap(t, save);
      expect(find.text('Device mapped successfully.'), findsOneWidget);
      expect(serial, findsNothing);
      expect(find.textContaining('SN-TX-9'), findsOneWidget);
      await done(t);
    });

    testWidgets('a technician is told the apps do not support the role', (
      t,
    ) async {
      await boot(t, 'technician@x.in');
      expect(find.textContaining('cannot sign in to the AQUA'), findsOneWidget);
      expect(find.text('Customers'), findsNothing);
      await done(t);
    });

    testWidgets('untouched settings follow a re-fetch, edits are kept', (
      t,
    ) async {
      final staff = FakeStaffApi(delay: Duration.zero);
      await boot(t, 'dealer@x.in', staff: staff);
      await tap(t, find.text('Anil Kumar'));
      await tap(t, find.text('Home – overhead tank'));
      expect(find.text('30 min'), findsOneWidget);
      final c = ProviderScope.containerOf(
        t.element(find.byKey(const Key('saveSettings'))),
      );

      // Another dealer changes the run limit; this card was not touched.
      await t.runAsync(
        () => staff.saveSettings('S1', const SiteSettings(pumpMaxRunMin: 45)),
      );
      c.invalidate(customerProvider('C1'));
      await settle(t);
      expect(find.text('45 min'), findsOneWidget);
      expect(find.text('Saved'), findsOneWidget);

      // Unsaved edit here, then another re-fetch: the edit stays.
      await tap(t, find.text('50 %'));
      c.invalidate(customerProvider('C1'));
      await settle(t);
      expect(find.text('Save settings'), findsOneWidget);
      await done(t);
    });

    testWidgets('dealer alerts name the site and customer', (t) async {
      await boot(t, 'dealer@x.in');
      await tap(t, find.text('Alerts'));
      // FakeAquaApi raises BATTERY_LOW on S1, Anil Kumar's tank.
      expect(find.text('Home – overhead tank · Anil Kumar'), findsWidgets);
      await done(t);
    });

    testWidgets('search text stays in the box after an error and retry', (
      t,
    ) async {
      final staff = _FlakyStaffApi();
      await boot(t, 'dealer@x.in', staff: staff);
      await t.enterText(find.byKey(const Key('customerSearch')), 'kottayam');
      await t.pump();
      final c = ProviderScope.containerOf(
        t.element(find.byKey(const Key('customerSearch'))),
      );
      staff.fail = true;
      c.invalidate(customersProvider);
      // Riverpod retries a failing provider with backoff before the error
      // view shows.
      for (
        var i = 0;
        i < 120 && find.text('Try again').evaluate().isEmpty;
        i++
      ) {
        await t.pump(const Duration(seconds: 1));
      }
      // A failed refresh keeps the loaded list and search box; it shows a note.
      expect(find.text('Try again'), findsNothing);
      expect(find.textContaining('No connection'), findsOneWidget);
      expect(
        find.descendant(
          of: find.byKey(const Key('customerSearch')),
          matching: find.text('kottayam'),
        ),
        findsOneWidget,
      );
      staff.fail = false;
      c.invalidate(customersProvider);
      // The reload retries with backoff first; wait until the note clears.
      for (
        var i = 0;
        i < 120 && find.textContaining('No connection').evaluate().isNotEmpty;
        i++
      ) {
        await t.pump(const Duration(seconds: 1));
      }
      expect(find.textContaining('No connection'), findsNothing);
      expect(
        find.descendant(
          of: find.byKey(const Key('customerSearch')),
          matching: find.text('kottayam'),
        ),
        findsOneWidget,
      );
      await done(t);
    });

    testWidgets('dealer sets up a new customer site', (t) async {
      await boot(t, 'dealer@x.in');
      expect(find.text('My customers'), findsOneWidget);
      expect(find.text('Anil Kumar'), findsOneWidget);
      expect(find.text('Joseph Varghese'), findsOneWidget);

      await t.enterText(find.byKey(const Key('customerSearch')), 'kottayam');
      await t.pump();
      expect(find.text('Anil Kumar'), findsNothing);
      await tap(t, find.text('Joseph Varghese'));

      // Customer page: site needing devices, account holder.
      expect(find.text('Needs TX, RX'), findsOneWidget);
      expect(find.text('Account holder · joseph.v@example.in'), findsOneWidget);

      // Family member.
      await tap(t, find.byKey(const Key('addUser')));
      await t.enterText(find.byKey(const Key('userFirst')), 'Mary');
      await t.enterText(find.byKey(const Key('userEmail')), 'mary@example.in');
      await tap(t, find.byKey(const Key('dialogSave')));
      expect(find.text('Family member · mary@example.in'), findsOneWidget);

      // Site set-up.
      await tap(t, find.text('New house'));
      expect(
        find.text('Add Transmitter, Receiver to finish this site.'),
        findsOneWidget,
      );
      for (final (type, serial) in [
        ('Transmitter (TX)', 'SN-TX-77'),
        ('Gateway', 'SN-GW-77'),
        ('Receiver', 'SN-RX-77'),
      ]) {
        await tap(t, find.byKey(const Key('assignDevice')));
        await t.tap(find.byKey(const Key('assignType')));
        await t.pumpAndSettle();
        await t.tap(find.text(type).last);
        await t.pumpAndSettle();
        await t.enterText(find.byKey(const Key('assignSerial')), serial);
        await tap(t, find.byKey(const Key('dialogSave')));
        expect(
          find.text(serial, findRichText: true),
          findsNothing,
        ); // dialog closed
      }
      expect(find.textContaining('to finish this site'), findsNothing);

      // A second Receiver is refused.
      await tap(t, find.byKey(const Key('assignDevice')));
      await t.tap(find.byKey(const Key('assignType')));
      await t.pumpAndSettle();
      await t.tap(find.text('Receiver').last);
      await t.pumpAndSettle();
      await t.enterText(find.byKey(const Key('assignSerial')), 'SN-RX-78');
      await tap(t, find.byKey(const Key('dialogSave')));
      expect(
        find.text('This site already has a RX. Remove it first.'),
        findsOneWidget,
      );
      await tap(t, find.text('Cancel'));

      // Settings.
      expect(find.text('Saved'), findsOneWidget);
      await tap(t, find.text('50 %'));
      await tap(t, find.byKey(const Key('saveSettings')));
      expect(find.text('Settings saved for New house.'), findsOneWidget);
      expect(find.text('Saved'), findsOneWidget);

      // Receiver card and live tank are now available.
      final open = t.widget<OutlinedButton>(
        find.ancestor(
          of: find.text('Open live tank'),
          matching: find.byWidgetPredicate((w) => w is OutlinedButton),
        ),
      );
      expect(open.onPressed, isNotNull);
      expect(find.textContaining('Stand next to RX-'), findsOneWidget);
      await done(t);
    });
  });
}

/// Fails the customer list while [fail] is set (offline refresh).
class _FlakyStaffApi extends FakeStaffApi {
  bool fail = false;
  @override
  Future<List<Customer>> customers() async {
    if (fail) throw ApiError('No connection', status: 0);
    return super.customers();
  }
}

/// The first "mapped" message does not reach the server.
class _SaveFailsOnce extends FakeStaffApi {
  _SaveFailsOnce() : super(delay: Duration.zero);
  bool _failed = false;

  @override
  Future<SiteDevice> assignDevice(
    String siteId, {
    required String serialNumber,
    required String deviceType,
  }) {
    if (!_failed) {
      _failed = true;
      throw ApiError('No connection to the server.', offline: true);
    }
    return super.assignDevice(
      siteId,
      serialNumber: serialNumber,
      deviceType: deviceType,
    );
  }
}
