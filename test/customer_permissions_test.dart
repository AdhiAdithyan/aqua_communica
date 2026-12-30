import 'package:aqua_communica/app.dart';
import 'package:aqua_communica/ble/device_mapping.dart';
import 'package:aqua_communica/core/api_error.dart';
import 'package:aqua_communica/core/config.dart';
import 'package:aqua_communica/data/auth_repository.dart';
import 'package:aqua_communica/data/license.dart';
import 'package:aqua_communica/data/customers.dart';
import 'package:aqua_communica/data/fake_aqua_api.dart';
import 'package:aqua_communica/data/models.dart';
import 'package:aqua_communica/data/providers.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

/// Demo account data that can lose its connection.
class FlakyStaffApi extends FakeStaffApi {
  bool down = false;

  @override
  Future<Customer> customer(String id) => down
      ? throw ApiError('No connection to the server.', offline: true)
      : super.customer(id);
}

/// The first request and the first right code get no answer.
class FlakyTransferApi extends FakeStaffApi {
  final keys = <String>[], confirmKeys = <String>[];

  @override
  Future<void> confirmTransfer(
    String customerId,
    int transferId,
    String code, {
    required String idempotencyKey,
  }) async {
    await super.confirmTransfer(
      customerId,
      transferId,
      code,
      idempotencyKey: idempotencyKey,
    );
    confirmKeys.add(idempotencyKey);
    // The transfer is done, but its answer is lost.
    if (confirmKeys.length == 1) {
      throw ApiError('No connection to the server.', offline: true);
    }
  }

  @override
  Future<TransferRequest> requestTransfer(
    String customerId,
    CustomerRegistration owner, {
    required String idempotencyKey,
  }) {
    keys.add(idempotencyKey);
    if (keys.length == 1) {
      throw ApiError('No connection to the server.', offline: true);
    }
    return super.requestTransfer(
      customerId,
      owner,
      idempotencyKey: idempotencyKey,
    );
  }
}

