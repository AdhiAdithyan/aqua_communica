// End-to-end walk through every screen against the dummy APIs
// (FakeAuthRepository + FakeAquaApi). Time is faked, so the 30 s polling,
// 2 s command polling and pump countdown all run in milliseconds.
import 'package:aqua_communica/app.dart';
import 'package:aqua_communica/core/config.dart';
import 'package:aqua_communica/data/auth_repository.dart';
import 'package:aqua_communica/data/fake_aqua_api.dart';
import 'package:aqua_communica/data/providers.dart';
import 'package:clock/clock.dart';
import 'package:fl_chart/fl_chart.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'licensed.dart';

Future<void> boot(
  WidgetTester t, {
  AppFlavor flavor = AppFlavor.customer,
}) async {
  t.view.physicalSize = const Size(1080, 2400);
  t.view.devicePixelRatio = 3;
  addTearDown(t.view.reset);
  await t.pumpWidget(
    ProviderScope(
      overrides: [
        flavorProvider.overrideWithValue(flavor),
        ...licensed,
        authRepositoryProvider.overrideWithValue(FakeAuthRepository()),
        // clock.now() follows the test's fake time.
        aquaApiProvider.overrideWithValue(
          FakeAquaApi(clock: () => clock.now()),
        ),
      ],
      child: const AquaApp(),
    ),
  );
  await t.pumpAndSettle();
}

/// Lets fake network calls (250–300 ms) finish without waiting on poll timers.
Future<void> settle(WidgetTester t, [int seconds = 1]) async {
  for (var i = 0; i < seconds * 4; i++) {
    await t.pump(const Duration(milliseconds: 250));
  }
}

Future<void> login(
  WidgetTester t,
  String email, {
  String password = 'pw',
}) async {
  await t.enterText(find.byKey(const Key('email')), email);
  // Both apps ask for a password.
  if (find.byKey(const Key('password')).evaluate().isNotEmpty) {
    if (find.byKey(const Key('password')).evaluate().isNotEmpty) {
      await t.enterText(find.byKey(const Key('password')), password);
    }
  }
  await t.tap(find.byKey(const Key('login')));
  await settle(t);
}

Future<void> otp(WidgetTester t, String code) async {
  await t.enterText(find.byKey(const Key('otp')), code);
  await settle(t);
}

Future<void> tapText(WidgetTester t, String text) async {
  final f = find.text(text).last;
  await t.ensureVisible(f);
  await t.pump();
  await t.tap(f);
  await settle(t);
}

Future<void> tapKey(WidgetTester t, Key k) async {
  await t.ensureVisible(find.byKey(k));
  await t.pump();
  await t.tap(find.byKey(k));
  await settle(t);
}

Future<void> done(WidgetTester t) async {
  await t.pumpWidget(const SizedBox()); // disposes poll timers
  await t.pump(const Duration(seconds: 1));
}

String textOf(WidgetTester t, Key k) => (t.widget<Text>(find.byKey(k))).data!;

bool enabled(WidgetTester t, Key k) {
  return t.widget<ButtonStyleButton>(find.byKey(k)).onPressed != null;
}

