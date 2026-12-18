import 'dart:io';

import 'package:aqua_communica/app.dart';
import 'package:aqua_communica/core/config.dart';
import 'package:aqua_communica/data/auth_repository.dart';
import 'package:aqua_communica/data/license.dart';
import 'package:aqua_communica/data/providers.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sil_license/sil_license.dart';

class _Gateway implements LicenseGateway {
  _Gateway(this.answer);
  LicenseValidationResult answer;
  CustomerRegistrationForm? form;
  final asked = <int>[];

  @override
  Future<LicenseValidationResult> validate(int id) async {
    asked.add(id);
    return answer;
  }

  @override
  Future<CustomerRegistrationResult> register(
    CustomerRegistrationForm f,
  ) async {
    form = f;
    return const CustomerRegistrationResult(success: true, customerId: 77);
  }
}

LicenseValidationResult _ok(String? to) => LicenseValidationResult(
  valid: true,
  authStatus: 'approve',
  deviceStatus: 1,
  licenseActiveTo: to,
);
const _offline = LicenseValidationResult(valid: false, message: 'Offline');
const _rejected = LicenseValidationResult(
  valid: false,
  authStatus: 'reject',
  message: 'Not approved',
);

LicenseInfo _info(String to) =>
    LicenseInfo(customerId: 1234, licenseActiveTo: to);

