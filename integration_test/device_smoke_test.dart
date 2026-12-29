// On-device smoke test: runs on a real Android (or iOS) device or emulator,
// with the real engine, real text input and real time. Network calls use the
// demo APIs (FakeAuthRepository + FakeAquaApi), so no server is needed.
//
// Run: flutter test integration_test/device_smoke_test.dart -d <device> --flavor customer
// Bluetooth is not exercised: an emulator has no Bluetooth radio.
import 'package:aqua_communica/app.dart';
import 'package:aqua_communica/core/config.dart';
import 'package:aqua_communica/data/auth_repository.dart';
import 'package:aqua_communica/data/fake_aqua_api.dart';
import 'package:aqua_communica/data/providers.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';

import '../test/licensed.dart';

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

  Future<void> tapKey(WidgetTester t, Key key) async {
    await t.tap(find.byKey(key));
    await settle(t);
  }

  Future<void> login(WidgetTester t, String email) async {
    await t.enterText(find.byKey(const Key('email')), email);
    if (find.byKey(const Key('password')).evaluate().isNotEmpty) {
      await t.enterText(find.byKey(const Key('password')), 'pw');
    }
    await t.tap(find.byKey(const Key('login')));
    await settle(t);
  }

  testWidgets('customer: sign in with OTP, every tab opens', (t) async {
    await boot(t, AppFlavor.customer);
    // Customers sign in with the emailed code only: no password field.
    expect(find.byKey(const Key('password')), findsNothing);
    await login(t, 'customer@x.in');
    expect(find.byKey(const Key('otp')), findsOneWidget);
    await t.enterText(find.byKey(const Key('otp')), '1234');
    await settle(t);

    for (final tab in ['Tanks', 'Home', 'Alerts', 'Account']) {
      expect(find.text(tab), findsWidgets, reason: 'tab $tab');
    }
    await tapText(t, 'Home');
    expect(t.takeException(), isNull);
    await tapText(t, 'Alerts');
    expect(t.takeException(), isNull);
    await tapText(t, 'Account');
    expect(t.takeException(), isNull);
    await tapText(t, 'Tanks');
    expect(t.takeException(), isNull);
  });

  testWidgets('customer: wrong email format is refused on the device', (
    t,
  ) async {
    await boot(t, AppFlavor.customer);
    await t.tap(find.byKey(const Key('login')));
    await settle(t, 1);
    expect(find.text('Enter a valid email address.'), findsOneWidget);
  });

  testWidgets('production: Register tab and Give Life screen', (t) async {
    await boot(t, AppFlavor.staff);
    await login(t, 'production@x.in');
    expect(find.text('Register device'), findsOneWidget);
    expect(find.text('Tanks'), findsNothing);
    await tapKey(t, const Key('giveLife'));
    expect(find.text('1. Device type'), findsOneWidget);
    expect(find.text('Gateway'), findsOneWidget);
    expect(t.takeException(), isNull);
  });

  testWidgets('dealer: Customers tab lists allocated customers', (t) async {
    await boot(t, AppFlavor.staff);
    await login(t, 'dealer@x.in');
    expect(find.text('Customers'), findsWidgets);
    expect(find.text('Tanks'), findsNothing);
    expect(t.takeException(), isNull);
  });
  testWidgets('customer: tank levels, alert acknowledge, logout', (t) async {
    await boot(t, AppFlavor.customer);
    await login(t, 'customer@x.in');
    await t.enterText(find.byKey(const Key('otp')), '1234');
    await settle(t);

    // Footer: device ID and version under the tabs (both apps).
    final footer = find.textContaining('Device ID').evaluate();
    expect(footer, hasLength(1));
    expect(find.text('Home – overhead tank'), findsOneWidget);
    expect(find.text('Farm sump'), findsOneWidget);
    expect(find.text('50 %'), findsOneWidget);

    await tapText(t, 'Alerts');
    expect(find.text('Ack'), findsWidgets);
    await t.tap(find.text('Ack').first);
    await settle(t);
    await t.enterText(find.byType(TextField).last, 'Gateway power checked');
    await tapText(t, 'Acknowledge');
    expect(
      find.textContaining('acknowledged: Gateway power checked'),
      findsOneWidget,
    );
    expect(t.takeException(), isNull);

    await tapText(t, 'Account');
    // The demo notice on Account shows only with USE_FAKE_DATA=true.
    if (AppConfig.useFakeData) {
      expect(find.text('Demo data'), findsOneWidget);
    }
    await tapText(t, 'Log out');
    await tapText(t, 'Log out'); // dialog button
    expect(find.byKey(const Key('login')), findsOneWidget);
    expect(t.takeException(), isNull);
  });
}
