import 'package:aqua_communica/app.dart';
import 'package:aqua_communica/core/api_error.dart';
import 'package:aqua_communica/core/config.dart';
import 'package:aqua_communica/data/auth_repository.dart';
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

void main() {
  test('who may do what', () {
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
    // A dealer executive sees the customers but changes nothing.
    expect(UserRole.dealerExecutive.canViewCustomers, isTrue);
    expect(UserRole.dealerExecutive.canEditSites, isFalse);
    expect(UserRole.dealerExecutive.canManageFamily, isFalse);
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
      t.view.physicalSize = const Size(1080, 2400);
      t.view.devicePixelRatio = 3;
      addTearDown(t.view.reset);
      final staff = staffApi ?? FakeStaffApi();
      await t.pumpWidget(
        ProviderScope(
          retry: noRetry, // as in main.dart
          overrides: [
            flavorProvider.overrideWithValue(AppFlavor.customer),
            authRepositoryProvider.overrideWithValue(FakeAuthRepository()),
            aquaApiProvider.overrideWithValue(FakeAquaApi(staff: staff)),
            staffApiProvider.overrideWithValue(staff),
          ],
          child: const AquaApp(),
        ),
      );
      await t.pumpAndSettle();
      await t.enterText(find.byKey(const Key('email')), email);
      await t.enterText(find.byKey(const Key('password')), 'pw');
      await t.tap(find.byKey(const Key('login')));
      await settle(t);
      await t.enterText(find.byKey(const Key('otp')), '1234');
      await settle(t);
      await tap(t, find.text('Home'));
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
