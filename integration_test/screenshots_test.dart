// Screenshots of each screen, on a device or emulator, with demo data.
// Run: flutter drive --driver=test_driver/integration_test.dart \
//   --target=integration_test/screenshots_test.dart -d <device> --flavor customer
// Files go to $SCREENSHOT_DIR (default build/screenshots).
import 'package:aqua_communica/app.dart';
import 'package:aqua_communica/core/config.dart';
import 'package:aqua_communica/data/auth_repository.dart';
import 'package:aqua_communica/data/fake_aqua_api.dart';
import 'package:aqua_communica/data/providers.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';

import '../test/licensed.dart';

void main() {
  final binding = IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  Future<void> settle(WidgetTester t, [int seconds = 2]) async {
    for (var i = 0; i < seconds * 4; i++) {
      await t.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 250)),
      );
      await t.pump(const Duration(milliseconds: 50));
    }
  }

  Future<void> boot(WidgetTester t, AppFlavor flavor) async {
    // Android: the Flutter surface must be an image before screenshots work.
    await binding.convertFlutterSurfaceToImage();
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

  Future<void> shot(WidgetTester t, String name) async {
    await settle(t, 1);
    await binding.takeScreenshot(name);
  }

  Future<void> tapText(WidgetTester t, String text) async {
    await t.tap(find.text(text).last);
    await settle(t);
  }

  Future<void> tapKey(WidgetTester t, Key key) async {
    await t.tap(find.byKey(key));
    await settle(t);
  }

  testWidgets('customer screens', (t) async {
    await boot(t, AppFlavor.customer);
    await shot(t, '01_customer_login');
    await t.enterText(find.byKey(const Key('email')), 'customer@x.in');
    await tapKey(t, const Key('login'));
    await shot(t, '02_customer_otp');
    await t.enterText(find.byKey(const Key('otp')), '1234');
    await settle(t);
    await shot(t, '03_customer_tanks');
    await tapText(t, 'Home');
    await shot(t, '04_customer_home');
    await tapText(t, 'Alerts');
    await shot(t, '05_customer_alerts');
    await tapText(t, 'Account');
    await shot(t, '06_customer_account');
  });

  testWidgets('production screens', (t) async {
    await boot(t, AppFlavor.staff);
    await t.enterText(find.byKey(const Key('email')), 'production@x.in');
    await t.enterText(find.byKey(const Key('password')), 'pw');
    await tapKey(t, const Key('login'));
    await shot(t, '10_production_register');
    await tapKey(t, const Key('giveLife'));
    await shot(t, '11_production_give_life_types');
    await tapKey(t, const Key('type-gateway'));
    await shot(t, '12_production_give_life_nearby');
  });

  testWidgets('dealer screens', (t) async {
    await boot(t, AppFlavor.staff);
    await t.enterText(find.byKey(const Key('email')), 'dealer@x.in');
    await t.enterText(find.byKey(const Key('password')), 'pw');
    await tapKey(t, const Key('login'));
    await shot(t, '20_dealer_customers');
  });
}
