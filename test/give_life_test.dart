import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:aqua_communica/ble/device_activation.dart';
import 'package:aqua_communica/ble/device_mapping.dart'
    show DeviceMismatch, MappingException;
import 'package:aqua_communica/core/api_error.dart';
import 'package:aqua_communica/data/auth_repository.dart';
import 'package:aqua_communica/data/given_devices.dart';
import 'package:aqua_communica/data/models.dart';
import 'package:aqua_communica/data/label_printer.dart';
import 'package:aqua_communica/data/providers.dart';
import 'package:aqua_communica/features/devices/device_service_screen.dart';
import 'package:aqua_communica/features/devices/give_life_screen.dart';
import 'package:aqua_communica/features/devices/register_device_screen.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

/// In-memory number waiting for a device (A-13).
class _PendingCreate extends PendingCreateStore {
  CreatedDevice? value;

  @override
  Future<void> put(CreatedDevice c) async => value = c;

  @override
  Future<CreatedDevice?> get() async => value;

  @override
  Future<void> remove() async => value = null;
}

/// In-memory unsent reports (A-12). The real store uses secure storage.
class _PendingStore extends PendingReportStore {
  final list = <PendingReport>[];

  @override
  Future<void> add(PendingReport p) async => list.add(p);

  @override
  Future<void> remove(String serial) async =>
      list.removeWhere((p) => p.serial == serial);

  @override
  Future<List<PendingReport>> all() async => [...list];
}

/// Records how many unsent reports were on the phone when the report was sent.
class _SeenAtSend extends _Repo {
  _SeenAtSend(this.pending);
  final _PendingStore pending;
  int? seenAtSend;

  @override
  Future<RegistrationReply> reportRegistration({
    required String serialNumber,
    required String deviceType,
    required bool success,
    required String email,
  }) {
    seenAtSend = pending.list.length;
    return super.reportRegistration(
      serialNumber: serialNumber,
      deviceType: deviceType,
      success: success,
      email: email,
    );
  }
}

class _Repo extends FakeAuthRepository {
  /// When set, the success report answers as for a reset number (A-10).
  bool resetOnReport = false;
  int reports = 0;
  final asked = <String>[], reset = <String>[];
  final previousSerials = <String?>[];
  final replaced = <String?>[];
  final replacedAt = <String>[];
  ApiError? error, resetError, replaceError, detailsError;
  RegisteredDevice? details;

  @override
  Future<RegistrationReply> reportRegistration({
    required String serialNumber,
    required String deviceType,
    required bool success,
    required String email,
  }) async {
    reports++;
    if (resetOnReport && success) {
      return const RegistrationReply(reset: true);
    }
    return super.reportRegistration(
      serialNumber: serialNumber,
      deviceType: deviceType,
      success: success,
      email: email,
    );
  }

  @override
  Future<CreatedDevice> createDevice(
    String deviceType, {
    CreatedDevice? previous,
    String? previousSerial,
  }) {
    asked.add(deviceType);
    previousSerials.add(previousSerial);
    replaced.add(previous?.serialNumber);
    if (error != null) throw error!;
    return super.createDevice(
      deviceType,
      previous: previous,
      previousSerial: previousSerial,
    );
  }

  @override
  Future<RegisteredDevice> deviceDetails(String serialNumber) {
    if (detailsError != null) throw detailsError!;
    if (details != null) return Future.value(details);
    return super.deviceDetails(serialNumber);
  }

  @override
  Future<void> deviceReplaced(
    CreatedDevice identity,
    String address, {
    String? oldUnit,
  }) {
    if (replaceError != null) throw replaceError!;
    replacedAt.add(address);
    return super.deviceReplaced(identity, address, oldUnit: oldUnit);
  }

  @override
  Future<void> resetDevice(CreatedDevice identity, {bool deadOrLost = false}) {
    if (resetError != null) throw resetError!;
    reset.add(identity.serialNumber);
    return super.resetDevice(identity);
  }
}

