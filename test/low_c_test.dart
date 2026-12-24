// Low-severity fixes in the customer screens: names are sent trimmed, and the
// pump and alarm controls cannot change while a save is running.
import 'package:aqua_communica/app.dart';
import 'package:aqua_communica/ble/device_mapping.dart';
import 'package:aqua_communica/core/config.dart';
import 'package:aqua_communica/data/auth_repository.dart';
import 'package:aqua_communica/data/customers.dart';
import 'package:aqua_communica/data/fake_aqua_api.dart';
import 'package:aqua_communica/data/models.dart';
import 'package:aqua_communica/data/providers.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'licensed.dart';

/// Records the values the screens send, then does the fake's work.
class _RecordingStaff extends FakeStaffApi {
  _RecordingStaff() : super(delay: Duration.zero);

  String? updatedSiteName;
  String? addedUserFirstName;

  @override
  Future<CustomerSite> updateSite(
    String siteId, {
    required String name,
    String? location,
    required TankInfo tank,
  }) {
    updatedSiteName = name;
    return super.updateSite(siteId, name: name, location: location, tank: tank);
  }

  @override
  Future<CustomerUser> addUser(
    String customerId, {
    required String email,
    required String firstName,
    String lastName = '',
  }) {
    addedUserFirstName = firstName;
    return super.addUser(
      customerId,
      email: email,
      firstName: firstName,
      lastName: lastName,
    );
  }
}

void main() {
  group('Customer screens (low severity)', () {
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
      required StaffApi staff,
    }) async {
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
      await t.enterText(find.byKey(const Key('email')), email);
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

    testWidgets('edited site name is sent trimmed', (t) async {
      final staff = _RecordingStaff();
      await boot(t, 'dealer@x.in', staff: staff);
      await tap(t, find.text('Anil Kumar'));
      await tap(t, find.text('Home – overhead tank'));
      await tap(t, find.byKey(const Key('editSite')));
      await t.enterText(find.byKey(const Key('siteName')), '  Tank 1 ');
      await tap(t, find.byKey(const Key('dialogSave')));
      expect(staff.updatedSiteName, 'Tank 1');
      await done(t);
    });

    testWidgets('family member first name is sent trimmed', (t) async {
      final staff = _RecordingStaff();
      await boot(t, 'dealer@x.in', staff: staff);
      await tap(t, find.text('Anil Kumar'));
      await tap(t, find.byKey(const Key('addUser')));
      await t.enterText(find.byKey(const Key('userFirst')), '  Mary ');
      await t.enterText(find.byKey(const Key('userEmail')), 'mary@example.in');
      await tap(t, find.byKey(const Key('dialogSave')));
      expect(staff.addedUserFirstName, 'Mary');
      await done(t);
    });

    testWidgets('pump and alarm controls are locked while saving', (t) async {
      final staff = _RecordingStaff();
      await boot(t, 'dealer@x.in', staff: staff);
      await tap(t, find.text('Anil Kumar'));
      await tap(t, find.text('Home – overhead tank'));

      // Make the card dirty, then save: the controls lock during the save.
      t.widget<Slider>(find.byKey(const Key('runLimit'))).onChanged!(45);
      await t.pump();
      expect(
        t.widget<Slider>(find.byKey(const Key('runLimit'))).onChanged,
        isNotNull,
      );

      await t.ensureVisible(find.byKey(const Key('saveSettings')));
      await t.tap(find.byKey(const Key('saveSettings')));
      await t.pump();
      expect(
        t.widget<Slider>(find.byKey(const Key('runLimit'))).onChanged,
        isNull,
      );
      expect(
        t.widget<Slider>(find.byKey(const Key('offlineAfter'))).onChanged,
        isNull,
      );
      expect(
        t
            .widget<SegmentedButton<int>>(find.byKey(const Key('lowAlarm')))
            .onSelectionChanged,
        isNull,
      );

      await settle(t, 12);
      expect(
        t.widget<Slider>(find.byKey(const Key('runLimit'))).onChanged,
        isNotNull,
      );
      await done(t);
    });
  });
}
