import 'package:aqua_communica/app.dart';
import 'package:aqua_communica/core/config.dart';
import 'package:aqua_communica/data/auth_repository.dart';
import 'package:aqua_communica/data/fake_aqua_api.dart';
import 'package:aqua_communica/data/models.dart';
import 'package:aqua_communica/data/license.dart';
import 'package:aqua_communica/data/providers.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'licensed.dart';

Widget app([AppFlavor flavor = AppFlavor.customer]) => ProviderScope(
  overrides: [
    flavorProvider.overrideWithValue(flavor),
    ...licensed,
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
  if (find.byKey(const Key('password')).evaluate().isNotEmpty) {
    await t.enterText(find.byKey(const Key('password')), 'pw');
  }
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
  testWidgets('a new customer registers, then signs in with it', (t) async {
    await t.pumpWidget(app());
    await t.pumpAndSettle();
    Future<void> tap(String key) async {
      await t.ensureVisible(find.byKey(Key(key)));
      await t.pumpAndSettle();
      await t.tap(find.byKey(Key(key)));
      await t.pumpAndSettle();
    }

    Future<void> fill(Map<String, String> v) async {
      for (final e in v.entries) {
        await t.enterText(find.byKey(Key('reg-${e.key}')), e.value);
      }
    }

    const details = {
      'first_name': 'Ravi',
      'last_name': 'Kumar',
      'email': 'Ravi@example.com',
      'phone_number': '9876543210',
      'address': '12, Gandhi Street',
      'district': 'Coimbatore',
      'state': 'Tamil Nadu',
      'pincode': '641002',
      'gst_number': '',
      'password': 'short',
      'confirm_password': 'other1',
    };
    await tap('createAccount');
    await tap('register');
    expect(find.text('Enter the pincode.'), findsOneWidget);
    expect(find.text('Check the marked fields.'), findsOneWidget);
    // Too short, then too long. The GST number may stay empty.
    await fill({
      'first_name': 'R',
      'email': 'ravi',
      'phone_number': '98765',
      'address': 'abc',
      'pincode': '0123',
      'gst_number': '33ABC',
    });
    await tap('register');
    for (final m in [
      'Use at least 2 characters.',
      'Enter a valid email address.',
      'Enter a phone number with 10 to 15 digits.',
      'Use at least 5 characters.',
      'Enter a 6-digit pincode.',
      'A GST number has 15 letters and digits.',
    ]) {
      expect(find.text(m), findsOneWidget, reason: m);
    }
    await fill({
      'first_name': 'R' * 101,
      'address': 'a' * 251,
      'password': 'p' * 129,
    });
    await tap('register');
    for (final n in [100, 250, 128]) {
      expect(find.text('Use at most $n characters.'), findsOneWidget);
    }
    await fill(details);
    await tap('register');
    expect(find.text('Use at least 6 characters.'), findsOneWidget);
    expect(find.text('The passwords do not match.'), findsOneWidget);
    await fill({'password': 'Secret@123', 'confirm_password': 'Secret@123'});
    await tap('register');

    // Back on sign-in, with the email filled in.
    expect(find.textContaining('Account created.'), findsOneWidget);
    expect(find.text('ravi@example.com'), findsOneWidget);

    // The same email again: the message shows on the field until edited.
    await tap('createAccount');
    await fill({
      ...details,
      'password': 'Secret@123',
      'confirm_password': 'Secret@123',
    });
    await tap('register');
    const taken = 'A user with this email already exists.';
    expect(find.text(taken), findsOneWidget);
    await fill({'email': 'new@example.com'});
    await t.pump();
    expect(find.text(taken), findsNothing);
    await t.pageBack();
    await t.pumpAndSettle();

    // Customers sign in with the email only, then the OTP.
    await tap('login');
    expect(find.text('Verify login'), findsOneWidget);
    await t.enterText(find.byKey(const Key('otp')), '1234');
    await t.pump(const Duration(milliseconds: 400));
    await t.pump(const Duration(milliseconds: 1400));
    expect(find.text('My tanks'), findsOneWidget);
    await t.pumpWidget(const SizedBox());
    await t.pump(const Duration(seconds: 6));
  });

  testWidgets('the staff app has no customer registration', (t) async {
    await t.pumpWidget(app(AppFlavor.staff));
    await t.pumpAndSettle();
    expect(find.byKey(const Key('createAccount')), findsNothing);
  });

  testWidgets('customer app drops a stored staff session', (t) async {
    final repo = _StoredSession(UserRole.production);
    await t.pumpWidget(
      ProviderScope(
        overrides: [
          flavorProvider.overrideWithValue(AppFlavor.customer),
          licenseDeviceIdProvider.overrideWith((ref) async => 'TEST-DEVICE-ID'),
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
    if (find.byKey(const Key('password')).evaluate().isNotEmpty) {
      await t.enterText(find.byKey(const Key('password')), 'pw');
    }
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
      if (find.byKey(const Key('password')).evaluate().isNotEmpty) {
        await t.enterText(find.byKey(const Key('password')), 'pw');
      }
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
