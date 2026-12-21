// Whole-app test on a device against a real AQUA server: the real providers,
// the real HTTP client, the real OTP (mailed by the server; read through the
// test harness) and the real /api/v1 data. No fake API and no fake auth.
// Only the staff license is pre-validated (the Softland license server is
// outside this test; see test/licensed.dart).
//
// Run (Android emulator reaches the Mac at 10.0.2.2; the server listens on
// 0.0.0.0:8000, the harness on 0.0.0.0:9000, both local and seeded):
//
//   flutter test integration_test/live_app_test.dart -d <device> \
//     --dart-define=API_ORIGIN=http://10.0.2.2:8000 \
//     --dart-define=LIVE_HARNESS_URL=http://10.0.2.2:9000
//
// Skipped unless LIVE_HARNESS_URL is set. Pump tests have the server complete
// the command (the Receiver never answers in a test).
import 'dart:convert';
import 'dart:io';

import 'package:aqua_communica/app.dart';
import 'package:aqua_communica/core/config.dart';
import 'package:aqua_communica/core/token_store.dart';
import 'package:aqua_communica/data/providers.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:material_ui/material_ui.dart';

import '../test/licensed.dart';

const _harness = String.fromEnvironment('LIVE_HARNESS_URL');
final bool _skip = _harness.isEmpty; // set LIVE_HARNESS_URL

/// Calls the harness (real HTTP, on the device).
Future<String> _harnessCall(String method, String path) async {
  final client = HttpClient();
  try {
    final req = await client.openUrl(method, Uri.parse('$_harness$path'));
    final res = await req.close();
    final body = await utf8.decoder.bind(res).join();
    if (res.statusCode != 200) {
      throw StateError('harness $method $path: ${res.statusCode} $body');
    }
    return body.trim();
  } finally {
    client.close(force: true);
  }
}

/// A server-side step on the seeded database (raise alerts, clear sessions...).
Future<void> serverOp(String op) async {
  await _harnessCall('POST', '/op/$op');
}

/// The newest login code the server mailed.
Future<String> latestOtp() => _harnessCall('GET', '/otp');

/// The secure-storage plugin has no platform in tests: keep it in memory.
final _secure = <String, String>{};

void _mockSecureStorage() {
  _secure.clear();
  TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
      .setMockMethodCallHandler(
        const MethodChannel('plugins.it_nomads.com/flutter_secure_storage'),
        (call) async {
          final args = (call.arguments as Map?) ?? const {};
          final key = '${args['key']}';
          switch (call.method) {
            case 'write':
              _secure[key] = '${args['value']}';
              return null;
            case 'read':
              return _secure[key];
            case 'readAll':
              return Map<String, String>.of(_secure);
            case 'containsKey':
              return _secure.containsKey(key);
            case 'delete':
              _secure.remove(key);
              return null;
            case 'deleteAll':
              _secure.clear();
              return null;
          }
          return null;
        },
      );
}

const _password = 'pw-12345';

/// Pumps real time until [finder] matches or [seconds] pass.
Future<void> waitFor(WidgetTester t, Finder finder, {int seconds = 20}) async {
  for (var i = 0; i < seconds * 5; i++) {
    await t.pump(const Duration(milliseconds: 200));
    if (finder.evaluate().isNotEmpty) return;
    await Future<void>.delayed(const Duration(milliseconds: 200));
  }
}

Future<void> waitText(WidgetTester t, String text, {int seconds = 20}) =>
    waitFor(t, find.text(text), seconds: seconds);

/// Waits for [text] (the server answers in real time), then asserts. On
/// failure it lists what is on screen.
Future<void> expectShown(WidgetTester t, String text, {int seconds = 20}) async {
  await waitText(t, text, seconds: seconds);
  if (find.text(text).evaluate().isEmpty) {
    final shown = t
        .widgetList<Text>(find.byType(Text))
        .map((w) => w.data ?? '')
        .where((s) => s.isNotEmpty)
        .toSet();
    fail('"$text" not shown. On screen: $shown');
  }
}

