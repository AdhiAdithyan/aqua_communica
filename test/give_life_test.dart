import 'dart:convert';
import 'dart:typed_data';

import 'package:aqua_communica/ble/device_activation.dart';
import 'package:aqua_communica/core/api_error.dart';
import 'package:aqua_communica/data/auth_repository.dart';
import 'package:aqua_communica/data/given_devices.dart';
import 'package:aqua_communica/data/label_printer.dart';
import 'package:aqua_communica/data/providers.dart';
import 'package:aqua_communica/features/devices/register_device_screen.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

class _Repo extends FakeAuthRepository {
  final asked = <String>[];
  ApiError? error;

  @override
  Future<CreatedDevice> createDevice(String deviceType) {
    asked.add(deviceType);
    if (error != null) throw error!;
    return super.createDevice(deviceType);
  }
}

class _Printer implements LabelPrinter {
  final sent = <(String, String)>[];
  final pairedNow = <String>[];
  bool broken = false, refused = false, wrongPin = false;
  PrinterDevice? _chosen;

  @override
  bool get supported => true;
  @override
  Future<void> prepare() async {
    if (refused) throw const PrinterException('Not allowed', refused: true);
  }

  @override
  Future<List<PrinterDevice>> paired() async => const [
    PrinterDevice('00:11', 'Printer A'),
  ];
  @override
  Stream<PrinterDevice> search() => Stream.fromIterable(const [
    PrinterDevice('00:33', 'Headset'),
    PrinterDevice('00:22', 'Printer B', looksLikePrinter: true),
    PrinterDevice('00:11', 'Printer A'),
  ]);
  @override
  Future<void> pair(PrinterDevice p) async {
    pairedNow.add(p.name);
    if (wrongPin) throw const PrinterException('Wrong PIN');
  }

  @override
  Future<PrinterDevice?> get chosen async => _chosen;
  @override
  Future<void> choose(PrinterDevice p) async => _chosen = p;
  @override
  Future<void> send(PrinterDevice p, Uint8List bytes) async {
    if (broken) throw const PrinterException('Printer is off');
    sent.add((p.name, latin1.decode(bytes)));
  }
}

Future<_Printer> _open(
  WidgetTester t,
  _Repo repo,
  ActivationLink link, {
  GivenDeviceStore? store,
}) async {
  final printer = _Printer();
  t.view.physicalSize = const Size(1080, 4000);
  t.view.devicePixelRatio = 3;
  addTearDown(t.view.reset);
  await t.pumpWidget(
    ProviderScope(
      overrides: [
        authRepositoryProvider.overrideWithValue(repo),
        activationLinkProvider.overrideWithValue(link),
        labelPrinterProvider.overrideWithValue(printer),
        givenDeviceStoreProvider.overrideWithValue(
          store ?? MemoryGivenDeviceStore(),
        ),
      ],
      child: const MaterialApp(home: RegisterDeviceScreen()),
    ),
  );
  await t.tap(find.byKey(const Key('giveLife')));
  await t.pumpAndSettle();
  return printer;
}

Future<void> _tap(WidgetTester t, Finder f) async {
  await t.tap(f);
  await t.pumpAndSettle();
  // The simulated server and device answer within 2 s.
  await t.pump(const Duration(seconds: 1));
  await t.pump(const Duration(seconds: 1));
  await t.pumpAndSettle();
}