/// A unit whose two copies differ (A-7): the check names no number.
class _TwoNumbers extends DummyActivationLink {
  @override
  Future<CreatedDevice?> readIdentity(NearbyDevice device) async {
    throw const DeviceMismatch();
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

/// Answers with another device's details once [wrong] is set.
class _WrongDevice extends DummyActivationLink {
  bool wrong = false;
  int clears = 0;

  @override
  Future<CreatedDevice?> readIdentity(NearbyDevice device) async {
    final held = await super.readIdentity(device);
    return !wrong || held == null
        ? held
        : CreatedDevice.fromJson({...held.toJson(), 'sl_no': 'OTHER1'});
  }

  @override
  Future<void> clearIdentity(NearbyDevice device, {CreatedDevice? identity}) {
    clears++;
    return super.clearIdentity(device, identity: identity);
  }
}

/// Each scan waits for its own answer, so a test can finish them in any order.
class _ScanLink extends DummyActivationLink {
  _ScanLink(this.scans);
  final List<Completer<List<NearbyDevice>>> scans;

  @override
  Future<List<NearbyDevice>> scan(String bluetoothName) {
    final c = Completer<List<NearbyDevice>>();
    scans.add(c);
    return c.future;
  }
}

/// The device confirms the write, then does not show up again for the read-back.
class _LostReadBack extends DummyActivationLink {
  int writes = 0;

  @override
  Future<void> writeIdentity(NearbyDevice device, CreatedDevice identity) {
    writes++;
    return super.writeIdentity(device, identity);
  }

  @override
  Future<List<NearbyDevice>> scan(String bluetoothName) async =>
      writes > 0 ? const [] : super.scan(bluetoothName);
}

/// The first write lands on the device, but its answer is lost: the device
/// holds the details although the app saw no confirmation.
class _LandedWrite extends DummyActivationLink {
  int writes = 0;
  String? landedAt;
  CreatedDevice? landed;

  /// The second write (the Replace one) lands on its device, then loses its
  /// answer: the device reads back the details, the app saw no confirmation.
  @override
  Future<void> writeIdentity(
    NearbyDevice device,
    CreatedDevice identity,
  ) async {
    writes++;
    if (writes != 2) return super.writeIdentity(device, identity);
    landedAt = device.address;
    landed = identity;
    throw const MappingException('The device did not confirm. Send again.');
  }

  @override
  Future<CreatedDevice?> readIdentity(NearbyDevice device) async =>
      device.address == landedAt ? landed : super.readIdentity(device);
}

/// The device whose address ends with [stuck] cannot be cleared.
class _StuckDevice extends DummyActivationLink {
  String? stuck;

  @override
  Future<void> clearIdentity(NearbyDevice device, {CreatedDevice? identity}) {
    if (stuck != null && device.address.endsWith(stuck!)) {
      throw const MappingException('No answer.');
    }
    return super.clearIdentity(device, identity: identity);
  }
}

/// A Gateway whose FR still holds another number after the first clear (A-6).
class _SplitUnit extends DummyActivationLink {
  CreatedDevice? copy;

  @override
  Future<CreatedDevice?> readIdentity(NearbyDevice device) async =>
      await super.readIdentity(device) ?? copy;

  @override
  Future<void> clearIdentity(
    NearbyDevice device, {
    CreatedDevice? identity,
  }) async {
    if (copy != null) {
      // The second clear: the FR copy goes, when it is the one asked for.
      if (identity?.serialNumber == copy!.serialNumber) copy = null;
      return;
    }
    // The own copy goes; the FR copy stays.
    final held = await super.readIdentity(device);
    await super.clearIdentity(device, identity: identity);
    if (held != null) copy = _frCopy;
  }
}

final _frCopy = CreatedDevice(
  id: 2,
  deviceType: 'gateway',
  serialNumber: '202611GW00000099',
  uid: '40000099',
  secretCode:
      '0123456789ABCDEF0123456789ABCDEF0123456789ABCDEF0123456789ABCDEF',
  bluetoothName: 'SILGW0099',
  validFrom: '2026-11-12',
  validTo: '2031-11-12',
  encUid: '1B9E97AF',
  proof: '0123456789ABCDEF01234567',
);

/// A signed-in user: a finished device's report goes to this email.
final _signedInUser = AppUser(
  id: 1,
  email: 'staff@example.com',
  firstName: 'Test',
  lastName: 'Staff',
  role: UserRole.production,
);

Future<_Printer> _open(
  WidgetTester t,
  _Repo repo,
  ActivationLink link, {
  GivenDeviceStore? store,
  AppUser? user,
  bool signedIn = true,
  _PendingCreate? pendingCreate,
}) async {
  final printer = _Printer();
  t.view.physicalSize = const Size(1080, 6000);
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
        pendingReplaceStoreProvider.overrideWithValue(
          MemoryPendingReplaceStore(),
        ),
        pendingReportStoreProvider.overrideWithValue(_PendingStore()),
        pendingCreateStoreProvider.overrideWithValue(
          pendingCreate ?? _PendingCreate(),
        ),
        currentUserProvider.overrideWith(
          (ref) => signedIn ? (user ?? _signedInUser) : null,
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
  // The simulated server and device answer within 6 s.
  for (var i = 0; i < 6; i++) {
    await t.pump(const Duration(seconds: 1));
  }
  await t.pumpAndSettle();
}

Future<void> _pickNumbered(WidgetTester t) async {
  // Blank units of the type are listed too: the numbered one is the target.
  final numbered = find.textContaining('SILGW0001 ·');
  if (numbered.evaluate().isNotEmpty) await _tap(t, numbered.first);
}

void main() {
  final create = find.byKey(const Key('createDevice'));
  bool enabled(WidgetTester t) =>
      t.widget<FilledButton>(create).onPressed != null;

  testWidgets('A-16: a reset forgets the unfinished number kept on the phone', (t) async {
    final repo = _Repo(); final link = DummyActivationLink(); final kept = _PendingCreate();
    final gw = (await t.runAsync(() async { final d = await repo.createDevice('gateway');
      await link.writeIdentity((await link.scan('SILGW')).first, d); return d; }))!;
    kept.value = gw;
    await _open(t, repo, link, pendingCreate: kept);
    await _tap(t, find.byType(BackButton));
    await _tap(t, find.byKey(const Key('resetDevice')));
    await t.enterText(find.byKey(const Key('serialNumber')), gw.serialNumber);
    await _tap(t, find.byKey(const Key('findDevice')));
    await _pickNumbered(t);
    await _tap(t, find.byKey(const Key('runAction')));
    await _tap(t, find.byKey(const Key('confirm')));
    expect(repo.reset, [gw.serialNumber]);
    expect(kept.value, isNull);
  });

  testWidgets('A-2: a dead or lost unit is ended without Bluetooth', (t) async {
    final repo = _Repo(); final kept = _PendingCreate();
    final gw = (await t.runAsync(() => repo.createDevice('gateway')))!;
    kept.value = gw;
    await _open(t, repo, DummyActivationLink(), pendingCreate: kept);
    await _tap(t, find.byType(BackButton));
    await _tap(t, find.byKey(const Key('resetDevice')));
    await t.enterText(find.byKey(const Key('serialNumber')), gw.serialNumber);
    await _tap(t, find.byKey(const Key('findDevice')));
    await _tap(t, find.byKey(const Key('deadOrLost')));
    expect(repo.reset, isEmpty);
    await _tap(t, find.byKey(const Key('confirm')));
    expect(repo.reset, [gw.serialNumber]);
    expect(kept.value, isNull);
    expect(find.textContaining('was not cleared'), findsOneWidget);
  });

  testWidgets('type, device, create: the device gets the new serial', (
    t,
  ) async {
    final repo = _Repo();
    await _open(t, repo, DummyActivationLink(), user: _signedInUser);
    expect(create, findsNothing);
    // One repeater type (server migration 0037): its name is not shared.
    final shared = find.textContaining('Other device types also use');
    await _tap(t, find.byKey(const Key('type-repeater')));
    expect(shared, findsNothing);
    await _tap(t, find.text('Change type'));
    await _tap(t, find.byKey(const Key('type-gateway')));
    expect(shared, findsNothing);
    expect(find.textContaining('SILGW ·'), findsNWidgets(3));
    expect(enabled(t), isFalse); // no device chosen yet
    await _tap(t, find.textContaining('Strong signal'));
    await _tap(t, create);
    expect(repo.asked, ['gateway']);
    expect(find.text('On the device'), findsOneWidget);
    expect(find.text('SILGW0001'), findsOneWidget);
    // The finished device no longer shows as blank.
    await _tap(t, find.text('Next device'));
    expect(find.textContaining('SILGW ·'), findsNWidgets(2));
  });

  testWidgets('A-10: a report for a reset number is dropped, not kept', (
    t,
  ) async {
    final repo = _Repo()..resetOnReport = true;
    t.view.physicalSize = const Size(1080, 6000);
    t.view.devicePixelRatio = 3;
    addTearDown(t.view.reset);
    final store = MemoryGivenDeviceStore();
    await t.pumpWidget(
      ProviderScope(
        overrides: [
          authRepositoryProvider.overrideWithValue(repo),
          activationLinkProvider.overrideWithValue(DummyActivationLink()),
          labelPrinterProvider.overrideWithValue(_Printer()),
          givenDeviceStoreProvider.overrideWithValue(store),
          pendingReportStoreProvider.overrideWithValue(_PendingStore()),
          pendingCreateStoreProvider.overrideWithValue(_PendingCreate()),
          currentUserProvider.overrideWith((ref) => _signedInUser),
        ],
        child: const MaterialApp(home: GiveLifeScreen()),
      ),
    );
    await t.pumpAndSettle();
    await _tap(t, find.byKey(const Key('type-gateway')));
    await _tap(t, find.textContaining('Strong signal').first);
    await _tap(t, create);
    expect(repo.reports, 1);
    expect(find.textContaining('was reset on the server'), findsOneWidget);
    expect(find.textContaining('did not get the report'), findsNothing);
  });

  testWidgets('A-12: the success report is kept on the phone before it is sent', (
    t,
  ) async {
    final pending = _PendingStore();
    final repo = _SeenAtSend(pending);
    t.view.physicalSize = const Size(1080, 6000);
    t.view.devicePixelRatio = 3;
    addTearDown(t.view.reset);
    await t.pumpWidget(
      ProviderScope(
        overrides: [
          authRepositoryProvider.overrideWithValue(repo),
          activationLinkProvider.overrideWithValue(DummyActivationLink()),
          labelPrinterProvider.overrideWithValue(_Printer()),
          givenDeviceStoreProvider.overrideWithValue(MemoryGivenDeviceStore()),
          pendingReportStoreProvider.overrideWithValue(pending),
          pendingCreateStoreProvider.overrideWithValue(_PendingCreate()),
          currentUserProvider.overrideWith((ref) => _signedInUser),
        ],
        child: const MaterialApp(home: GiveLifeScreen()),
      ),
    );
    await t.pumpAndSettle();
    await _tap(t, find.byKey(const Key('type-gateway')));
    await _tap(t, find.textContaining('Strong signal').first);
    await _tap(t, create);
    expect(repo.seenAtSend, 1);
    // The server accepted it, so the phone no longer keeps it.
    expect(pending.list, isEmpty);
  });

  testWidgets('A-13: a number made on an earlier visit is written, not replaced', (
    t,
  ) async {
    final repo = _Repo();
    final link = DummyActivationLink();
    final store = MemoryGivenDeviceStore();
    final pendingCreate = _PendingCreate();
    final made = (await t.runAsync(() => repo.createDevice('gateway')))!;
    pendingCreate.value = made;
    await _open(
      t,
      repo,
      link,
      store: store,
      pendingCreate: pendingCreate,
    );
    expect(find.textContaining('was made on an earlier visit'), findsOneWidget);
    await _tap(t, find.text('Scan again'));
    await _tap(t, find.textContaining('Strong signal'));
    await _tap(t, create);
    // Only the create made above: the number on the phone is written.
    expect(repo.asked, ['gateway']);
    expect(pendingCreate.value, isNull);
    expect((await store.all()).single.identity.serialNumber, made.serialNumber);
  });

  testWidgets('A-14: a device holding a reset number is cleared and gets a new one', (
    t,
  ) async {
    final repo = _Repo();
    final link = DummyActivationLink();
    final store = MemoryGivenDeviceStore();
    await _open(t, repo, link, store: store);
    await _tap(t, find.byKey(const Key('type-gateway')));
    await _tap(t, find.textContaining('Strong signal'));
    await _tap(t, create);
    expect(repo.asked, hasLength(1));

    // The server now marks the number held by the device as reset.
    repo.detailsError = ApiError(
      'This number was reset. Give the device a new number with Give Life.',
      status: 404,
      code: 'device_reset',
    );
    await _tap(t, find.text('Next device'));
    await _tap(t, find.textContaining('SILGW0001 ·'));
    await _tap(t, create);
    expect(find.textContaining('This number was reset'), findsWidgets);
    expect(repo.asked, hasLength(2));
    expect(find.textContaining('did not'), findsNothing);
    expect(await store.all(), hasLength(2));
  });

  testWidgets('A-15: a reset on a device with an owner says what to do', (t) async {
    final repo = _Repo()
      ..details = const RegisteredDevice(null, assigned: true, canReset: false);
    t.view.physicalSize = const Size(1080, 6000);
    t.view.devicePixelRatio = 3;
    addTearDown(t.view.reset);
    await t.pumpWidget(
      ProviderScope(
        overrides: [
          authRepositoryProvider.overrideWithValue(repo),
          activationLinkProvider.overrideWithValue(DummyActivationLink()),
          labelPrinterProvider.overrideWithValue(_Printer()),
          givenDeviceStoreProvider.overrideWithValue(MemoryGivenDeviceStore()),
          currentUserProvider.overrideWith((ref) => _signedInUser),
        ],
        child: const MaterialApp(
          home: DeviceServiceScreen(DeviceAction.reset),
        ),
      ),
    );
    await t.pumpAndSettle();
    await t.enterText(
      find.byKey(const Key('serialNumber')),
      '202612GW00000009',
    );
    await _tap(t, find.byKey(const Key('findDevice')));
    expect(find.textContaining('Ask the server admin'), findsOneWidget);
    expect(repo.reset, isEmpty);
  });

  testWidgets('A-17: a malformed serial is refused before the server is asked', (
    t,
  ) async {
    final repo = _Repo()..detailsError = ApiError('Not registered.', status: 404);
    await _open(t, repo, DummyActivationLink(), signedIn: true);
    await _tap(t, find.byType(BackButton));
    await _tap(t, find.byKey(const Key('resetDevice')));
    await t.enterText(find.byKey(const Key('serialNumber')), 'GW123');
    await _tap(t, find.byKey(const Key('findDevice')));
    expect(find.textContaining('16 characters'), findsOneWidget);
    expect(find.text('Not registered.'), findsNothing);
  });

  testWidgets('A-28: the demo refuses a reset number and repeats a report', (t) async {
    final repo = FakeAuthRepository();
    final gw = (await t.runAsync(() => repo.createDevice('gateway')))!;
    await t.runAsync(() => repo.resetDevice(gw));
    final err = await t.runAsync(
      () => repo.deviceDetails(gw.serialNumber).then<Object?>((_) => null, onError: (Object e) => e),
    );
    expect(err, isA<ApiError>());
    expect((err as ApiError).code, 'device_reset');

    final made = (await t.runAsync(() => repo.createDevice('gateway')))!;
    final first = (await t.runAsync(() => repo.reportRegistration(
          serialNumber: made.serialNumber,
          deviceType: 'gateway',
          success: true,
          email: 'a@b.c',
        )))!;
    final second = (await t.runAsync(() => repo.reportRegistration(
          serialNumber: made.serialNumber,
          deviceType: 'gateway',
          success: true,
          email: 'a@b.c',
        )))!;
    expect(first.repeat, isFalse);
    expect(second.repeat, isTrue);
    final reset = (await t.runAsync(() => repo.reportRegistration(
          serialNumber: gw.serialNumber,
          deviceType: 'gateway',
          success: true,
          email: 'a@b.c',
        )))!;
    expect(reset.reset, isTrue);
  });

  testWidgets('A-27: demo UIDs start with the type digit, 8 digits', (t) async {
    final repo = FakeAuthRepository();
    final gw = (await t.runAsync(() => repo.createDevice('gateway')))!;
    final rx = (await t.runAsync(() => repo.createDevice('receiver')))!;
    expect(gw.uid, matches(RegExp(r'^4\d{7}$')));
    expect(rx.uid, matches(RegExp(r'^5\d{7}$')));
  });

  testWidgets('A-1: Next device does not send the old serial again', (t) async {
    final repo = _Repo();
    t.view.physicalSize = const Size(1080, 6000);
    t.view.devicePixelRatio = 3;
    addTearDown(t.view.reset);
    await t.pumpWidget(
      ProviderScope(
        overrides: [
          authRepositoryProvider.overrideWithValue(repo),
          activationLinkProvider.overrideWithValue(DummyActivationLink()),
          labelPrinterProvider.overrideWithValue(_Printer()),
          givenDeviceStoreProvider.overrideWithValue(MemoryGivenDeviceStore()),
          pendingReportStoreProvider.overrideWithValue(_PendingStore()),
          pendingCreateStoreProvider.overrideWithValue(_PendingCreate()),
          currentUserProvider.overrideWith((ref) => _signedInUser),
        ],
        child: const MaterialApp(
          home: GiveLifeScreen(previousSerial: 'OLD1'),
        ),
      ),
    );
    await t.pumpAndSettle();
    await _tap(t, find.byKey(const Key('type-gateway')));
    await _tap(t, find.textContaining('Strong signal').first);
    await _tap(t, create);
    expect(repo.previousSerials, ['OLD1']);
    // The next device is a new one: the old serial is not sent again.
    await _tap(t, find.text('Next device'));
    // A blank device of the type (the given one now shows its own name).
    await _tap(t, find.textContaining('SILGW ·').first);
    expect(enabled(t), isTrue);
    await _tap(t, create);
    expect(repo.previousSerials, ['OLD1', null]);
  });

  testWidgets('A-7/A3: a number not yet cleared: the text says to clear it', (
    t,
  ) async {
    await _open(t, _Repo(), _TwoNumbers(), user: _signedInUser);
    await _tap(t, find.byKey(const Key('type-gateway')));
    await _tap(t, find.textContaining('Strong signal'));
    await _tap(t, create);
    expect(
      find.textContaining('a number that is not yet cleared'),
      findsOneWidget,
    );
    expect(find.textContaining('Tell the support team'), findsOneWidget);
  });

  testWidgets('an older scan of the same type does not overwrite a newer one', (
    t,
  ) async {
    final scans = <Completer<List<NearbyDevice>>>[];
    await _open(t, _Repo(), _ScanLink(scans), user: _signedInUser);
    await t.tap(find.byKey(const Key('type-gateway')));
    await t.pump();
    await t.tap(find.text('Change type'));
    await t.pump();
    await t.tap(find.byKey(const Key('type-gateway')));
    await t.pump();
    expect(scans, hasLength(2));
    scans[1].complete([
      const NearbyDevice(address: 'AA:02', name: 'SILGW0002', rssi: -40),
    ]);
    await t.pump();
    scans[0].complete([
      const NearbyDevice(address: 'AA:01', name: 'SILGW0001', rssi: -60),
    ]);
    await t.pump();
    expect(find.textContaining('SILGW0002'), findsOneWidget);
    expect(find.textContaining('SILGW0001'), findsNothing);
  });

  testWidgets('a failed write is sent again without a second number', (
    t,
  ) async {
    final repo = _Repo();
    await _open(t, repo, DummyActivationLink(), signedIn: false);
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

  testWidgets('an unclear create is never sent again from this screen', (
    t,
  ) async {
    final repo = _Repo()
      ..error = ApiError('No connection to the server.', offline: true);
    await _open(t, repo, DummyActivationLink());
    await _tap(t, find.byKey(const Key('type-receiver')));
    await _tap(t, find.textContaining('Strong signal'));
    await _tap(t, create);
    expect(repo.asked, ['receiver']);
    expect(find.textContaining('will not create another'), findsOneWidget);
    expect(find.text('Create not allowed'), findsOneWidget);
    expect(enabled(t), isFalse);
    // Retry the server-side repeat: the button stays off, nothing is sent.
    repo.error = null;
    await _tap(t, create);
    expect(repo.asked, ['receiver']);
    expect(find.text('On the device'), findsNothing);
  });

  testWidgets('a confirmed write is never reported as an unused number', (
    t,
  ) async {
    final repo = _Repo();
    await _open(t, repo, _LostReadBack());
    await _tap(t, find.byKey(const Key('type-receiver')));
    await _tap(t, find.textContaining('Strong signal'));
    await _tap(t, create);
    // Kept, not removed: the screen offers to write it again, no new number.
    expect(find.textContaining('was not used and is removed'), findsNothing);
    expect(find.text('Send again'), findsOneWidget);
    expect(find.textContaining('did not show its new name'), findsOneWidget);
    expect(repo.asked, ['receiver']);
  });

  testWidgets('a refused create (4xx) may be sent again', (t) async {
    final repo = _Repo()..error = ApiError('Field error.', status: 400);
    await _open(t, repo, DummyActivationLink());
    await _tap(t, find.byKey(const Key('type-receiver')));
    await _tap(t, find.textContaining('Strong signal'));
    await _tap(t, create);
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

  testWidgets('prints only on a tap; the printer is asked once', (t) async {
    final printer = await _open(
      t,
      _Repo(),
      DummyActivationLink(),
      user: _signedInUser,
    );
    await _tap(t, find.byKey(const Key('type-transmitter')));
    await _tap(t, find.textContaining('Strong signal'));
    await _tap(t, create);
    expect(find.text('On the device'), findsOneWidget);
    expect(printer.sent, isEmpty);
    await _tap(t, find.byKey(const Key('printLabel')));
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
    expect(printer.sent.single.$2, contains('SILTX0001'));
    expect(find.text('Sent to Printer B.'), findsOneWidget);

    await _tap(t, find.text('Next device'));
    await _tap(t, find.textContaining('Medium signal'));
    await _tap(t, create);
    expect(printer.sent, hasLength(1));
    await _tap(t, find.byKey(const Key('printLabel')));
    expect(printer.sent, hasLength(2));
    expect(printer.sent.last.$2, contains('SILTX0002'));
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
    await _tap(t, find.byKey(const Key('printLabel')));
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
    await _tap(t, find.byKey(const Key('printLabel')));
    expect(find.text('Open settings'), findsOneWidget);
    await _tap(t, find.byType(BackButton));
    expect(find.text('On the device'), findsOneWidget);
  });

  testWidgets('completed devices: list, search, details, print', (t) async {
    final printer = await _open(t, _Repo(), DummyActivationLink());
    printer._chosen = const PrinterDevice('00:11', 'Printer A');
    await _tap(t, find.byKey(const Key('type-transmitter')));
    // This one fails: it must not be listed until it confirms. Its unused
    // number is removed, so leaving needs no confirmation.
    await _tap(t, find.textContaining('Weak signal'));
    await _tap(t, create);
    await _tap(t, find.byType(BackButton));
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
    await t.enterText(find.byKey(const Key('searchDevices')), 'silgw0002');
    await t.pumpAndSettle();
    // By type, together with the search.
    await _tap(t, find.byKey(const Key('filter-transmitter')));
    expect(find.text('Transmitter (TX) (0)'), findsOneWidget);
    expect(find.textContaining('Gateway ·'), findsNothing);
    await _tap(t, find.text('Gateway (1)'));
    expect(find.textContaining('Gateway ·'), findsOneWidget);
    await _tap(t, find.textContaining('Gateway ·'));
    expect(
      find.text(
        '0123456789ABCDEF0123456789ABCDEF0123456789ABCDEF0123456789ABCDEF',
      ),
      findsOneWidget,
    );
    await _tap(t, find.byKey(const Key('printLabel')));
    expect(printer.sent, hasLength(1));
  });

  testWidgets('a device with details: shown, confirmed, then changed', (
    t,
  ) async {
    final repo = _Repo();
    final printer = await _open(
      t,
      repo,
      DummyActivationLink(),
      user: _signedInUser,
    );
    printer._chosen = const PrinterDevice('00:11', 'Printer A');
    await _tap(t, find.byKey(const Key('type-gateway')));
    await _tap(t, find.textContaining('Strong signal'));
    await _tap(t, create);
    await _tap(t, find.text('Next device'));
    await _tap(t, find.textContaining('SILGW0001 ·'));
    await _tap(t, create);
    expect(find.text('3. Details on the device'), findsOneWidget);
    expect(find.text('40000001'), findsOneWidget);
    expect(repo.asked, hasLength(1)); // no number used up yet

    await _tap(t, find.text('Change details'));
    await _tap(t, find.text('Keep'));
    expect(repo.asked, hasLength(1));
    await _tap(t, find.text('Change details'));
    // A-9: the warning comes before the old number is deleted.
    expect(find.textContaining('old factory record'), findsOneWidget);
    await _tap(t, find.byKey(const Key('confirmChange')));
    expect(repo.replaced.first, isNull);
    expect(repo.replaced.last, endsWith('0001'));
    expect(find.text('Current details'), findsOneWidget);
    expect(find.text('40000002'), findsOneWidget);
    expect(find.text('Previous details'), findsOneWidget);
    expect(find.text('40000001'), findsOneWidget);

    await _tap(t, find.byKey(const Key('printLabel')));
    final paper = printer.sent.single.$2;
    expect(
      paper.indexOf('40000002'),
      lessThan(paper.indexOf('PREVIOUS DETAILS')),
    );
    expect(
      paper.indexOf('40000001'),
      greaterThan(paper.indexOf('PREVIOUS DETAILS')),
    );
    // Only the old serial number is marked.
    await _tap(t, find.byType(BackButton));
    await _tap(t, find.byKey(const Key('completedDevices')));
    expect(find.text('Reset'), findsOneWidget);
    await _tap(t, find.text('Reset'));
    expect(find.textContaining('not valid any more'), findsOneWidget);
    expect(find.text('40000001'), findsOneWidget);
  });

  group('reset and replace', () {
    final run = find.byKey(const Key('runAction'));

    /// Gives life to one gateway, then looks its serial number up.
    Future<(String, _Printer)> start(
      WidgetTester t,
      _Repo repo,
      DummyActivationLink link,
      String button, {
      GivenDeviceStore? store,
    }) async {
      final printer = await _open(t, repo, link, store: store, signedIn: true);
      printer._chosen = const PrinterDevice('00:11', 'Printer A');
      await _tap(t, find.byKey(const Key('type-gateway')));
      await _tap(t, find.textContaining('Strong signal'));
      await _tap(t, create);
      final serial = t
          .widgetList<SelectableText>(find.byType(SelectableText))
          .first
          .data!;
      await _tap(t, find.byType(BackButton));
      await _tap(t, find.byKey(Key(button)));
      await t.enterText(
        find.byKey(const Key('serialNumber')),
        serial.toLowerCase(),
      );
      await _tap(t, find.byKey(const Key('findDevice')));
      if (button == 'resetDevice') await _pickNumbered(t);
      return (serial, printer);
    }

    testWidgets('reset: clears the device, then tells the server', (t) async {
      final repo = _Repo()..resetError = ApiError('No connection.');
      final link = DummyActivationLink();
      final (serial, _) = await start(t, repo, link, 'resetDevice');
      // The only device with that name is chosen already.
      await _tap(t, run);
      await _tap(t, find.text('Cancel'));
      expect(await t.runAsync(() => link.scan('SILGW0001')), hasLength(1));

      await _tap(t, run);
      await _tap(t, find.byKey(const Key('confirm')));
      expect(find.text('No connection.'), findsOneWidget);
      expect(await t.runAsync(() => link.scan('SILGW0001')), isEmpty);
      // Leaving now would keep it registered: asks first.
      await _tap(t, find.byType(BackButton));
      await _tap(t, find.text('Stay'));

      repo.resetError = null;
      await _tap(t, find.text('Tell the server again'));
      expect(repo.reset, [serial]);
      expect(find.text('$serial is cleared and unregistered.'), findsOneWidget);
      await _tap(t, find.text('Next device'));
      await t.enterText(find.byKey(const Key('serialNumber')), serial);
      await _tap(t, find.byKey(const Key('findDevice')));
      // A reset number answers device_reset, not "not registered" (A-28).
      expect(find.textContaining('This number was reset'), findsOneWidget);
    });

    testWidgets('A-2: a blank unit is reset with the server, not cleared', (
      t,
    ) async {
      final repo = _Repo();
      final link = DummyActivationLink();
      final printer = await _open(t, repo, link, signedIn: true);
      printer._chosen = const PrinterDevice('00:11', 'Printer A');
      await _tap(t, find.byKey(const Key('type-gateway')));
      await _tap(t, find.textContaining('Strong signal'));
      await _tap(t, create);
      final serial = t
          .widgetList<SelectableText>(find.byType(SelectableText))
          .first
          .data!;
      // The unit is blank now (cleared outside the screen); the server still
      // lists its serial number.
      final address = await t.runAsync(() async {
        final d = (await link.scan('SILGW0001')).single;
        await link.clearIdentity(d);
        return d.address;
      });
      expect(await t.runAsync(() => link.scan('SILGW0001')), isEmpty);
      await _tap(t, find.byType(BackButton));
      await _tap(t, find.byKey(const Key('resetDevice')));
      await t.enterText(
        find.byKey(const Key('serialNumber')),
        serial.toLowerCase(),
      );
      await _tap(t, find.byKey(const Key('findDevice')));
      await _tap(t, find.byKey(Key('device-$address')));
      await _tap(t, find.byKey(const Key('runAction')));
      await _tap(t, find.byKey(const Key('confirm')));
      expect(repo.reset, [serial]);
      expect(find.text('$serial is cleared and unregistered.'), findsOneWidget);
    });

    testWidgets('A-6: a Gateway with a second number gets a second Reset', (
      t,
    ) async {
      final repo = _Repo();
      final link = _SplitUnit();
      final (serial, _) = await start(t, repo, link, 'resetDevice');
      await _tap(t, run);
      await _tap(t, find.byKey(const Key('confirm')));
      for (var i = 0; i < 4; i++) {
        await t.pump(const Duration(seconds: 1));
      }
      // The own copy is cleared; the FR still holds the other number.
      expect(repo.reset, [serial]);
      expect(
        find.textContaining('still holds serial number ${_frCopy.serialNumber}'),
        findsOneWidget,
      );
      expect(find.textContaining('is cleared and unregistered'), findsNothing);

      await _tap(t, run);
      await _tap(t, find.byKey(const Key('confirm')));
      for (var i = 0; i < 4; i++) {
        await t.pump(const Duration(seconds: 1));
      }
      expect(repo.reset, [serial, _frCopy.serialNumber]);
      expect(
        find.textContaining('${_frCopy.serialNumber} is cleared and unregistered'),
        findsOneWidget,
      );
      // Nothing is held any more: the unit is blank under every name.
      expect(link.copy, isNull);
      expect(await t.runAsync(() => link.scan('SILGW0001')), isEmpty);
    });

    testWidgets('reset: a device with another serial is not cleared', (
      t,
    ) async {
      final link = _WrongDevice();
      final repo = _Repo();
      await start(t, repo, link, 'resetDevice');
      link.wrong = true;
      await _tap(t, run);
      await _tap(t, find.byKey(const Key('confirm')));
      expect(find.textContaining('Nothing was cleared'), findsOneWidget);
      expect(link.clears, 0);
      expect(repo.reset, isEmpty);
    });

    testWidgets('replace: a blank device gets the same details', (t) async {
      final repo = _Repo();
      final link = DummyActivationLink();
      final (serial, printer) = await start(t, repo, link, 'replaceDevice');
      // The old device is refused: it is not blank.
      await _tap(t, find.textContaining('SILGW0001 ·'));
      await _tap(t, run);
      expect(find.textContaining('already has serial number'), findsOneWidget);

      await _tap(t, find.textContaining('Weak signal'));
      await _tap(t, run);
      expect(find.textContaining('did not confirm'), findsOneWidget);
      await _tap(t, find.text('Send again'));
      expect(find.text('3. Details on the new device'), findsOneWidget);
      expect(await t.runAsync(() => link.scan('SILGW0001')), hasLength(2));
      expect(repo.asked, hasLength(1)); // no new number
      expect(printer.sent, isEmpty);
      await _tap(t, find.byKey(const Key('printLabel')));
      expect(printer.sent.single.$2, contains(serial));
    });

    testWidgets('replace: a write that may have landed blocks another device', (
      t,
    ) async {
      final repo = _Repo();
      final link = _LandedWrite();
      await start(t, repo, link, 'replaceDevice');
      await _tap(t, find.textContaining('Weak signal'));
      await _tap(t, run);
      expect(find.textContaining('did not confirm'), findsOneWidget);
      // Another blank device must not take the serial while the first may hold it.
      await _tap(t, find.textContaining('Strong signal'));
      expect(find.textContaining('may still hold'), findsOneWidget);
    });

    testWidgets('replace: the phone changes only once the server knows', (
      t,
    ) async {
      final repo = _Repo()..replaceError = ApiError('No connection.');
      final link = DummyActivationLink();
      final store = MemoryGivenDeviceStore();
      await start(t, repo, link, 'replaceDevice', store: store);
      await _tap(t, find.textContaining('Medium signal'));
      await _tap(t, run);
      expect(find.text('No connection.'), findsOneWidget);
      // Only the first device is on the phone: nothing marked replaced yet.
      expect(await store.all(), hasLength(1));
      expect((await store.all()).single.end, isNull);

      repo.replaceError = null;
      await _tap(t, find.text('Tell the server again'));
      final all = await store.all();
      expect(all, hasLength(2));
      expect(all.where((d) => d.end == GivenEnd.replaced), hasLength(1));
    });

    testWidgets('a replaced device is only cleared, the new one is reset', (
      t,
    ) async {
      final repo = _Repo()..replaceError = ApiError('No connection.');
      final link = DummyActivationLink();
      final (serial, _) = await start(t, repo, link, 'replaceDevice');
      await _tap(t, find.textContaining('Medium signal'));
      await _tap(t, run);
      // The new device is ready; only the server is asked again.
      expect(find.text('No connection.'), findsOneWidget);
      expect(find.text('3. Details on the new device'), findsOneWidget);
      await _tap(t, find.byType(BackButton));
      await _tap(t, find.text('Stay'));
      repo.replaceError = null;
      await _tap(t, find.text('Tell the server again'));
      expect(repo.replacedAt.single, endsWith(':02'));
      await _tap(t, find.byType(BackButton));

      Future<void> look() async {
        await t.enterText(find.byKey(const Key('serialNumber')), serial);
        await _tap(t, find.byKey(const Key('findDevice')));
      }

      await _tap(t, find.byKey(const Key('resetDevice')));
      await look();
      await _tap(t, find.textContaining('· In use'));
      await _tap(t, run);
      expect(find.textContaining('replaced is cleared too'), findsOneWidget);
      await _tap(t, find.text('Cancel'));

      await _tap(t, find.textContaining('· Old device'));
      await _tap(t, find.text('Clear old device'));
      await _tap(t, find.byKey(const Key('confirm')));
      expect(find.textContaining('The old device is cleared'), findsOneWidget);
      expect(repo.reset, isEmpty);
      final left = await t.runAsync(() => link.scan('SILGW0001'));
      expect(left!.single.address, endsWith(':02'));

      // The number is still registered, and its device can be reset.
      await _tap(t, find.text('Next device'));
      await look();
      // The blank old unit is listed too: the number's device is picked.
      await _tap(t, find.textContaining('· In use'));
      await _tap(t, find.text('Reset device'));
      expect(find.textContaining('is not nearby'), findsOneWidget);
      await _tap(t, find.byKey(const Key('confirm')));
      expect(repo.reset, [serial]);
      expect(find.textContaining('old device is cleared too'), findsNothing);
    });

    testWidgets('A-11: a replace left before the server knows is run again', (
      t,
    ) async {
      final repo = _Repo()..replaceError = ApiError('No connection.');
      final link = DummyActivationLink();
      final store = MemoryGivenDeviceStore();
      final (serial, _) = await start(
        t,
        repo,
        link,
        'replaceDevice',
        store: store,
      );
      await _tap(t, find.textContaining('Medium signal'));
      await _tap(t, run);
      expect(find.text('No connection.'), findsOneWidget);
      // Leaving is warned about; the technician leaves anyway.
      await _tap(t, find.byType(BackButton));
      await _tap(t, find.text('Leave'));
      // Later: replace again with the same old serial and the same new device.
      repo.replaceError = null;
      await _tap(t, find.byKey(const Key('replaceDevice')));
      await t.enterText(
        find.byKey(const Key('serialNumber')),
        serial.toLowerCase(),
      );
      await _tap(t, find.byKey(const Key('findDevice')));
      // The new device already holds the number: only the server is told.
      expect(find.text('Tell the server again'), findsOneWidget);
      await _tap(t, run);
      expect(find.text('No connection.'), findsNothing);
      expect(repo.replacedAt.single, endsWith(':02'));
      expect(repo.asked, hasLength(1)); // no new number was used up
      final all = await store.all();
      expect(all.where((d) => d.end == GivenEnd.replaced), hasLength(1));
    });

    testWidgets('a replaced device cannot get its details changed', (t) async {
      final repo = _Repo();
      await start(t, repo, DummyActivationLink(), 'replaceDevice');
      await _tap(t, find.textContaining('Medium signal'));
      await _tap(t, run);
      await _tap(t, find.byType(BackButton));
      await _tap(t, find.byKey(const Key('giveLife')));
      await _tap(t, find.byKey(const Key('type-gateway')));

      await _tap(t, find.textContaining('Strong signal')); // the old one
      await _tap(t, create);
      expect(find.textContaining('This device was replaced'), findsOneWidget);
      expect(enabled(t), isFalse);

      // The device in use can be changed, but not while the server is silent.
      await _tap(t, find.textContaining('Medium signal'));
      await _tap(t, create);
      expect(find.textContaining('This device was replaced'), findsNothing);
      repo.detailsError = ApiError('No connection.');
      await _tap(t, find.text('Change details'));
      await _tap(t, find.byKey(const Key('confirmChange')));
      expect(find.text('No connection.'), findsOneWidget);
      expect(repo.asked, hasLength(1));

      // A number that is not registered any more is free to go.
      repo.detailsError = ApiError('Not registered.', status: 404);
      await _tap(t, find.text('Change details'));
      await _tap(t, find.byKey(const Key('confirmChange')));
      expect(repo.asked, hasLength(2));
    });

    testWidgets('a device without details: the server message, no crash', (
      t,
    ) async {
      final repo = _Repo()
        ..details = const RegisteredDevice(null, configurable: false);
      await _open(t, repo, DummyActivationLink());
      await _tap(t, find.byType(BackButton));
      await _tap(t, find.byKey(const Key('resetDevice')));
      await t.enterText(
        find.byKey(const Key('serialNumber')),
        '202612GW00000009',
      );
      await _tap(t, find.byKey(const Key('findDevice')));
      expect(find.textContaining('must be re-issued'), findsOneWidget);

      repo.details = const RegisteredDevice(null);
      await _tap(t, find.byKey(const Key('findDevice')));
      expect(find.textContaining('The server sent no details'), findsOneWidget);
    });

    testWidgets('a report without a signed-in email stays pending', (t) async {
      final repo = _Repo();
      await _open(t, repo, DummyActivationLink(), signedIn: false);
      await _tap(t, find.byKey(const Key('type-transmitter')));
      await _tap(t, find.textContaining('Strong signal'));
      await _tap(t, create);
      expect(find.byKey(const Key('sendReport')), findsOneWidget);
      expect(find.textContaining('no signed-in email'), findsOneWidget);
      expect(repo.asked, hasLength(1));
    });

    testWidgets('Completed devices marks replaced and reset devices', (
      t,
    ) async {
      final (serial, _) = await start(
        t,
        _Repo(),
        DummyActivationLink(),
        'replaceDevice',
      );
      await _tap(t, find.textContaining('Medium signal'));
      await _tap(t, run);
      await _tap(t, find.byType(BackButton));
      await _tap(t, find.byKey(const Key('completedDevices')));
      expect(find.text(serial), findsNWidgets(2));
      expect(find.text('Replaced'), findsOneWidget);
      expect(find.text('Reset'), findsNothing);
      // Newest first: the replacement is above and not marked.
      expect(
        t.getCenter(find.text('Replaced')).dy,
        greaterThan(t.getCenter(find.text(serial).first).dy + 20),
      );
      await _tap(t, find.text('Replaced'));
      expect(find.textContaining('Another device uses'), findsOneWidget);
      expect(find.text('Replaced on'), findsOneWidget);
      await _tap(t, find.byType(BackButton));
      await _tap(t, find.byType(BackButton));

      await _tap(t, find.byKey(const Key('resetDevice')));
      await t.enterText(find.byKey(const Key('serialNumber')), serial);
      await _tap(t, find.byKey(const Key('findDevice')));
      await _tap(t, find.textContaining('· In use'));
      await _tap(t, run);
      await _tap(t, find.byKey(const Key('confirm')));
      // The reset checks the unit again after the server has answered.
      for (var i = 0; i < 3; i++) {
        await t.pump(const Duration(seconds: 1));
      }
      await _tap(t, find.byType(BackButton));
      await _tap(t, find.byKey(const Key('completedDevices')));
      expect(find.text('Replaced'), findsOneWidget);
      expect(find.text('Reset'), findsOneWidget);
    });

    testWidgets('resetting the new device clears the old one first', (t) async {
      final repo = _Repo();
      final link = _StuckDevice();
      final (serial, _) = await start(t, repo, link, 'replaceDevice');
      await _tap(t, find.textContaining('Medium signal'));
      await _tap(t, run);
      await _tap(t, find.byType(BackButton));
      await _tap(t, find.byKey(const Key('resetDevice')));
      await t.enterText(find.byKey(const Key('serialNumber')), serial);
      await _tap(t, find.byKey(const Key('findDevice')));
      await _tap(t, find.textContaining('· In use'));

      // The old device fails: the new one and the server are left alone.
      link.stuck = ':01';
      await _tap(t, run);
      await _tap(t, find.byKey(const Key('confirm')));
      expect(find.textContaining('new one was not reset'), findsOneWidget);
      expect(await t.runAsync(() => link.scan('SILGW0001')), hasLength(2));
      expect(repo.reset, isEmpty);

      link.stuck = null;
      await _tap(t, run);
      await _tap(t, find.byKey(const Key('confirm')));
      // The reset checks the unit again after the server has answered.
      for (var i = 0; i < 4; i++) {
        await t.pump(const Duration(seconds: 1));
      }
      expect(find.textContaining('old device is cleared too'), findsOneWidget);
      expect(await t.runAsync(() => link.scan('SILGW0001')), isEmpty);
      expect(repo.reset, [serial]);
    });

    testWidgets('without a Bluetooth link nothing can be started', (t) async {
      await _open(t, _Repo(), const UnavailableActivationLink());
      await _tap(t, find.byType(BackButton));
      await _tap(t, find.byKey(const Key('resetDevice')));
      expect(find.textContaining('not available'), findsOneWidget);
      expect(
        t.widget<FilledButton>(find.byKey(const Key('findDevice'))).onPressed,
        isNull,
      );
    });
  });

  group('label', () {
    GivenDevice device({String? uuid}) => GivenDevice(
      CreatedDevice(
        id: 42,
        deviceType: 'transmitter',
        serialNumber: '202612TX00000001',
        uid: '10000001',
        secretCode:
            '0123456789ABCDEF0123456789ABCDEF0123456789ABCDEF0123456789ABCDEF',
        bluetoothName: 'SILTX0001',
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
      expect(l.take(2), ['AQUA COMMUNICA', '202612TX00000001']);
      expect(l, contains('Device UID              10000001'));
      // The secret code is not printed (the user writes it down by hand from
      // the screen).
      expect(
        l.join(),
        isNot(
          contains(
            '0123456789ABCDEF0123456789ABCDEF0123456789ABCDEF0123456789ABCDEF',
          ),
        ),
      );
      expect(l.join(), isNot(contains('Secret code')));
      expect(l, contains('Bluetooth name         SILTX0001'));
      expect(l, contains('Set on          2026-12-16 10:30'));
      expect(l.join(), contains('123e4567-e89b-12d3-a456-426614174000'));
    });

    test('no UUID row while the server sends none; storage keeps all', () {
      expect(lines(device()).join(), isNot(contains('UUID')));
      final copy = GivenDevice.fromJson(
        jsonDecode(jsonEncode(device(uuid: 'u').toJson())) as Map,
      );
      expect(deviceRows(copy), deviceRows(device(uuid: 'u')));
      final ended = device().ended(GivenEnd.reset, DateTime(2026, 12, 17, 9));
      final again = GivenDevice.fromJson(
        jsonDecode(jsonEncode(ended.toJson())) as Map,
      );
      expect(again.end, GivenEnd.reset);
      expect(lines(again), contains('Reset on        2026-12-17 09:00'));
    });
  });
}