void main() {
  group('Login', () {
    testWidgets('customer app: email, then OTP (no password field)', (t) async {
      await boot(t);
      expect(find.byKey(const Key('password')), findsNothing);
      expect(find.text('Continue & send OTP'), findsOneWidget);
      await t.tap(find.byKey(const Key('login')));
      await t.pump();
      expect(find.text('Enter a valid email address.'), findsOneWidget);
      await login(t, 'family@x.in');
      expect(find.text('Verify login'), findsOneWidget);
      await otp(t, '1234');
      // Home only: no Tanks, Alerts, Nearby or Account tabs. (The Home data
      // does not load in this test, so its log out button is not checked here.)
      await settle(t);
      expect(find.text('My home'), findsOneWidget);
      expect(find.text('Tanks'), findsNothing);
      expect(find.text('Account'), findsNothing);
      await done(t);
    });

    testWidgets('customer app turns away staff accounts', (t) async {
      await boot(t);
      await login(t, 'production@x.in');
      expect(find.text('Verify login'), findsNothing);
      expect(
        find.text(
          'This account is for AQUA staff. Please use the AQUA Staff app.',
        ),
        findsOneWidget,
      );
      expect(find.text('Register device'), findsNothing);
      await done(t);
    });

    testWidgets('staff app turns away customer accounts', (t) async {
      await boot(t, flavor: AppFlavor.staff);
      // The login response names the customer role, so the app turns the
      // account away before the user waits for an OTP.
      await login(t, 'customer@x.in');
      expect(
        find.text(
          'This is a customer account. Please use the AQUA COMMUNICA app.',
        ),
        findsOneWidget,
      );
      expect(find.text('My tanks'), findsNothing);
      // Still on the sign-in screen: no code was asked for.
      expect(find.text('Verify login'), findsNothing);
      expect(find.text('Sign in to AQUA Staff'), findsOneWidget);
      await done(t);
    });

    testWidgets('staff app: form validation', (t) async {
      await boot(t, flavor: AppFlavor.staff);
      expect(find.text('Sign in to AQUA Staff'), findsOneWidget);
      await t.tap(find.byKey(const Key('login')));
      await t.pump();
      expect(find.text('Enter a valid email address.'), findsOneWidget);
      expect(find.text('Enter your password.'), findsOneWidget);
      await done(t);
    });

    testWidgets('staff app: wrong password shows server message', (t) async {
      await boot(t, flavor: AppFlavor.staff);
      await login(t, 'dealer@x.in', password: 'wrong');
      expect(find.text('Invalid email or password.'), findsOneWidget);
      expect(find.text('Verify login'), findsNothing);
      await done(t);
    });

    testWidgets('OTP: wrong code, resend, then right code', (t) async {
      await boot(t);
      await login(t, 'customer@x.in');
      expect(find.text('Verify login'), findsOneWidget);
      expect(find.text('customer@x.in'), findsOneWidget);
      expect(find.textContaining('Code valid for 5:00'), findsOneWidget);
      await otp(t, '9999');
      expect(find.text('Invalid or expired OTP.'), findsOneWidget);
      await tapText(t, 'Send a new code');
      expect(find.text('A new code was sent to your email.'), findsOneWidget);
      await otp(t, '1234');
      expect(find.text('My tanks'), findsOneWidget);
      await done(t);
    });

    testWidgets('OTP countdown expires after 5 minutes', (t) async {
      await boot(t);
      await login(t, 'customer@x.in');
      await t.pump(const Duration(seconds: 301));
      expect(
        find.text('The code has expired. Send a new one.'),
        findsOneWidget,
      );
      await done(t);
    });

    testWidgets('409 session active: confirm and log in here', (t) async {
      await boot(t);
      await login(t, 'busy@x.in');
      expect(find.text('Already logged in'), findsOneWidget);
      await tapText(t, 'Log in here');
      expect(find.text('Verify login'), findsOneWidget);
      await otp(t, '1234');
      expect(find.text('My tanks'), findsOneWidget);
      await done(t);
    });

    testWidgets('409 session active: cancel stays on login', (t) async {
      await boot(t);
      await login(t, 'busy@x.in');
      await tapText(t, 'Cancel');
      expect(find.byKey(const Key('login')), findsOneWidget);
      expect(find.text('Verify login'), findsNothing);
      await done(t);
    });
  });

  group('Customer', () {
    Future<void> signIn(WidgetTester t) async {
      await boot(t);
      await login(t, 'customer@x.in');
      await otp(t, '1234');
      await settle(t);
    }

    testWidgets('tank list: levels and No data rule', (t) async {
      await signIn(t);
      expect(find.text('Home – overhead tank'), findsOneWidget);
      expect(find.text('Farm sump'), findsOneWidget);
      expect(find.text('Office terrace tank'), findsOneWidget);
      expect(find.text('50 %'), findsOneWidget);
      expect(find.text('100 %'), findsOneWidget);
      expect(find.text('No data'), findsOneWidget); // S3: ageS 900, COMM_LOSS
      // Still polling after 30 s, still correct.
      await t.pump(const Duration(seconds: 31));
      await settle(t);
      expect(find.text('50 %'), findsOneWidget);
      await done(t);
    });

    testWidgets(
      'tank detail: battery, online, pump START/STOP and result texts',
      (t) async {
        await signIn(t);
        await tapText(t, 'Home – overhead tank');
        expect(textOf(t, const Key('levelText')), '50 %');
        expect(textOf(t, const Key('battText')), '3.05 V');
        expect(
          find.text('Low – plan a replacement'),
          findsOneWidget,
        ); // ≤ 3.20 V
        expect(find.text('Online'), findsOneWidget);
        expect(find.text('No inflow'), findsOneWidget);
        expect(textOf(t, const Key('pumpPhase')), 'IDLE');
        expect(enabled(t, const Key('pumpStart')), isTrue);

        // START -> OK with countdown.
        await t.ensureVisible(find.byKey(const Key('pumpStart')));
        await t.pump();
        await t.tap(find.byKey(const Key('pumpStart')));
        await t.pump(const Duration(milliseconds: 300));
        expect(textOf(t, const Key('pumpResult')), 'Starting…');
        await t.pump(const Duration(seconds: 4));
        await settle(t);
        expect(textOf(t, const Key('pumpResult')), 'OK');
        expect(textOf(t, const Key('pumpPhase')), startsWith('RUNNING'));
        final before = textOf(t, const Key('pumpPhase'));
        await t.pump(const Duration(seconds: 3));
        expect(
          textOf(t, const Key('pumpPhase')),
          isNot(before),
        ); // countdown ticks

        // STOP -> OK, then stop hold disables START.
        await t.ensureVisible(find.byKey(const Key('pumpStop')));
        await t.pump();
        await t.tap(find.byKey(const Key('pumpStop')));
        await t.pump(const Duration(seconds: 5));
        await settle(t);
        expect(textOf(t, const Key('pumpResult')), 'OK');
        expect(textOf(t, const Key('pumpPhase')), 'STOPPING (stop hold)');
        expect(enabled(t, const Key('pumpStart')), isFalse);
        expect(
          find.text('Start not available: Pump is in stop hold, try later'),
          findsOneWidget,
        );

        // After the hold, a second STOP -> "Pump is not running".
        await t.pump(const Duration(seconds: 70));
        await settle(t);
        expect(textOf(t, const Key('pumpPhase')), 'IDLE');
        await t.ensureVisible(find.byKey(const Key('pumpStop')));
        await t.pump();
        await t.tap(find.byKey(const Key('pumpStop')));
        await t.pump(const Duration(seconds: 5));
        await settle(t);
        expect(textOf(t, const Key('pumpResult')), 'Pump is not running');
        await done(t);
      },
    );

    testWidgets('full tank: START disabled with "Tank is full"', (t) async {
      await signIn(t);
      await tapText(t, 'Farm sump');
      expect(textOf(t, const Key('levelText')), '100 %');
      expect(enabled(t, const Key('pumpStart')), isFalse);
      expect(find.text('Start not available: Tank is full'), findsOneWidget);
      expect(textOf(t, const Key('battText')), '3.30 V');
      expect(find.text('Low – plan a replacement'), findsNothing);
      await done(t);
    });

    testWidgets(
      'stale tank: grey No data, no inflow, offline gateway, critical battery',
      (t) async {
        await signIn(t);
        await tapText(t, 'Office terrace tank');
        expect(textOf(t, const Key('levelText')), 'No data');
        expect(find.text('Water flowing in'), findsNothing);
        expect(find.text('No inflow'), findsNothing);
        expect(find.text('Offline'), findsOneWidget);
        expect(find.textContaining('Last seen'), findsOneWidget);
        expect(find.text('Critical – replace the battery'), findsOneWidget);
        expect(find.text('COMM_LOSS'), findsOneWidget);
        expect(enabled(t, const Key('pumpStart')), isFalse);
        expect(
          find.text('Start not available: No fresh level data'),
          findsOneWidget,
        );
        await done(t);
      },
    );

    testWidgets(
      'history: the user picks step, line, area, bars, scatter or pie',
      (t) async {
        await signIn(t);
        await tapText(t, 'Home – overhead tank');
        await tapText(t, 'Level history');
        expect(find.byType(LineChart), findsOneWidget);
        expect(find.byType(BarChart), findsNothing);
        await tapText(t, 'Line');
        expect(
          t
              .widget<LineChart>(find.byType(LineChart))
              .data
              .lineBarsData
              .first
              .isCurved,
          isTrue,
        );
        await tapText(t, 'Bars');
        expect(find.byType(LineChart), findsNothing);
        expect(find.byType(BarChart), findsOneWidget);
        final bars = t.widget<BarChart>(find.byType(BarChart)).data.barGroups;
        expect(bars.length, 24 * 12); // 5 min buckets, one bar each
        await tapText(t, 'Scatter');
        expect(find.byType(BarChart), findsNothing);
        expect(find.byType(ScatterChart), findsOneWidget);
        final dots = t
            .widget<ScatterChart>(find.byType(ScatterChart))
            .data
            .scatterSpots;
        expect(dots.length, 24 * 12); // one dot per reading (seed has levels)
        await tapText(t, 'Pie');
        expect(find.byType(ScatterChart), findsNothing);
        expect(find.byType(PieChart), findsOneWidget);
        await tapText(t, 'Area');
        expect(find.byType(PieChart), findsNothing);
        expect(
          t
              .widget<LineChart>(find.byType(LineChart))
              .data
              .lineBarsData
              .first
              .belowBarData
              .show,
          isTrue,
        );
        await tapText(t, 'Step');
        expect(find.byType(BarChart), findsNothing);
        expect(
          t
              .widget<LineChart>(find.byType(LineChart))
              .data
              .lineBarsData
              .first
              .isStepLineChart,
          isTrue,
        );
      },
    );

    testWidgets('history: 30 days, one point per hour', (t) async {
      await signIn(t);
      await tapText(t, 'Home – overhead tank');
      await tapText(t, 'Level history');
      await tapText(t, '30 days');
      // The 30-day history is fetched in 7-day pieces, one after another.
      for (
        var i = 0;
        i < 40 && find.byType(LineChart).evaluate().isEmpty;
        i++
      ) {
        await t.pump(const Duration(milliseconds: 250));
      }
      final month = t
          .widget<LineChart>(find.byType(LineChart))
          .data
          .lineBarsData
          .first;
      expect(month.spots.length, 30 * 24); // 1 h buckets
    });

    testWidgets('history: 24 h and 7 days chart', (t) async {
      await signIn(t);
      await tapText(t, 'Home – overhead tank');
      await tapText(t, 'Level history');
      expect(find.text('History – Home – overhead tank'), findsOneWidget);
      expect(find.byType(LineChart), findsOneWidget);
      final day = t
          .widget<LineChart>(find.byType(LineChart))
          .data
          .lineBarsData
          .first;
      expect(day.isStepLineChart, isTrue);
      expect(day.spots.length, 24 * 12); // 5 min buckets
      await tapText(t, '7 days');
      final week = t
          .widget<LineChart>(find.byType(LineChart))
          .data
          .lineBarsData
          .first;
      expect(week.spots.length, 7 * 24); // 1 h buckets
      expect(
        week.spots.every((s) => const [0, 25, 50, 75, 100].contains(s.y)),
        isTrue,
      );
      await done(t);
    });

    testWidgets('alerts: active first, acknowledge with note', (t) async {
      await signIn(t);
      await t.tap(find.text('Alerts'));
      await settle(t);
      final titles = t
          .widgetList<ListTile>(find.byType(ListTile))
          .map((l) => (l.title as Text).data)
          .toList();
      expect(titles, ['No data from transmitter', 'Low battery', 'Low water']);
      expect(find.text('Ack'), findsNWidgets(2)); // cleared alert has no Ack
      await t.tap(find.text('Ack').first);
      await t.pumpAndSettle();
      await t.enterText(find.byType(TextField).last, 'Gateway power checked');
      await tapText(t, 'Acknowledge');
      expect(
        find.textContaining('acknowledged: Gateway power checked'),
        findsOneWidget,
      );
      expect(find.text('Ack'), findsOneWidget);
      await done(t);
    });

    testWidgets('account and logout', (t) async {
      await signIn(t);
      await t.tap(find.text('Account'));
      await settle(t);
      expect(find.text('customer@x.in'), findsOneWidget);
      expect(find.text('Customer'), findsOneWidget);
      // The demo-data note shows only in the offline demo build.
      expect(
        find.text('Demo data'),
        AppConfig.useFakeData ? findsOneWidget : findsNothing,
      );
      await tapText(t, 'Log out');
      expect(find.text('Log out?'), findsOneWidget);
      await tapText(t, 'Log out'); // dialog button
      expect(find.byKey(const Key('login')), findsOneWidget);
      await done(t);
    });

    testWidgets('session expiry returns to login with a notice', (t) async {
      await signIn(t);
      final c = ProviderScope.containerOf(t.element(find.byType(AquaApp)));
      c.read(authProvider.notifier).expired();
      await settle(t);
      expect(
        find.text('Your session has ended. Please log in again.'),
        findsOneWidget,
      );
      await done(t);
    });

    testWidgets('family member (child_user) role', (t) async {
      await boot(t);
      await login(t, 'family@x.in');
      await otp(t, '1234');
      await settle(t);
      expect(find.text('My home'), findsOneWidget);
      expect(find.text('Account'), findsNothing);
      await done(t);
    });
  });

  group('Production', () {
    testWidgets('gives life to a device; no form and no import', (t) async {
      await boot(t, flavor: AppFlavor.staff);
      await login(t, 'production@x.in'); // password only, no OTP
      expect(find.text('Verify login'), findsNothing);
      expect(find.text('Register device'), findsOneWidget);
      expect(find.text('Tanks'), findsNothing);
      expect(find.text('Alerts'), findsNothing);

      // The server creates every identity: nothing to type in or import.
      expect(find.byType(TextFormField), findsNothing);
      expect(find.byTooltip('Import CSV / Excel'), findsNothing);
      await tapKey(t, const Key('giveLife'));
      await settle(t);
      expect(find.text('1. Device type'), findsOneWidget);
      expect(find.text('Gateway'), findsOneWidget);
      await done(t);
    });
  });
}
