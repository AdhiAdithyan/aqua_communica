// Staff site set-up: an unconfirmed site edit closes without offering a retry,
// and an unexpected error while assigning a device shows a message.
import 'package:aqua_communica/app.dart';
import 'package:aqua_communica/ble/device_mapping.dart';
import 'package:aqua_communica/core/api_error.dart';
import 'package:aqua_communica/core/config.dart';
import 'package:aqua_communica/data/auth_repository.dart';
import 'package:aqua_communica/data/customers.dart';
import 'package:aqua_communica/data/fake_aqua_api.dart';
import 'package:aqua_communica/data/models.dart';
import 'package:aqua_communica/data/providers.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'licensed.dart';

/// The site save gets no answer: the server may or may not have saved it.
class _NoAnswerSiteFake extends FakeStaffApi {
  _NoAnswerSiteFake() : super(delay: Duration.zero);

  @override
  Future<CustomerSite> updateSite(
    String siteId, {
    required String name,
    String? location,
    required TankInfo tank,
  }) async {
    throw ApiError('No connection to the server.', offline: true);
  }
}

/// The device save fails with something that is not an API answer.
class _CrashingAssignFake extends FakeStaffApi {
  _CrashingAssignFake() : super(delay: Duration.zero);

  @override
  Future<SiteDevice> assignDevice(
    String siteId, {
    required String serialNumber,
    required String deviceType,
  }) async {
    throw StateError('unexpected');
  }
}

void main() {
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

  Future<void> boot(WidgetTester t, String email, StaffApi staff) async {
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

  testWidgets('an unconfirmed site edit closes and offers no retry', (t) async {
    await boot(t, 'dealer_executive@x.in', _NoAnswerSiteFake());
    await tap(t, find.text('Anil Kumar'));
    await tap(t, find.text('Home – overhead tank'));
    await tap(t, find.byKey(const Key('editSite')));
    expect(find.byKey(const Key('siteName')), findsOneWidget);
    await tap(t, find.byKey(const Key('dialogSave')));
    expect(find.textContaining('Could not confirm the save'), findsOneWidget);
    expect(find.byKey(const Key('siteName')), findsNothing);
    await done(t);
  });

  testWidgets('an unexpected error while assigning shows a message', (t) async {
    await boot(t, 'dealer@x.in', _CrashingAssignFake());
    await tap(t, find.text('Joseph Varghese'));
    await tap(t, find.text('New house'));
    await tap(t, find.byKey(const Key('assignDevice')));
    final serial = find.byKey(const Key('assignSerial'));
    await t.enterText(serial, 'SN-TX-9');
    await tap(t, find.byKey(const Key('dialogSave')));
    expect(t.takeException(), isNotNull); // reported, not swallowed
    expect(
      find.text('Something went wrong. Please try again.'),
      findsOneWidget,
    );
    expect(serial, findsOneWidget);
    await done(t);
  });
}