void main() {
  test('who may do what', () {
    expect(
      [
        for (final r in UserRole.values)
          if (r.canTransferOwnership) r,
      ],
      [UserRole.parentUser],
    );
    // Production registers devices; nobody else does.
    expect(
      [
        for (final r in UserRole.values)
          if (r.canRegisterDevices) r,
      ],
      [UserRole.production],
    );
    // Staff and the account holder edit sites, devices, settings, family.
    for (final r in [
      UserRole.dealer,
      UserRole.executive,
      UserRole.dealerExecutive,
      UserRole.parentUser,
    ]) {
      expect(r.canEditSites, isTrue, reason: '$r');
      expect(r.canManageFamily, isTrue, reason: '$r');
    }
    // A family member only views.
    expect(UserRole.childUser.canEditSites, isFalse);
    expect(UserRole.childUser.canManageFamily, isFalse);
    expect(UserRole.production.canEditSites, isFalse);
    expect(UserRole.childUser.isCustomer, isTrue);
    // Pumps: staff and customers (family too); production only registers.
    expect(
      [
        for (final r in UserRole.values)
          if (r.canControlPumps) r,
      ],
      [
        UserRole.executive,
        UserRole.dealer,
        UserRole.dealerExecutive,
        UserRole.parentUser,
        UserRole.childUser,
      ],
    );
    expect(UserRole.dealer.isCustomer, isFalse);
  });

  test('server roles: names, saved session, which app', () {
    for (final (name, role) in [
      ('dealer_executive', UserRole.dealerExecutive),
      ('technician', UserRole.technician),
    ]) {
      final u = AppUser.fromJson({'id': 1, 'email': 'a@b.in', 'role': name});
      expect(u.role, role);
      expect(AppUser.fromJson(u.toJson()).role, role);
    }
    expect(AppFlavor.staff.allows(UserRole.dealerExecutive), isTrue);
    expect(AppFlavor.customer.allows(UserRole.dealerExecutive), isFalse);
    for (final f in AppFlavor.values) {
      expect(f.allows(UserRole.technician), isFalse);
    }
  });

  group('Customer Home tab', () {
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
      FakeStaffApi? staffApi,
    }) async {
      t.view.physicalSize = const Size(1080, 3000);
      t.view.devicePixelRatio = 3;
      addTearDown(t.view.reset);
      final staff = staffApi ?? FakeStaffApi();
      await t.pumpWidget(
        ProviderScope(
          retry: noRetry, // as in main.dart
          overrides: [
            flavorProvider.overrideWithValue(AppFlavor.customer),
            // The footer's device ID would wait on platform timers in tests.
            licenseDeviceIdProvider.overrideWith(
              (ref) async => 'TEST-DEVICE-ID',
            ),
            authRepositoryProvider.overrideWithValue(FakeAuthRepository()),
            deviceLinkProvider.overrideWithValue(
              const DummyDeviceLink(delay: Duration.zero),
            ),
            aquaApiProvider.overrideWithValue(FakeAquaApi(staff: staff)),
            staffApiProvider.overrideWithValue(staff),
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
      await t.enterText(find.byKey(const Key('otp')), '1234');
      await settle(t);
      // A family member has no tab bar: Home is the only page.
      final home = find.text('Home');
      if (home.evaluate().isNotEmpty) await tap(t, home);
    }

    Future<void> done(WidgetTester t) async {
      await t.pumpWidget(const SizedBox());
      await t.pump(const Duration(seconds: 6));
    }

    testWidgets('the account holder manages sites, devices and family', (
      t,
    ) async {
      await boot(t, 'customer@x.in');
      expect(find.text('My home'), findsOneWidget);
      expect(find.byKey(const Key('addSite')), findsOneWidget);
      expect(find.byKey(const Key('addUser')), findsOneWidget);
      expect(find.byTooltip('Remove Devi Kumar'), findsOneWidget);

      // Adds a family member.
      await tap(t, find.byKey(const Key('addUser')));
      await t.enterText(find.byKey(const Key('userFirst')), 'Mary');
      await t.enterText(find.byKey(const Key('userEmail')), 'mary@example.in');
      await tap(t, find.byKey(const Key('dialogSave')));
      expect(find.text('Family member · mary@example.in'), findsOneWidget);

      // Site page: devices and settings can be changed.
      await tap(t, find.text('Home – overhead tank'));
      expect(find.byKey(const Key('editSite')), findsOneWidget);
      expect(find.byKey(const Key('assignDevice')), findsOneWidget);
      expect(find.byKey(const Key('saveSettings')), findsOneWidget);
      expect(find.byKey(const Key('findReceiver')), findsOneWidget);
      expect(find.byIcon(Icons.link_off), findsWidgets);
      await done(t);
    });

    testWidgets('adds a second tank at a location, then edits it', (t) async {
      final staff = FakeStaffApi();
      await boot(t, 'customer@x.in', staffApi: staff);
      expect(find.text('Thrissur · 1 tank'), findsOneWidget);

      await tap(t, find.byKey(const Key('addTank-Thrissur')));
      await t.enterText(find.byKey(const Key('siteName')), 'Garden sump');
      // All but the height are required.
      await tap(t, find.byKey(const Key('dialogSave')));
      expect(find.text('Choose the tank type.'), findsOneWidget);
      expect(find.text('Enter the capacity.'), findsOneWidget);
      expect(find.text('Choose the number of sensors.'), findsOneWidget);
      await tap(t, find.byKey(const Key('tankType')));
      await tap(t, find.text('Underground tank / sump').last);
      await t.enterText(find.byKey(const Key('tankHeight')), '5');
      await t.enterText(find.byKey(const Key('tankCapacity')), '5000');
      await tap(t, find.byKey(const Key('tankSensors')));
      await tap(t, find.text('4').last);

      // Out of range: not sent.
      await tap(t, find.byKey(const Key('dialogSave')));
      expect(find.text('Tank height must be 10–3000 cm.'), findsOneWidget);
      await t.enterText(find.byKey(const Key('tankHeight')), '180');
      await tap(t, find.byKey(const Key('dialogSave')));
      expect(find.text('Thrissur · 2 tanks'), findsOneWidget);

      await tap(t, find.text('Garden sump'));
      expect(
        find.text(
          'Underground tank / sump · 180 cm high · 5000 litres · 4 sensors',
        ),
        findsOneWidget,
      );

      // Edit keeps the other values and can clear an optional one.
      await tap(t, find.byKey(const Key('editSite')));
      await t.enterText(find.byKey(const Key('tankCapacity')), '');
      await tap(t, find.byKey(const Key('dialogSave')));
      expect(find.text('Enter the capacity.'), findsOneWidget);
      await t.enterText(find.byKey(const Key('tankCapacity')), '5000');
      await t.enterText(find.byKey(const Key('tankHeight')), '');
      await tap(t, find.byKey(const Key('dialogSave')));
      expect(
        find.text('Underground tank / sump · 5000 litres · 4 sensors'),
        findsOneWidget,
      );

      // Changing devices and settings keeps the tank details.
      final id = staff.demoAccountSites.last.siteId;
      final d = await t.runAsync(
        () => staff.assignDevice(
          id,
          serialNumber: 'SN1',
          deviceType: 'transmitter',
        ),
      );
      await t.runAsync(() => staff.saveSettings(id, const SiteSettings()));
      await t.runAsync(() => staff.removeDevice(id, d!.uid));
      expect(staff.demoAccountSites.last.tank.capacityL, 5000);
      await done(t);
    });

    testWidgets('a second tank uses the first tank\'s Gateway', (t) async {
      final staff = FakeStaffApi(delay: Duration.zero);
      await t.runAsync(
        () => staff.addSite('C1', name: 'Garden sump', location: 'Thrissur'),
      );
      await boot(t, 'customer@x.in', staffApi: staff);
      await tap(t, find.text('Garden sump'));
      await tap(t, find.byKey(const Key('shareDevice')));
      // Only the Gateway is offered, not the first tank's TX or RX.
      expect(find.byKey(const Key('share-40000001')), findsOneWidget);
      expect(find.byKey(const Key('share-10000001')), findsNothing);
      expect(find.byKey(const Key('share-50000001')), findsNothing);
      await tap(t, find.byKey(const Key('share-40000001')));
      expect(
        find.text('Gateway · Shared with Home – overhead tank'),
        findsOneWidget,
      );
      expect(find.byKey(const Key('shareDevice')), findsNothing);

      // Replacing it changes both tanks, once the new one is available.
      await tap(t, find.byTooltip('Replace GW-40000001'));
      expect(
        find.textContaining('It also changes on Home – overhead tank.'),
        findsOneWidget,
      );
      expect(find.byKey(const Key('assignType')), findsNothing);
      await t.enterText(find.byKey(const Key('assignSerial')), 'USED-1');
      await tap(t, find.byKey(const Key('dialogSave')));
      await tap(t, find.text('Cleared'));
      expect(
        find.text('This device is already assigned to another site.'),
        findsOneWidget,
      );
      expect(staff.demoAccountSites.last.devices.single.uid, '40000001');
      await t.enterText(find.byKey(const Key('assignSerial')), 'SN-GW-9');
      await tap(t, find.byKey(const Key('dialogSave')));
      await tap(t, find.text('Cleared'));
      final gw = staff.demoAccountSites.last.devices.single;
      expect((gw.cls, gw.name), ('GW', 'SN-GW-9'));
      final first = staff.demoAccountSites.first.devices;
      expect(first.length, 3);
      expect(first.where((d) => d.cls == 'GW').single.uid, gw.uid);

      // Removing it here leaves it on the first tank.
      await tap(t, find.byTooltip('Remove GW-${gw.uid}'));
      expect(
        find.textContaining('It stays on Home – overhead tank.'),
        findsOneWidget,
      );
      await tap(t, find.widgetWithText(FilledButton, 'Remove'));
      expect(staff.demoAccountSites.last.devices, isEmpty);
      expect(
        staff.demoAccountSites.first.devices.map((d) => d.cls),
        contains('GW'),
      );
      await done(t);
    });

    testWidgets('a family member only views', (t) async {
      await boot(t, 'family@x.in');
      expect(find.text('My home'), findsOneWidget);
      expect(find.textContaining('Only the account holder'), findsOneWidget);
      expect(find.byKey(const Key('addSite')), findsNothing);
      expect(find.byKey(const Key('addUser')), findsNothing);
      expect(find.byIcon(Icons.person_remove_outlined), findsNothing);

      await tap(t, find.text('Home – overhead tank'));
      expect(find.byKey(const Key('editSite')), findsNothing);
      expect(find.byKey(const Key('assignDevice')), findsNothing);
      expect(find.byIcon(Icons.link_off), findsNothing);
      expect(find.byKey(const Key('saveSettings')), findsNothing);
      expect(find.byKey(const Key('findReceiver')), findsNothing);
      final slider = t.widget<Slider>(find.byKey(const Key('runLimit')));
      expect(slider.onChanged, isNull);
      // The tank itself still opens.
      expect(find.byKey(const Key('openTank')), findsOneWidget);
      await done(t);
    });

    testWidgets('Other asks for the tank type in own words', (t) async {
      final staff = FakeStaffApi();
      await boot(t, 'customer@x.in', staffApi: staff);
      final own = find.byKey(const Key('tankTypeName'));
      Future<void> choose(String type) async {
        await tap(t, find.byKey(const Key('tankType')));
        await tap(t, find.text(type).last);
      }

      await tap(t, find.byKey(const Key('addSite')));
      await t.enterText(find.byKey(const Key('siteName')), 'Roof');
      await tap(t, find.byKey(const Key('dialogSave')));
      expect(find.text('Choose the tank type.'), findsOneWidget);
      expect(own, findsNothing);
      await choose('Other');
      expect(find.text('Choose the tank type.'), findsNothing);
      await t.enterText(find.byKey(const Key('tankCapacity')), '500');
      await tap(t, find.byKey(const Key('tankSensors')));
      await tap(t, find.text('2').last);
      await t.enterText(own, '  ');
      await tap(t, find.byKey(const Key('dialogSave')));
      expect(find.text('Enter the tank type.'), findsOneWidget);
      await t.enterText(own, ' Fibre tank ');
      await tap(t, find.byKey(const Key('dialogSave')));
      const line = 'Fibre tank · 500 litres · 2 sensors';
      expect(find.text(line), findsOneWidget);

      // Edit starts with the words; a listed type drops them.
      await tap(t, find.text('Roof'));
      await tap(t, find.byKey(const Key('editSite')));
      expect(t.widget<TextFormField>(own).controller!.text, 'Fibre tank');
      await choose('Overhead tank');
      expect(own, findsNothing);
      await tap(t, find.byKey(const Key('dialogSave')));
      final tank = staff.demoAccountSites.last.tank;
      expect((tank.type, tank.typeName), ('overhead', null));
      await done(t);
    });

    testWidgets('the account holder transfers ownership', (t) async {
      final staff = FlakyTransferApi();
      await boot(t, 'customer@x.in', staffApi: staff);
      await tap(t, find.byKey(const Key('transferOwnership')));
      expect(find.byKey(const Key('reg-password')), findsNothing);
      for (final e in const {
        'first_name': 'Ravi',
        'last_name': 'Menon',
        'email': 'customer@x.in',
        'phone_number': '9847022222',
        'address': '2 Lake Road',
        'district': 'Kochi',
        'state': 'Kerala',
        'pincode': '682001',
      }.entries) {
        await t.enterText(find.byKey(Key('reg-${e.key}')), e.value);
      }
      final send = find.byKey(const Key('register'));
      await tap(t, send);
      expect(find.textContaining('not your own'), findsOneWidget);
      final email = find.byKey(const Key('reg-email'));
      await t.enterText(email, 'ravi@x.in');

      // Cancel sends nothing.
      await tap(t, send);
      expect(find.textContaining('You cannot undo this'), findsOneWidget);
      await tap(t, find.text('Cancel'));
      expect(staff.keys, isEmpty);

      // No answer: sending the same details again reuses the key.
      for (var i = 0; i < 2; i++) {
        await tap(t, send);
        await tap(t, find.byKey(const Key('confirmTransfer')));
      }
      expect(staff.keys, hasLength(2));
      expect(staff.keys.toSet(), hasLength(1));

      // Nothing moves without the code.
      final code = find.byKey(const Key('transferCode'));
      final confirm = find.byKey(const Key('confirmTransferCode'));
      expect(find.textContaining('6-digit code was sent'), findsOneWidget);
      await tap(t, confirm);
      expect(find.textContaining('Enter the 6-digit code'), findsOneWidget);
      await t.enterText(code, '000000');
      await tap(t, confirm);
      expect(find.text('The code is not correct.'), findsOneWidget);
      expect(staff.confirmKeys, isEmpty);

      // A lost answer: the same code with the same key finishes it.
      await t.enterText(code, FakeStaffApi.demoTransferCode);
      await tap(t, confirm);
      expect(find.text('Ownership transferred'), findsNothing);
      await tap(t, confirm);
      expect(staff.confirmKeys, hasLength(2));
      expect(staff.confirmKeys.toSet(), hasLength(1));
      expect(find.text('Ownership transferred'), findsOneWidget);
      await tap(t, find.text('OK'));
      expect(find.text('0 sites'), findsOneWidget);
      expect(find.byKey(const Key('transferOwnership')), findsNothing);
      await done(t);
    });

    testWidgets('a family member cannot transfer ownership', (t) async {
      await boot(t, 'family@x.in');
      expect(find.text('App users'), findsOneWidget);
      expect(find.byKey(const Key('transferOwnership')), findsNothing);
      await done(t);
    });

    testWidgets('both tank lists show the tank details that are set', (
      t,
    ) async {
      final staff = FakeStaffApi();
      await t.runAsync(
        () => staff.addSite(
          'C1',
          name: 'Roof',
          tank: const TankInfo(type: 'other', capacityL: 500),
        ),
      );
      await boot(t, 'customer@x.in', staffApi: staff);
      const full = 'Overhead tank · 150 cm high · 1000 litres · 4 sensors';
      expect(find.text(full), findsOneWidget);
      expect(find.text('Other · 500 litres'), findsOneWidget);
      await tap(t, find.text('Tanks'));
      expect(find.text('My tanks'), findsOneWidget);
      expect(find.text(full), findsOneWidget);
      expect(find.text('Other · 500 litres'), findsOneWidget);
      await done(t);
    });

    testWidgets('a failed refresh keeps the account shown', (t) async {
      final staff = FlakyStaffApi();
      await boot(t, 'customer@x.in', staffApi: staff);
      expect(find.text('Devi Kumar'), findsOneWidget);

      staff.down = true;
      final c = ProviderScope.containerOf(t.element(find.byType(AquaApp)));
      c.invalidate(myAccountProvider);
      c.invalidate(customerProvider(FakeStaffApi.demoAccountId));
      await settle(t);
      expect(find.text('Devi Kumar'), findsOneWidget);
      expect(find.textContaining('No connection.'), findsOneWidget);
      expect(find.text('Try again'), findsNothing);
      await done(t);
    });
  });
}
