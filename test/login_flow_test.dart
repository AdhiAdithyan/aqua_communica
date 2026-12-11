import 'package:aqua_communica/app.dart';
import 'package:aqua_communica/core/config.dart';
import 'package:aqua_communica/data/auth_repository.dart';
import 'package:aqua_communica/data/fake_aqua_api.dart';
import 'package:aqua_communica/data/providers.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

Widget app([AppFlavor flavor = AppFlavor.customer]) => ProviderScope(
  overrides: [
    flavorProvider.overrideWithValue(flavor),
    authRepositoryProvider.overrideWithValue(FakeAuthRepository()),
    aquaApiProvider.overrideWithValue(FakeAquaApi()),
  ],
  child: const AquaApp(),
);

Future<void> login(
  WidgetTester t,
  String email, [
  AppFlavor flavor = AppFlavor.customer,
]) async {
  await t.pumpWidget(app(flavor));
  await t.pumpAndSettle();
  await t.enterText(find.byKey(const Key('email')), email);
  if (flavor.usesPassword) {
    await t.enterText(find.byKey(const Key('password')), 'pw');
  }
  await t.tap(find.byKey(const Key('login')));
  await t.pumpAndSettle();
  if (flavor.usesPassword) {
    // Staff sign in with the password alone.
    expect(find.text('Verify login'), findsNothing);
    return;
  }
  expect(find.text('Verify login'), findsOneWidget);
  await t.enterText(find.byKey(const Key('otp')), '1234');
  await t.pump(const Duration(milliseconds: 400));
  await t.pump(const Duration(milliseconds: 400));
}

void main() {
  testWidgets('customer logs in with OTP and sees tanks', (t) async {
    await login(t, 'customer@example.com');
    await t.pump(const Duration(seconds: 1));
    expect(find.text('My tanks'), findsOneWidget);
    expect(find.text('Home – overhead tank'), findsOneWidget);
    expect(find.text('No data'), findsOneWidget); // S3 is COMM_LOSS
    await t.pumpWidget(const SizedBox()); // dispose poll timers
  });

  testWidgets('production user lands on device registration', (t) async {
    await login(t, 'production@example.com', AppFlavor.staff);
    await t.pump(const Duration(seconds: 1));
    expect(find.text('Register device'), findsOneWidget);
    expect(find.text('Alerts'), findsNothing);
    await t.pumpWidget(const SizedBox());
  });

  testWidgets('wrong OTP shows the error', (t) async {
    await t.pumpWidget(app());
    await t.pumpAndSettle();
    await t.enterText(find.byKey(const Key('email')), 'a@b.co');
    await t.tap(find.byKey(const Key('login')));
    await t.pumpAndSettle();
    await t.enterText(find.byKey(const Key('otp')), '9999');
    await t.pump(const Duration(milliseconds: 400));
    expect(find.text('Invalid or expired OTP.'), findsOneWidget);
    await t.pumpWidget(const SizedBox());
  });
}
