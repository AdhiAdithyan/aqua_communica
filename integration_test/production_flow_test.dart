// On-device test of the production user (AQUA Staff app, role production):
// Register tab, Give Life To Device, Completed devices, Reset Device, logout.
// Runs on a real device or emulator with demo APIs. Bluetooth is replaced by
// the demo device link, and the label printer by a fake that always succeeds,
// because an emulator has no Bluetooth radio or printer.
//
// Run: flutter test integration_test/production_flow_test.dart -d <device> --flavor staff

import 'dart:typed_data';

import 'package:aqua_communica/app.dart';
import 'package:aqua_communica/features/devices/print_label.dart';
import 'package:aqua_communica/core/config.dart';
import 'package:aqua_communica/data/auth_repository.dart';
import 'package:aqua_communica/ble/device_activation.dart'
    show DummyActivationLink;
import 'package:aqua_communica/data/fake_aqua_api.dart';
import 'package:aqua_communica/data/label_printer.dart';
import 'package:aqua_communica/data/providers.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';

import '../test/licensed.dart';

/// A printer that accepts every job. Pairing and sending always succeed.
class _FakePrinter implements LabelPrinter {
  final sent = <String>[];
  PrinterDevice? _chosen;

  @override
  bool get supported => true;
  @override
  Future<void> prepare() async {}
  @override
  Future<List<PrinterDevice>> paired() async => const [
    PrinterDevice('00:11', 'Printer A'),
  ];
  @override
  Stream<PrinterDevice> search() => const Stream.empty();
  @override
  Future<void> pair(PrinterDevice p) async {}
  @override
  Future<PrinterDevice?> get chosen async => _chosen;
  @override
  Future<void> choose(PrinterDevice p) async => _chosen = p;
  @override
  Future<void> send(PrinterDevice p, Uint8List bytes) async => sent.add(p.name);
}

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  /// Lets the demo calls (250–300 ms) finish in real time.
  Future<void> settle(WidgetTester t, [int seconds = 2]) async {
    for (var i = 0; i < seconds * 4; i++) {
      await t.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 250)),
      );
      await t.pump(const Duration(milliseconds: 50));
    }
  }

  /// Waits up to 15 s (real time) for [finder] to show: the demo scan is slow.
  Future<void> waitFor(WidgetTester t, Finder finder) async {
    for (var i = 0; i < 60 && finder.evaluate().isEmpty; i++) {
      await t.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 250)),
      );
      await t.pump(const Duration(milliseconds: 50));
    }
  }

  Future<void> tapKey(WidgetTester t, Key key) async {
    await t.tap(find.byKey(key));
    await settle(t);
  }

  Future<void> tapText(WidgetTester t, String text) async {
    await waitFor(t, find.text(text));
    final target = find.text(text).last;
    // Scroll it up first: near the bottom it can sit under the footer.
    if (find
        .ancestor(of: target, matching: find.byType(Scrollable))
        .evaluate()
        .isNotEmpty) {
      await t.ensureVisible(target);
      await settle(t, 1);
    }
    await t.tap(target);
    await settle(t);
  }

  Future<void> boot(WidgetTester t) async {
    await t.pumpWidget(
      ProviderScope(
        overrides: [
          flavorProvider.overrideWithValue(AppFlavor.staff),
          ...licensed,
          authRepositoryProvider.overrideWithValue(FakeAuthRepository()),
          aquaApiProvider.overrideWithValue(FakeAquaApi(clock: DateTime.now)),
          // Demo devices instead of Bluetooth; a fake printer instead of paper.
          activationLinkProvider.overrideWithValue(DummyActivationLink()),
          labelPrinterProvider.overrideWithValue(_FakePrinter()),
        ],
        child: const AquaApp(),
      ),
    );
    await settle(t);
  }

  /// The serial number on the "3. New device" step: YYYYMM + GW + 8 digits,
  /// the 16-character format the server and the demo both use.
  String serialOnScreen(WidgetTester t) {
    final re = RegExp(r'\d{6}GW\d{8}');
    final texts = [
      ...t.widgetList<Text>(find.byType(Text)).map((x) => x.data ?? ''),
      ...t
          .widgetList<SelectableText>(find.byType(SelectableText))
          .map((x) => x.data ?? ''),
    ];
    final found = [for (final x in texts) ?re.stringMatch(x)];
    expect(found, hasLength(1), reason: 'serial number on screen');
    return found.single;
  }

  testWidgets('production: sign in, Register tab has no manual entry', (
    t,
  ) async {
    await boot(t);
    await t.enterText(find.byKey(const Key('email')), 'production@x.in');
    await t.enterText(find.byKey(const Key('password')), 'pw');
    await tapKey(t, const Key('login'));

    // No OTP for staff: straight into the app.
    expect(find.text('Verify login'), findsNothing);
    expect(find.text('Register device'), findsOneWidget);
    expect(find.text('Tanks'), findsNothing);
    expect(find.text('Alerts'), findsNothing);
    expect(find.byKey(const Key('giveLife')), findsOneWidget);
    expect(find.byType(TextFormField), findsNothing);
    expect(t.takeException(), isNull);
  });

  testWidgets('production: give life, see it completed, reset it, log out', (
    t,
  ) async {
    await boot(t);
    await t.enterText(find.byKey(const Key('email')), 'production@x.in');
    await t.enterText(find.byKey(const Key('password')), 'pw');
    await tapKey(t, const Key('login'));

    // Give Life To Device: type, nearby device, create.
    await tapKey(t, const Key('giveLife'));
    expect(find.text('1. Device type'), findsOneWidget);
    await tapKey(t, const Key('type-gateway'));
    await waitFor(t, find.textContaining('Strong signal'));
    await t.tap(find.textContaining('Strong signal').first);
    await settle(t);
    await tapKey(t, const Key('createDevice'));
    await waitFor(t, find.text('On the device'));
    expect(find.text('3. New device'), findsOneWidget);

    final serial = serialOnScreen(t);
    expect(serial, hasLength(16));
    expect(serial.substring(6, 8), 'GW');
    expect(t.takeException(), isNull);

    // Wait until the write and the report are done: Back is blocked while
    // Give Life is busy, and it is only then that the label appears.
    await waitFor(t, find.byType(PrintLabel));
    await settle(t);
    expect(find.byType(PrintLabel), findsOneWidget);

    // Back to the list: the new device is in Completed devices.
    await t.tap(find.byType(BackButton));
    await settle(t);
    await tapKey(t, const Key('completedDevices'));
    await t.enterText(find.byKey(const Key('searchDevices')), serial);
    await settle(t, 1);
    expect(find.text(serial), findsWidgets);

    // Reset Device: find by serial, then reset with confirmation.
    await t.tap(find.byType(BackButton));
    await settle(t);
    await tapKey(t, const Key('resetDevice'));
    await t.enterText(
      find.byKey(const Key('serialNumber')),
      serial.toLowerCase(),
    );
    await tapKey(t, const Key('findDevice'));
    expect(find.byKey(const Key('runAction')), findsOneWidget);
    // The find runs a Bluetooth scan after the server answer; wait until it
    // is done (Scan again is shown only when no scan is running).
    await waitFor(t, find.textContaining('Scan again'));
    await settle(t, 1);
    // Blank units nearby (SILGW, no number) are listed too, so the screen does
    // not pick the registered one by itself: choose it by its numbered name.
    final registered = find.byWidgetPredicate(
      (w) => w is Text && RegExp(r'^SILGW\d{4} · ').hasMatch(w.data ?? ''),
    );
    if (registered.evaluate().isNotEmpty) {
      await t.tap(registered.first);
      await settle(t);
    }
    // The button sits below the fold with the keyboard open: bring it up,
    // and fail with a reason if no device was found nearby (disabled).
    await t.ensureVisible(find.byKey(const Key('runAction')));
    await settle(t);
    expect(
      t.widget<FilledButton>(find.byKey(const Key('runAction'))).onPressed,
      isNotNull,
      reason: 'Reset: the registered device was not found nearby',
    );
    await tapKey(t, const Key('runAction'));
    await waitFor(t, find.byKey(const Key('confirm')));
    await tapKey(t, const Key('confirm'));
    await waitFor(t, find.textContaining('cleared and unregistered'));
    expect(find.textContaining('cleared and unregistered'), findsOneWidget);
    expect(t.takeException(), isNull);

    // Log out from Account.
    await t.tap(find.byType(BackButton));
    await settle(t);
    await tapText(t, 'Account');
    // Account is a lazy ListView: Log out is built only once scrolled to.
    await t.scrollUntilVisible(
      find.text('Log out'),
      300,
      scrollable: find.byType(Scrollable).first,
    );
    await tapText(t, 'Log out');
    await tapText(t, 'Log out'); // dialog button
    expect(find.byKey(const Key('login')), findsOneWidget);
    expect(t.takeException(), isNull);
  });
}
