import 'package:aqua_communica/app.dart';
import 'package:aqua_communica/core/api_error.dart';
import 'package:aqua_communica/core/config.dart';
import 'package:aqua_communica/data/auth_repository.dart';
import 'package:aqua_communica/data/customers.dart';
import 'package:aqua_communica/data/fake_aqua_api.dart';
import 'package:aqua_communica/data/models.dart';
import 'package:aqua_communica/data/providers.dart';
import 'package:aqua_communica/ble/device_mapping.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'licensed.dart';

/// A save that fails with something other than an ApiError (the server may
/// still have stored it).
/// A save that gets no answer in time: an offline ApiError, not a reply.
class _SaveOffline extends FakeStaffApi {
  _SaveOffline() : super(delay: Duration.zero);
  int userCalls = 0;

  @override
  Future<CustomerUser> addUser(
    String customerId, {
    required String email,
    required String firstName,
    String lastName = '',
  }) {
    userCalls++;
    throw ApiError('No connection to the server.', offline: true);
  }
}

class _SaveThrows extends FakeStaffApi {
  _SaveThrows() : super(delay: Duration.zero);
  int userCalls = 0;
  int siteCalls = 0;

  @override
  Future<CustomerUser> addUser(
    String customerId, {
    required String email,
    required String firstName,
    String lastName = '',
  }) {
    userCalls++;
    throw StateError('socket closed after save');
  }

  @override
  Future<CustomerSite> updateSite(
    String siteId, {
    String? name,
    String? location,
    TankInfo? tank,
  }) {
    siteCalls++;
    throw StateError('socket closed after save');
  }
}

void main() {
  group('Customer dialogs with a non-API failure', () {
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

    Future<void> boot(WidgetTester t, FakeStaffApi staff) async {
      t.view.physicalSize = const Size(1080, 2600);
      t.view.devicePixelRatio = 3;
      addTearDown(t.view.reset);
      await t.pumpWidget(
        ProviderScope(
          overrides: [
            flavorProvider.overrideWithValue(AppFlavor.staff),
            ...licensed,
            authRepositoryProvider.overrideWithValue(FakeAuthRepository()),
            deviceLinkProvider.overrideWithValue(
              const DummyDeviceLink(delay: Duration.zero),
            ),
            aquaApiProvider.overrideWithValue(FakeAquaApi()),
            staffApiProvider.overrideWithValue(staff),
          ],
          child: const AquaApp(),
        ),
      );
      await t.pumpAndSettle();
      await t.enterText(find.byKey(const Key('email')), 'dealer@x.in');
      if (find.byKey(const Key('password')).evaluate().isNotEmpty) {
        await t.enterText(find.byKey(const Key('password')), 'pw');
      }
      await t.tap(find.byKey(const Key('login')));
      await settle(t);
    }

    Future<void> done(WidgetTester t) async {
      await t.pumpWidget(const SizedBox());
      await t.pump(const Duration(seconds: 6));
    }

    testWidgets('add family member offline closes, never shows a retry error', (
      t,
    ) async {
      final staff = _SaveOffline();
      await boot(t, staff);
      await tap(t, find.text('Joseph Varghese'));
      await tap(t, find.byKey(const Key('addUser')));
      await t.enterText(find.byKey(const Key('userFirst')), 'Mary');
      await t.enterText(find.byKey(const Key('userEmail')), 'mary@example.in');
      await tap(t, find.byKey(const Key('dialogSave')));
      expect(staff.userCalls, 1);
      expect(find.textContaining('Could not confirm the save'), findsOneWidget);
      expect(find.byKey(const Key('userFirst')), findsNothing);
      await done(t);
    });

    testWidgets('add family member shows a message and closes', (t) async {
      final staff = _SaveThrows();
      await boot(t, staff);
      await tap(t, find.text('Joseph Varghese'));
      await tap(t, find.byKey(const Key('addUser')));
      await t.enterText(find.byKey(const Key('userFirst')), 'Mary');
      await t.enterText(find.byKey(const Key('userEmail')), 'mary@example.in');
      await tap(t, find.byKey(const Key('dialogSave')));
      expect(t.takeException(), isNotNull); // reported, not swallowed
      expect(staff.userCalls, 1);
      expect(find.textContaining('Could not confirm the save'), findsOneWidget);
      expect(find.byKey(const Key('userFirst')), findsNothing);
      await done(t);
    });

    testWidgets('edit site shows a message and closes', (t) async {
      final staff = _SaveThrows();
      await boot(t, staff);
      // A site with a complete tank, so the dialog validates.
      await tap(t, find.text('Anil Kumar'));
      await tap(t, find.text('Home – overhead tank'));
      await tap(t, find.byKey(const Key('editSite')));
      await tap(t, find.byKey(const Key('dialogSave')));
      expect(t.takeException(), isNotNull); // reported, not swallowed
      expect(staff.siteCalls, 1);
      expect(find.textContaining('Could not confirm the save'), findsOneWidget);
      expect(find.text('Edit site'), findsNothing);
      await done(t);
    });
  });
}