Future<void> boot(WidgetTester t, AppFlavor flavor) async {
  await serverOp('clear_sessions'); // an earlier test's session would answer 409
  await t.pumpWidget(
    ProviderScope(
      overrides: [
        flavorProvider.overrideWithValue(flavor),
        tokenStoreProvider.overrideWithValue(MemoryTokenStore()),
        if (flavor == AppFlavor.staff) ...licensed,
      ],
      child: const AquaApp(),
    ),
  );
  await waitFor(t, find.byKey(const Key('login')));
  await waitFor(t, find.byKey(const Key('email')));
}

Future<void> login(WidgetTester t, String email, {String password = _password}) async {
  await t.enterText(find.byKey(const Key('email')), email);
  if (find.byKey(const Key('password')).evaluate().isNotEmpty) {
    await t.enterText(find.byKey(const Key('password')), password);
  }
  await t.tap(find.byKey(const Key('login')));
  await t.pump(const Duration(milliseconds: 300));
}

/// Signs in with the real OTP and waits for the first screen.
Future<void> signIn(WidgetTester t, String email, String home, {AppFlavor flavor = AppFlavor.customer}) async {
  await boot(t, flavor);
  await login(t, email);
  // Customers get an emailed code; the server signs staff in without one.
  await waitFor(t, find.byKey(const Key('otp')).evaluate().isEmpty
      ? find.text('Verify login')
      : find.byKey(const Key('otp')));
  if (find.text('Verify login').evaluate().isNotEmpty) {
    await expectKey(t, const Key('otp'));
    await t.enterText(find.byKey(const Key('otp')), await latestOtp());
    await t.pump(const Duration(milliseconds: 300));
  }
  await expectShown(t, home);
}

Future<void> tapText(WidgetTester t, String text, {bool first = false}) async {
  final f = first ? find.text(text).first : find.text(text).last;
  await t.ensureVisible(f);
  await t.pump();
  await t.tap(f);
  await t.pump(const Duration(milliseconds: 300));
}

/// Waits for a widget key; on failure lists what is on screen.
Future<void> expectKey(WidgetTester t, Key key, {int seconds = 20}) async {
  await waitFor(t, find.byKey(key), seconds: seconds);
  if (find.byKey(key).evaluate().isEmpty) {
    final shown = t
        .widgetList<Text>(find.byType(Text))
        .map((w) => w.data ?? '')
        .where((s) => s.isNotEmpty)
        .toSet();
    fail('key $key not shown. On screen: $shown');
  }
}

