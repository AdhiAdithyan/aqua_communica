import 'package:aqua_communica/app.dart';
import 'package:aqua_communica/core/config.dart';
import 'package:aqua_communica/data/auth_repository.dart';
import 'package:aqua_communica/data/fake_aqua_api.dart';
import 'package:aqua_communica/data/models.dart';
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
  await t.enterText(find.byKey(const Key('password')), 'pw');
  await t.tap(find.byKey(const Key('login')));
  await t.pumpAndSettle();
  if (!flavor.usesOtp) {
    // Staff sign in with the password alone.
    expect(find.text('Verify login'), findsNothing);
    return;
  }
  expect(find.text('Verify login'), findsOneWidget);
  await t.enterText(find.byKey(const Key('otp')), '1234');
  await t.pump(const Duration(milliseconds: 400));
  await t.pump(const Duration(milliseconds: 400));
}

/// A phone that still holds a session saved by the other app.
class _StoredSession extends FakeAuthRepository {
  _StoredSession(this.role);
  final UserRole role;
  bool loggedOut = false;

  @override
  Future<AppUser?> restore() async => loggedOut
      ? null
      : AppUser(
          id: 7,
          email: 'x@y.in',
          firstName: 'A',
          lastName: 'B',
          role: role,
        );

  @override
  Future<void> logout() async => loggedOut = true;
}

void main() {
  testWidgets('customer app drops a stored staff session', (t) async {
    final repo = _StoredSession(UserRole.production);
    await t.pumpWidget(
      ProviderScope(
        overrides: [
          flavorProvider.overrideWithValue(AppFlavor.customer),
          authRepositoryProvider.overrideWithValue(repo),
          aquaApiProvider.overrideWithValue(FakeAquaApi()),
        ],
        child: const AquaApp(),
      ),
    );
    await t.pumpAndSettle();
    expect(repo.loggedOut, isTrue);
    expect(find.text('Register device'), findsNothing);
    expect(
      find.text(
        'This account is for AQUA staff. Please use the AQUA Staff app.',
      ),
      findsOneWidget,
    );
  });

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
    await t.enterText(find.byKey(const Key('password')), 'pw');
    await t.tap(find.byKey(const Key('login')));
    await t.pumpAndSettle();
    await t.enterText(find.byKey(const Key('otp')), '9999');
    await t.pump(const Duration(milliseconds: 400));
    expect(find.text('Invalid or expired OTP.'), findsOneWidget);
    await t.pumpWidget(const SizedBox());
  });

  for (final flavor in AppFlavor.values) {
    testWidgets('${flavor.name} app: superadmin is not sent to the other app', (
      t,
    ) async {
      await t.pumpWidget(app(flavor));
      await t.pumpAndSettle();
      await t.enterText(find.byKey(const Key('email')), 'superadmin@x.in');
      await t.enterText(find.byKey(const Key('password')), 'pw');
      await t.tap(find.byKey(const Key('login')));
      await t.pumpAndSettle();
      expect(
        find.text(
          'This account cannot sign in to the AQUA apps. '
          'Please contact AQUA support.',
        ),
        findsOneWidget,
      );
      expect(find.textContaining('Please use the'), findsNothing);
      await t.pumpWidget(const SizedBox());
    });
  }
}