void main() {
  var now = DateTime(2026, 12, 16, 23);
  var autoTime = true;
  setUp(() {
    now = DateTime(2026, 12, 16, 23);
    autoTime = true;
  });

  ProviderContainer make(_Gateway g, MemoryLicenseStore store) {
    final c = ProviderContainer(
      overrides: [
        flavorProvider.overrideWithValue(AppFlavor.staff),
        licenseDeviceIdProvider.overrideWith((ref) async => 'TEST-DEVICE-ID'),
        licenseGatewayProvider.overrideWithValue(g),
        licenseStoreProvider.overrideWithValue(store),
        licenseClockProvider.overrideWithValue(() => now),
        autoTimeProvider.overrideWithValue(() async => autoTime),
      ],
    );
    addTearDown(c.dispose);
    return c;
  }

  Future<LicenseState> check(ProviderContainer c) async {
    await c.read(licenseProvider.notifier).check();
    return c.read(licenseProvider);
  }

  test('the last day is valid, without asking the server', () async {
    final g = _Gateway(_offline);
    final s = await check(
      make(g, MemoryLicenseStore(_info('2026-12-16 00:00:00'))),
    );
    expect((s as LicenseValid).daysLeft, 0);
    expect(g.asked, isEmpty);
  });

  test('a new day ends the license; a renewal reopens the app', () async {
    final g = _Gateway(_offline);
    final c = make(g, MemoryLicenseStore(_info('2026-12-16')));
    expect(await check(c), isA<LicenseValid>());
    now = DateTime(2026, 12, 17, 0, 1);
    final s = await check(c) as LicenseRequired;
    expect(s.customerId, 1234);
    expect(s.message, contains('expired'));
    g.answer = _ok('2027-12-16');
    expect(await check(c), isA<LicenseValid>());
  });

  test('a clock set by hand blocks until it is automatic again', () async {
    autoTime = false;
    final c = make(_Gateway(_offline), MemoryLicenseStore(_info('2027-01-01')));
    expect(
      (await check(c) as LicenseRequired).message,
      contains('automatic date'),
    );
    autoTime = true;
    expect(await check(c), isA<LicenseValid>());
  });

  test('a valid answer without an expiry date does not unlock', () async {
    final c = make(_Gateway(_ok(null)), MemoryLicenseStore());
    await check(c);
    final problem = await c.read(licenseProvider.notifier).activate(5);
    expect(problem, contains('expiry date'));
    expect(c.read(licenseProvider), isA<LicenseRequired>());
  });

  test('refresh: no connection keeps the license, a refusal ends it', () async {
    final g = _Gateway(_offline);
    final store = MemoryLicenseStore(_info('2027-12-16'));
    final c = make(g, store);
    await check(c);
    final n = c.read(licenseProvider.notifier);
    expect(await n.refresh(), 'Offline');
    expect(c.read(licenseProvider), isA<LicenseValid>());
    g.answer = _rejected;
    await n.refresh();
    expect(
      (c.read(licenseProvider) as LicenseRequired).message,
      'Not approved',
    );
    expect(await store.license, isNull);
    expect(await store.customerId, 1234);
  });

  test('the version sent to the license server is the app version', () {
    expect(
      File('pubspec.yaml').readAsStringSync(),
      contains('\nversion: ${AppConfig.appVersion}+'),
    );
  });

  Future<void> boot(WidgetTester t, AppFlavor flavor, _Gateway g) async {
    t.view.physicalSize = const Size(1080, 6000);
    t.view.devicePixelRatio = 3;
    addTearDown(t.view.reset);
    await t.pumpWidget(
      ProviderScope(
        overrides: [
          flavorProvider.overrideWithValue(flavor),
          licenseDeviceIdProvider.overrideWith((ref) async => 'TEST-DEVICE-ID'),
          authRepositoryProvider.overrideWithValue(FakeAuthRepository()),
          licenseGatewayProvider.overrideWithValue(g),
          licenseStoreProvider.overrideWithValue(MemoryLicenseStore()),
          autoTimeProvider.overrideWithValue(() async => true),
        ],
        child: const AquaApp(),
      ),
    );
    await t.pumpAndSettle();
  }

  testWidgets('the customer app never asks for a license', (t) async {
    final g = _Gateway(_offline);
    await boot(t, AppFlavor.customer, g);
    expect(find.byKey(const Key('email')), findsOneWidget);
    expect(find.byKey(const Key('license-id')), findsNothing);
    expect(g.asked, isEmpty);
  });

  testWidgets('staff: license first, then sign-in', (t) async {
    final g = _Gateway(_rejected);
    await boot(t, AppFlavor.staff, g);
    expect(find.byKey(const Key('email')), findsNothing);

    await t.tap(find.text('Validate license'));
    await t.pumpAndSettle();
    expect(find.textContaining('1 to 9 digits'), findsOneWidget);
    expect(g.asked, isEmpty);

    await t.enterText(find.byKey(const Key('license-id')), '1234');
    await t.tap(find.text('Validate license'));
    await t.pumpAndSettle();
    expect(find.text('Not approved'), findsOneWidget);

    g.answer = _ok('2099-12-31');
    await t.tap(find.text('Validate license'));
    await t.pumpAndSettle();
    expect(g.asked, [1234, 1234]);
    expect(find.byKey(const Key('email')), findsOneWidget);
  });

  testWidgets('staff: registering a company fills in its Customer ID', (
    t,
  ) async {
    final g = _Gateway(_rejected);
    await boot(t, AppFlavor.staff, g);
    await t.enterText(find.byKey(const Key('license-id')), '55');
    await t.tap(find.widgetWithText(Tab, 'Register'));
    await t.pumpAndSettle();
    await t.tap(find.widgetWithText(FilledButton, 'Register'));
    await t.pumpAndSettle();
    expect(find.text('This field is required.'), findsNWidgets(10));
    expect(g.form, isNull);

    for (final e in {
      'name': 'Test Dealer',
      'person': 'Test Person',
      'contact': '9000000000',
      'email': 'a@example.com',
      'phone': '9000000001',
      'gst': '32abcde1234f1z5',
      'address1': 'Test street 1',
      'city': 'Kochi',
      'state': 'Kerala',
      'zip': '682001',
    }.entries) {
      await t.enterText(find.byKey(Key('lic-${e.key}')), e.value);
    }
    // Switching tabs keeps what was typed on both.
    await t.tap(find.widgetWithText(Tab, 'Customer ID'));
    await t.pumpAndSettle();
    expect(find.text('55'), findsOneWidget);
    await t.tap(find.widgetWithText(Tab, 'Register'));
    await t.pumpAndSettle();
    expect(find.text('Test Dealer'), findsOneWidget);

    await t.tap(find.widgetWithText(FilledButton, 'Register'));
    await t.pumpAndSettle();
    expect(g.form!.gstNumber, '32ABCDE1234F1Z5');
    expect(g.asked, [77]); // validated at once; not approved yet
    expect(find.textContaining('Your Customer ID is 77'), findsOneWidget);
    expect(find.text('Not approved'), findsOneWidget);

    // The form is gone, so the company is not registered twice.
    await t.tap(find.widgetWithText(Tab, 'Register'));
    await t.pumpAndSettle();
    expect(find.widgetWithText(FilledButton, 'Register'), findsNothing);
  });
}