/// Stops the screen's poll timers before the next test.
Future<void> done(WidgetTester t) async {
  await t.pumpWidget(const SizedBox());
  await t.pump(const Duration(seconds: 1));
}

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  setUp(_mockSecureStorage);

  group('Login (live)', () {
    testWidgets('wrong password shows the server message', (t) async {
      await boot(t, AppFlavor.customer);
      await login(t, 'parent@example.com', password: 'wrong-pw');
      await expectShown(t, 'Invalid email or password.');
      expect(find.text('Verify login'), findsNothing);
      await done(t);
    }, skip: _skip);

    testWidgets('customer: wrong code, then the mailed code signs in', (t) async {
      await boot(t, AppFlavor.customer);
      await login(t, 'parent@example.com');
      await waitText(t, 'Verify login');
      await t.enterText(find.byKey(const Key('otp')), '0000');
      await t.pump(const Duration(milliseconds: 300));
      await expectShown(t, 'Invalid or expired login OTP.');
      await t.enterText(find.byKey(const Key('otp')), await latestOtp());
      await waitText(t, 'My tanks');
      expect(find.text('My tanks'), findsOneWidget);
      await done(t);
    }, skip: _skip);

    testWidgets('customer app turns away a staff account', (t) async {
      await boot(t, AppFlavor.customer);
      await login(t, 'production@example.com');
      await expectShown(t, 'This account is for AQUA staff. Please use the AQUA Staff app.');
      expect(find.text('Verify login'), findsNothing);
      await done(t);
    }, skip: _skip);

    testWidgets('staff app turns away a customer account', (t) async {
      await boot(t, AppFlavor.staff);
      await login(t, 'parent@example.com');
      await expectShown(t, 'This is a customer account. Please use the AQUA COMMUNICA app.');
      expect(find.text('Verify login'), findsNothing);
      await done(t);
    }, skip: _skip);
  });

  group('Customer (live)', () {
    testWidgets('tanks: the seeded tank with its real level', (t) async {
      await serverOp('fresh_record');
      await signIn(t, 'parent@example.com', 'My tanks');
      await expectShown(t, 'Home');
      await expectShown(t, '62 %');
      await done(t);
    }, skip: _skip);

    testWidgets('tank detail: pump start is accepted and completes', (t) async {
      await signIn(t, 'parent@example.com', 'My tanks');
      await tapText(t, 'Home', first: true); // the tank card, not the Home tab
      await expectKey(t, const Key('pumpStart'));
      await t.ensureVisible(find.byKey(const Key('pumpStart')));
      await t.tap(find.byKey(const Key('pumpStart')));
      await t.pump(const Duration(milliseconds: 300));
      await expectShown(t, 'Starting…', seconds: 5);
      await serverOp('complete_latest');
      await expectShown(t, 'OK', seconds: 30);
      await done(t);
    }, skip: _skip);

    testWidgets('alerts: a real alert is acknowledged with a note', (t) async {
      await serverOp('stale_record'); // the tank has gone silent: a real COMM_LOSS alert
      await signIn(t, 'parent@example.com', 'My tanks');
      await tapText(t, 'Alerts');
      await expectShown(t, 'Ack'); // an active alert from the server
      await tapText(t, 'Ack');
      await t.enterText(find.byType(TextField).last, 'Checked on site');
      await tapText(t, 'Acknowledge');
      await waitFor(t, find.textContaining('acknowledged: Checked on site'));
      expect(find.textContaining('acknowledged: Checked on site'), findsOneWidget);
      await done(t);
    }, skip: _skip);

    testWidgets('account: log out returns to sign-in', (t) async {
      await signIn(t, 'parent@example.com', 'My tanks');
      await tapText(t, 'Account');
      await expectShown(t, 'parent@example.com');
      await tapText(t, 'Log out');
      await tapText(t, 'Log out'); // dialog button
      await waitFor(t, find.byKey(const Key('login')));
      expect(find.byKey(const Key('login')), findsOneWidget);
      await done(t);
    }, skip: _skip);
  });

  group('More of the customer app (live)', () {
    testWidgets('home tab: the account, its site and devices', (t) async {
      await signIn(t, 'parent@example.com', 'My tanks');
      await tapText(t, 'Home'); // the Home tab
      await expectShown(t, 'Thrissur · 1 tank');
      await expectShown(t, 'Devices complete');
      await done(t);
    }, skip: _skip);

    testWidgets('child user: Home tab only, no changes offered', (t) async {
      await signIn(t, 'child@example.com', 'My tanks');
      await tapText(t, 'Home');
      await expectShown(t, 'Sites');
      expect(find.text('Add site'), findsNothing);
      expect(find.text('Add family member'), findsNothing);
      await done(t);
    }, skip: _skip);
  });

  group('All user types (live)', () {
    testWidgets('technician: turned away in the customer app', (t) async {
      await boot(t, AppFlavor.customer);
      await login(t, 'technician@example.com');
      await expectShown(t, 'This account cannot sign in to the AQUA apps. Please contact AQUA support.');
      expect(find.text('Verify login'), findsNothing);
      await done(t);
    }, skip: _skip);

    testWidgets('technician: turned away in the staff app', (t) async {
      await boot(t, AppFlavor.staff);
      await login(t, 'technician@example.com');
      await expectShown(t, 'This account cannot sign in to the AQUA apps. Please contact AQUA support.');
      expect(find.text('Verify login'), findsNothing);
      await done(t);
    }, skip: _skip);

    testWidgets('superadmin: the server refuses the app', (t) async {
      await boot(t, AppFlavor.staff);
      await login(t, 'superadmin@example.com');
      await expectShown(t, 'Super administrators cannot log in to this app.');
      await done(t);
    }, skip: _skip);

    testWidgets('dealer in the customer app: turned away to the staff app', (t) async {
      await boot(t, AppFlavor.customer);
      await login(t, 'dealer@example.com');
      await expectShown(t, 'This account is for AQUA staff. Please use the AQUA Staff app.');
      await done(t);
    }, skip: _skip);

    testWidgets('dealer executive: sees the dealer customers in the district', (t) async {
      await signIn(t, 'dealerexec@example.com', 'Customers', flavor: AppFlavor.staff);
      await expectShown(t, 'customer2@example.com');
      await expectShown(t, 'Nearby');
      await done(t);
    }, skip: _skip);

    testWidgets('dealer: staff tabs are Customers, Alerts, Nearby, Account', (t) async {
      await signIn(t, 'dealer@example.com', 'Customers', flavor: AppFlavor.staff);
      for (final tab in ['Alerts', 'Nearby', 'Account']) {
        await expectShown(t, tab);
      }
      expect(find.text('Register'), findsNothing);
      expect(find.text('Tanks'), findsNothing);
      await done(t);
    }, skip: _skip);

    testWidgets('production: Register tab, no Customers tab', (t) async {
      await signIn(t, 'production@example.com', 'Register device', flavor: AppFlavor.staff);
      expect(find.text('Customers'), findsNothing);
      expect(find.text('Tanks'), findsNothing);
      await expectShown(t, 'Nearby');
      await done(t);
    }, skip: _skip);

    testWidgets('child user: customer tabs, no add family or add site', (t) async {
      await signIn(t, 'child@example.com', 'My tanks');
      expect(find.text('Tanks'), findsWidgets);
      expect(find.text('Register'), findsNothing);
      expect(find.text('Customers'), findsNothing);
      await done(t);
    }, skip: _skip);
  });

  group('Staff (live)', () {
    testWidgets('dealer: opens a customer and sees the site', (t) async {
      await signIn(t, 'dealer@example.com', 'Customers', flavor: AppFlavor.staff);
      await expectShown(t, 'customer2@example.com');
      await tapText(t, 'customer2@example.com', first: true);
      await expectShown(t, 'Farm');
      await expectShown(t, 'Kochi · 1 tank');
      await done(t);
    }, skip: _skip);

    testWidgets('production: Give Life lists device types from the server', (t) async {
      await signIn(t, 'production@example.com', 'Register device', flavor: AppFlavor.staff);
      await expectKey(t, const Key('giveLife'));
      await tapText(t, 'Give Life To Device');
      await waitFor(t, find.byWidgetPredicate((w) => w.key is ValueKey<String> && (w.key as ValueKey<String>).value.startsWith('type-')));
      expect(
        find.byWidgetPredicate((w) => w.key is ValueKey<String> && (w.key as ValueKey<String>).value.startsWith('type-')),
        findsWidgets,
      );
      await done(t);
    }, skip: _skip);

    testWidgets('dealer: allocated customers', (t) async {
      await signIn(t, 'dealer@example.com', 'Customers', flavor: AppFlavor.staff);
      await expectShown(t, 'customer2@example.com');
      await done(t);
    }, skip: _skip);

    testWidgets('executive: customers in the district', (t) async {
      await signIn(t, 'executive@example.com', 'Customers', flavor: AppFlavor.staff);
      await expectShown(t, 'customer2@example.com');
      await done(t);
    }, skip: _skip);

    testWidgets('production: Register tab, no manual serial entry', (t) async {
      await signIn(t, 'production@example.com', 'Register device', flavor: AppFlavor.staff);
      expect(find.byKey(const Key('serialNumber')), findsNothing);
      await done(t);
    }, skip: _skip);
  });
}