void main() {
  final create = find.byKey(const Key('createDevice'));
  bool enabled(WidgetTester t) =>
      t.widget<FilledButton>(create).onPressed != null;

  testWidgets('type, device, create: the device gets the new serial', (
    t,
  ) async {
    final repo = _Repo();
    await _open(t, repo, DummyActivationLink());
    expect(create, findsNothing);
    // Both repeater types share a Bluetooth name, so the app warns.
    final shared = find.textContaining('Other device types also use');
    await _tap(t, find.byKey(const Key('type-repeater_l1')));
    expect(shared, findsOneWidget);
    await _tap(t, find.text('Change type'));
    await _tap(t, find.byKey(const Key('type-gateway')));
    expect(shared, findsNothing);
    expect(find.textContaining('SILBTGW ·'), findsNWidgets(3));
    expect(enabled(t), isFalse); // no device chosen yet
    await _tap(t, find.textContaining('Strong signal'));
    await _tap(t, create);
    expect(repo.asked, ['gateway']);
    await _tap(t, find.byType(BackButton)); // printer page
    expect(find.text('On the device'), findsOneWidget);
    expect(find.text('SILBTGW0001'), findsOneWidget);
    // The finished device no longer shows as blank.
    await _tap(t, find.text('Next device'));
    expect(find.textContaining('SILBTGW ·'), findsNWidgets(2));
  });

  testWidgets('a failed write is sent again without a second number', (
    t,
  ) async {
    final repo = _Repo();
    await _open(t, repo, DummyActivationLink());
    await _tap(t, find.byKey(const Key('type-transmitter')));
    await _tap(t, find.textContaining('Weak signal'));
    await _tap(t, create);
    expect(find.textContaining('did not confirm'), findsOneWidget);
    expect(find.text('Change type'), findsNothing);

    // Leaving would lose the number: asks first.
    await _tap(t, find.byType(BackButton));
    expect(find.text('Leave without sending?'), findsOneWidget);
    await _tap(t, find.text('Stay'));

    await _tap(t, find.text('Send again'));
    await _tap(t, find.byType(BackButton)); // printer page
    expect(find.text('On the device'), findsOneWidget);
    expect(repo.asked, hasLength(1));
  });

  testWidgets('a refused create shows the server message', (t) async {
    final repo = _Repo()
      ..error = ApiError('No UID left for this device class.', status: 409);
    await _open(t, repo, DummyActivationLink());
    await _tap(t, find.byKey(const Key('type-receiver')));
    await _tap(t, find.textContaining('Strong signal'));
    await _tap(t, create);
    expect(find.text('No UID left for this device class.'), findsOneWidget);
    expect(find.text('3. New device'), findsNothing);
    expect(enabled(t), isTrue);
  });

  testWidgets('without a Bluetooth link no number is used up', (t) async {
    final repo = _Repo();
    await _open(t, repo, const UnavailableActivationLink());
    await _tap(t, find.byKey(const Key('type-receiver')));
    expect(find.textContaining('not available'), findsOneWidget);
    expect(enabled(t), isFalse);
    expect(repo.asked, isEmpty);
  });

  testWidgets('every finished device prints; the printer is asked once', (
    t,
  ) async {
    final printer = await _open(t, _Repo(), DummyActivationLink());
    await _tap(t, find.byKey(const Key('type-transmitter')));
    await _tap(t, find.textContaining('Strong signal'));
    await _tap(t, create);
    // Printer A is paired already: listed once, not again as found.
    expect(find.text('Printer A'), findsOneWidget);
    // The likely printer comes before other devices.
    expect(
      t.getTopLeft(find.text('Printer B')).dy,
      lessThan(t.getTopLeft(find.text('Headset')).dy),
    );
    printer.wrongPin = true;
    await _tap(t, find.text('Printer B'));
    expect(find.text('Wrong PIN'), findsOneWidget);
    expect(printer.sent, isEmpty);
    printer.wrongPin = false;
    await _tap(t, find.text('Printer B'));
    expect(printer.pairedNow, ['Printer B', 'Printer B']);
    expect(printer.sent.single.$1, 'Printer B');
    expect(printer.sent.single.$2, contains('SILBTTX0001'));
    expect(find.text('Sent to Printer B.'), findsOneWidget);

    await _tap(t, find.text('Next device'));
    await _tap(t, find.textContaining('Medium signal'));
    await _tap(t, create);
    expect(printer.sent, hasLength(2));
    expect(printer.sent.last.$2, contains('SILBTTX0002'));
  });

  testWidgets('a printer error leaves the device finished', (t) async {
    final repo = _Repo();
    final printer = await _open(t, repo, DummyActivationLink());
    printer
      ..broken = true
      .._chosen = const PrinterDevice('00:11', 'Printer A');
    await _tap(t, find.byKey(const Key('type-transmitter')));
    await _tap(t, find.textContaining('Strong signal'));
    await _tap(t, create);
    expect(find.text('Printer is off'), findsOneWidget);
    expect(find.text('On the device'), findsOneWidget);
    printer.broken = false;
    await _tap(t, find.byKey(const Key('printLabel')));
    expect(printer.sent, hasLength(1));
    expect(repo.asked, hasLength(1));
  });

  testWidgets('Bluetooth refused: offers the phone settings', (t) async {
    final printer = await _open(t, _Repo(), DummyActivationLink());
    printer.refused = true;
    await _tap(t, find.byKey(const Key('type-transmitter')));
    await _tap(t, find.textContaining('Strong signal'));
    await _tap(t, create);
    expect(find.text('Open settings'), findsOneWidget);
    await _tap(t, find.byType(BackButton));
    expect(find.text('On the device'), findsOneWidget);
  });

  testWidgets('completed devices: list, search, details, print', (t) async {
    final printer = await _open(t, _Repo(), DummyActivationLink());
    printer._chosen = const PrinterDevice('00:11', 'Printer A');
    await _tap(t, find.byKey(const Key('type-transmitter')));
    // This one fails: it must not be listed until it confirms.
    await _tap(t, find.textContaining('Weak signal'));
    await _tap(t, create);
    await _tap(t, find.byType(BackButton));
    await _tap(t, find.text('Leave'));
    await _tap(t, find.byKey(const Key('completedDevices')));
    expect(find.textContaining('No device has been set up'), findsOneWidget);
    await _tap(t, find.byType(BackButton));

    await _tap(t, find.byKey(const Key('giveLife')));
    await _tap(t, find.byKey(const Key('type-gateway')));
    await _tap(t, find.textContaining('Strong signal'));
    await _tap(t, create);
    await _tap(t, find.byType(BackButton));
    await _tap(t, find.byKey(const Key('completedDevices')));
    expect(find.textContaining('Gateway ·'), findsOneWidget);
    await t.enterText(find.byKey(const Key('searchDevices')), 'nothing');
    await t.pumpAndSettle();
    expect(find.textContaining('Gateway ·'), findsNothing);
    expect(find.text('No matching device.'), findsOneWidget);
    await t.enterText(find.byKey(const Key('searchDevices')), 'silbtgw0002');
    await t.pumpAndSettle();
    // By type, together with the search.
    await _tap(t, find.byKey(const Key('filter-transmitter')));
    expect(find.text('Transmitter (TX) (0)'), findsOneWidget);
    expect(find.textContaining('Gateway ·'), findsNothing);
    await _tap(t, find.text('Gateway (1)'));
    expect(find.textContaining('Gateway ·'), findsOneWidget);
    await _tap(t, find.textContaining('Gateway ·'));
    expect(find.text('4821'), findsOneWidget);
    await _tap(t, find.byKey(const Key('printLabel')));
    expect(printer.sent, hasLength(2));
  });

  group('label', () {
    GivenDevice device({String? uuid}) => GivenDevice(
      CreatedDevice(
        id: 42,
        deviceType: 'transmitter',
        serialNumber: 'TXDEC1620260001',
        uid: '10000001',
        secretCode: '4821',
        bluetoothName: 'SILBTTX0001',
        validFrom: '2026-12-16',
        validTo: '2031-12-16',
        uuid: uuid,
      ),
      DateTime(2026, 12, 16, 10, 30),
    );
    List<String> lines(GivenDevice g) => latin1
        .decode(labelBytes(g))
        .replaceAll(RegExp('\x1B@|\x1B[aEd][\x00-\x03]|\x1D![\x00-\x11]'), '')
        .split('\n');

    test('fits 2-inch paper: 32 characters a line', () {
      final l = lines(device(uuid: '123e4567-e89b-12d3-a456-426614174000'));
      expect(l.every((x) => x.length <= 32), isTrue, reason: l.join('\n'));
      expect(l.take(2), ['AQUA COMMUNICA', 'TXDEC1620260001']);
      expect(l, contains('Device UID              10000001'));
      expect(l, contains('Secret code                 4821'));
      expect(l, contains('Bluetooth name       SILBTTX0001'));
      expect(l, contains('Set on          2026-12-16 10:30'));
      expect(l.join(), contains('123e4567-e89b-12d3-a456-426614174000'));
    });

    test('no UUID row while the server sends none; storage keeps all', () {
      expect(lines(device()).join(), isNot(contains('UUID')));
      final copy = GivenDevice.fromJson(
        jsonDecode(jsonEncode(device(uuid: 'u').toJson())) as Map,
      );
      expect(deviceRows(copy), deviceRows(device(uuid: 'u')));
    });
  });
}
