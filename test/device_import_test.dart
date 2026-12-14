import 'dart:convert';
import 'dart:typed_data';

import 'package:aqua_communica/core/config.dart';
import 'package:aqua_communica/data/auth_repository.dart';
import 'package:aqua_communica/data/device_import.dart';
import 'package:aqua_communica/data/providers.dart';
import 'package:aqua_communica/features/common/theme.dart';
import 'package:aqua_communica/features/devices/import_devices_screen.dart';
import 'package:excel/excel.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

const _uuid = '123e4567-e89b-12d3-a456-426614174000';

void main() {
  group('parseDeviceFile', () {
    test('CSV: header in any case/order, type aliases, optional uuid', () {
      final csvText =
          'Device Type,Serial Number,Secret Code,UUID\n'
          'TX,SN-1,1111,$_uuid\n'
          'Receiver (RX),SN-2,2222,\n'
          '\n'
          'fr2,SN-3,3333,\n'
          'pump_controller,SN-4,4444,\n';
      final r = parseDeviceFile(
        'devices.CSV',
        Uint8List.fromList(utf8.encode(csvText)),
      );
      expect(r.error, isNull);
      expect(r.rows.map((e) => e.deviceType), [
        'transmitter',
        'receiver',
        'repeater_l2',
        'pump_controller',
      ]);
      expect(r.rows.every((e) => e.valid), isTrue);
      expect(r.rows.first.uuid, _uuid);
      expect(r.rows[1].uuid, isNull);
      expect(r.rows[2].line, 5); // blank row skipped, sheet line kept
    });

    test('row errors', () {
      final r = parseDeviceRows([
        ['serial_number', 'secret_code', 'device_type', 'uuid'],
        ['', '1', 'tx', ''],
        ['SN-1', '', 'tx', ''],
        ['SN-2', '12345678901', 'tx', ''],
        ['SN-3', '1', 'toaster', ''],
        ['SN-4', '1', 'tx', 'not-a-uuid'],
        ['SN-5', '1', 'gw', ''],
        ['SN-5', '1', 'gw', ''],
      ]);
      expect(r.rows.map((e) => e.error), [
        'Serial number is missing.',
        'Secret code is missing.',
        'Secret code is longer than 10 characters.',
        'Unknown device type "toaster".',
        'Not a valid device UUID.',
        null,
        'Serial number repeats an earlier row.',
      ]);
    });

    test('missing columns and wrong file type', () {
      final r = parseDeviceRows([
        ['serial', 'secret_code'],
        ['a', 'b'],
      ]);
      expect(r.error, contains('serial_number, device_type'));
      expect(
        parseDeviceFile('x.pdf', Uint8List(0)).error,
        'Choose a .csv or .xlsx file.',
      );
    });

    test('XLSX first sheet; numeric codes lose ".0"', () {
      final book = Excel.createExcel();
      final sheet = book.tables.values.first;
      sheet.appendRow([
        TextCellValue('serial_number'),
        TextCellValue('secret_code'),
        TextCellValue('device_type'),
      ]);
      sheet.appendRow([
        TextCellValue('SN-X1'),
        DoubleCellValue(1234),
        TextCellValue('Gateway'),
      ]);
      final r = parseDeviceFile(
        'sheet.xlsx',
        Uint8List.fromList(book.encode()!),
      );
      expect(r.error, isNull);
      expect(r.rows.single.secretCode, '1234');
      expect(r.rows.single.deviceType, 'gateway');
      expect(r.rows.single.valid, isTrue);
    });
  });

  testWidgets('import screen registers valid rows and reports failures', (
    t,
  ) async {
    final repo = FakeAuthRepository();
    // The fake waits 300 ms; the widget test's fake clock would never end it.
    await t.runAsync(
      () => repo.registerDevice(
        serialNumber: 'SN-DUP',
        secretCode: '1',
        deviceType: 'receiver',
      ),
    );
    // Signed in as production, as on the real screen.
    await t.runAsync(
      () => repo.login(email: 'production@x.in', password: 'pw'),
    );
    final container = ProviderContainer(
      overrides: [
        flavorProvider.overrideWithValue(AppFlavor.staff),
        authRepositoryProvider.overrideWithValue(repo),
      ],
    );
    addTearDown(container.dispose);
    container.read(authProvider);
    await t.runAsync(() => Future<void>.delayed(Duration.zero));
    expect(container.read(authProvider), isA<SignedIn>());
    final parsed = parseDeviceRows([
      ['serial_number', 'secret_code', 'device_type'],
      ['SN-A', '1', 'tx'],
      ['SN-DUP', '1', 'rx'],
      ['SN-B', '', 'tx'],
    ]);
    await t.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp(
          theme: Aqua.theme(),
          home: ImportDevicesScreen(initial: parsed, fileName: 'f.csv'),
        ),
      ),
    );
    expect(find.text('Register 2 devices'), findsOneWidget);
    expect(find.text('1 with errors'), findsOneWidget);
    await t.tap(find.byKey(const Key('importRegister')));
    await t.pump(const Duration(seconds: 1));
    await t.pumpAndSettle();
    expect(find.text('1 registered'), findsOneWidget);
    expect(find.text('1 failed'), findsOneWidget);
    expect(find.textContaining('already exists'), findsOneWidget);
    // Retry sends only the failed row again.
    expect(find.text('Register 1 device'), findsOneWidget);
  });
}
