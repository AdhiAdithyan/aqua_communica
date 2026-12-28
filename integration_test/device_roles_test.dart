// On-device role matrix with demo data: every user type, in both apps.
// Real engine, real text input, real time; the demo auth and demo APIs, so no
// server is needed. Bluetooth is not exercised.
//
// Run: flutter test integration_test/device_roles_test.dart -d <device> --flavor customer
import 'package:aqua_communica/app.dart';
import 'package:aqua_communica/core/config.dart';
import 'package:aqua_communica/data/auth_repository.dart';
import 'package:aqua_communica/data/fake_aqua_api.dart';
import 'package:aqua_communica/data/providers.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:integration_test/integration_test.dart';

import '../test/licensed.dart';

const _staffOnly =
    'This account is for AQUA staff. Please use the AQUA Staff app.';
const _customerOnly =
    'This is a customer account. Please use the AQUA COMMUNICA app.';
const _noAccess =
    'This account cannot sign in to the AQUA apps. Please contact AQUA support.';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  /// Lets the demo calls (250–300 ms) finish in real time.
  Future<void> settle(WidgetTester t, [int seconds = 2]) async {
    for (var i = 0; i < seconds * 4; i++) {
      await t.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 250)),
      );
      await t.pump(const Duration(milliseconds: 50));
    }
  }

  Future<void> boot(WidgetTester t, AppFlavor flavor) async {
    await t.pumpWidget(
      ProviderScope(
        overrides: [
          flavorProvider.overrideWithValue(flavor),
          ...licensed,
          authRepositoryProvider.overrideWithValue(FakeAuthRepository()),
          aquaApiProvider.overrideWithValue(FakeAquaApi(clock: DateTime.now)),
        ],
        child: const AquaApp(),
      ),
    );
    await settle(t);
  }

  Future<void> tapText(WidgetTester t, String text) async {
    await t.tap(find.text(text).last);
    await settle(t);
  }

  /// Email + password; the OTP step follows only for customer accounts.
  Future<void> login(WidgetTester t, String email) async {
    await t.enterText(find.byKey(const Key('email')), email);
    if (find.byKey(const Key('password')).evaluate().isNotEmpty) {
      await t.enterText(find.byKey(const Key('password')), 'pw');
    }
    await t.tap(find.byKey(const Key('login')));
    await settle(t);
  }

  Future<void> otp(WidgetTester t) async {
    expect(find.byKey(const Key('otp')), findsOneWidget);
    await t.enterText(find.byKey(const Key('otp')), '1234');
    await settle(t);
  }

  group('customer app', () {
    testWidgets('customer: OTP, then tanks, home, alerts, account', (t) async {
      await boot(t, AppFlavor.customer);
      await login(t, 'customer@x.in');
      await otp(t);
      for (final tab in ['Tanks', 'Home', 'Alerts', 'Account']) {
        expect(find.text(tab), findsWidgets, reason: 'tab $tab');
      }
      expect(find.text('Home – overhead tank'), findsOneWidget);
      expect(find.text('Register device'), findsNothing);
      await tapText(t, 'Account');
      expect(t.takeException(), isNull);
    });

    testWidgets(
      'family member (child_user): OTP, then tanks as a family member',
      (t) async {
        await boot(t, AppFlavor.customer);
        await login(t, 'family@x.in');
        await otp(t);
        // A family member sees the Home tab only: no Tanks, no Account tab.
        expect(find.text('My home'), findsOneWidget);
        expect(find.text('Tanks'), findsNothing);
        expect(find.text('Account'), findsNothing);
      },
    );

    for (final email in [
      'production@x.in',
      'dealer@x.in',
      'executive@x.in',
      'dealer_executive@x.in',
    ]) {
      testWidgets('$email is turned away to the staff app', (t) async {
        await boot(t, AppFlavor.customer);
        await login(t, email);
        expect(find.byKey(const Key('otp')), findsNothing);
        expect(find.text(_staffOnly), findsOneWidget);
        expect(find.text('Tanks'), findsNothing);
      });
    }

    testWidgets('superadmin: no access, no OTP step', (t) async {
      await boot(t, AppFlavor.customer);
      await login(t, 'superadmin@x.in');
      expect(find.byKey(const Key('otp')), findsNothing);
      expect(find.text(_noAccess), findsOneWidget);
    });

    testWidgets('technician: no access, no customer data', (t) async {
      await boot(t, AppFlavor.customer);
      await login(t, 'technician@x.in');
      expect(find.byKey(const Key('otp')), findsNothing);
      expect(find.text('Home – overhead tank'), findsNothing);
      expect(find.text('Tanks'), findsNothing);
    });
  });

  group('staff app', () {
    testWidgets('production: register device tab, no tanks', (t) async {
      await boot(t, AppFlavor.staff);
      await login(t, 'production@x.in');
      expect(find.text('Register device'), findsOneWidget);
      expect(find.text('Tanks'), findsNothing);
      expect(find.text('Customers'), findsNothing);
    });

    for (final email in [
      'dealer@x.in',
      'executive@x.in',
      'dealer_executive@x.in',
    ]) {
      testWidgets('$email: customers tab, no tanks', (t) async {
        await boot(t, AppFlavor.staff);
        await login(t, email);
        expect(find.text('Customers'), findsWidgets);
        expect(find.text('Tanks'), findsNothing);
        expect(find.text('Register device'), findsNothing);
        expect(t.takeException(), isNull);
      });
    }

    for (final email in ['customer@x.in', 'family@x.in']) {
      testWidgets('$email is turned away to the customer app', (t) async {
        await boot(t, AppFlavor.staff);
        await login(t, email);
        expect(find.text(_customerOnly), findsOneWidget);
        expect(find.text('My tanks'), findsNothing);
      });
    }

    testWidgets('superadmin: no access', (t) async {
      await boot(t, AppFlavor.staff);
      await login(t, 'superadmin@x.in');
      expect(find.text(_noAccess), findsOneWidget);
    });

    testWidgets('technician: no access, no staff data', (t) async {
      await boot(t, AppFlavor.staff);
      await login(t, 'technician@x.in');
      expect(find.text('Customers'), findsNothing);
      expect(find.text('Register device'), findsNothing);
    });
  });
}
