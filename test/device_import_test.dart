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

import 'licensed.dart';

const _uuid = '123e4567-e89b-12d3-a456-426614174000';

/// A valid UUID ending in [n].
String _u(int n) => '123e4567-e89b-12d3-a456-42661417400$n';

void main() {
  group('parseDeviceFile', () {
    test('CSV: header in any case/order, type aliases', () {
      final csvText =
          'Device Type,Serial Number,Secret Code,UUID,Device UID\n'
          'TX,SN-1,1111,$_uuid,1000000a\n'
          'Receiver (RX),SN-2,2222,${_u(1)},20000001\n'
          '\n'
          'fr2,SN-3,3333,${_u(2)},30000001\n'
          'pump_controller,SN-4,4444,${_u(3)},50000001\n';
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
      expect(r.rows.first.deviceUid, '1000000a');
      expect(r.rows[2].line, 5); // blank row skipped, sheet line kept
    });

    test('row errors', () {
      final r = parseDeviceRows([
        importColumns,
        ['', '1', 'tx', _u(1), '10000001'],
        ['SN-1', '', 'tx', _u(1), '10000001'],
        ['SN-2', '12345678901', 'tx', _u(1), '10000001'],
        ['SN-3', '1', 'toaster', _u(1), '10000001'],
        ['SN-4', '1', 'tx', 'not-a-uuid', '10000001'],
        ['SN-5', '1', 'gw', _u(1), '1000000a'],
        ['SN-5', '1', 'gw', _u(2), '10000002'],
        ['SN-6', '1', 'gw', '', '10000003'],
        ['SN-7', '1', 'gw', _u(3), ''],
        ['SN-8', '1', 'gw', _u(3), '123'],
        ['SN-9', '1', 'gw', _u(3), 'ffffffff'],
        ['SN-10', '1', 'gw', _u(3), const NumberCell('10000000')],
        ['SN-11', '1', 'gw', _u(1).toUpperCase(), '10000004'],
        ['SN-12', '1', 'gw', _u(4), '1000000A'],
      ]);
      expect(r.rows.map((e) => e.error), [
        'Serial number is missing.',
        'Secret code is missing.',
        'Secret code is longer than 10 characters.',
        'Unknown device type "toaster".',
        'Not a valid device UUID.',
        null,
        'Serial number repeats an earlier row.',
        'Device UUID is missing.',
        'Device UID is missing.',
        'Not a valid device UID (8 hex digits).',
        'Not a valid device UID (8 hex digits).',
        contains('stored as a number'),
        'Device UUID repeats an earlier row.',
        'Device UID repeats an earlier row.',
      ]);
    });

    test('a number cell in serial or secret is flagged', () {
      // From an .xlsx: Excel saved a typed 0123 as the number 123.
      final r = parseDeviceRows([
        importColumns,
        ['SN-1', const NumberCell('123'), 'tx', _u(1), '10000001'],
        [const NumberCell('4001'), '1', 'tx', _u(2), '10000002'],
        ['SN-3', '0123', 'tx', _u(3), '10000003'],
      ]);
      expect(r.rows[0].error, contains('leading zero'));
      expect(r.rows[1].error, contains('leading zero'));
      expect(r.rows[2].valid, isTrue);
      expect(r.rows[2].secretCode, '0123');
    });

    test('missing columns and wrong file type', () {
      final r = parseDeviceRows([
        ['serial', 'secret_code'],
        ['a', 'b'],
      ]);
      expect(r.error, contains('serial_number, device_type, uuid, device_uid'));
      expect(
        parseDeviceFile('x.pdf', Uint8List(0)).error,
        'Choose a .csv or .xlsx file.',
      );
    });

    test('XLSX first sheet; text cells import, number cells are flagged', () {
      final book = Excel.createExcel();
      final sheet = book.tables.values.first;
      sheet.appendRow([
        TextCellValue('serial_number'),
        TextCellValue('secret_code'),
        TextCellValue('device_type'),
        TextCellValue('uuid'),
        TextCellValue('device_uid'),
      ]);
      sheet.appendRow([
        TextCellValue('SN-X1'),
        TextCellValue('0123'),
        TextCellValue('Gateway'),
        TextCellValue(_u(1)),
        TextCellValue('40000001'),
      ]);
      sheet.appendRow([
        TextCellValue('SN-X2'),
        DoubleCellValue(1234),
        TextCellValue('Gateway'),
        TextCellValue(_u(2)),
        TextCellValue('40000002'),
      ]);
      final r = parseDeviceFile(
        'sheet.xlsx',
        Uint8List.fromList(book.encode()!),
      );
      expect(r.error, isNull);
      expect(r.rows[0].secretCode, '0123');
      expect(r.rows[0].deviceType, 'gateway');
      expect(r.rows[0].valid, isTrue);
      // A number cell: Excel may already have dropped a leading zero.
      expect(r.rows[1].secretCode, '1234');
      expect(r.rows[1].error, contains('leading zero'));
    });
  });

  testWidgets('import screen registers valid rows and reports failures', (
    t,
  ) async {
    final repo = FakeAuthRepository();
    // The fake waits 300 ms; the widget test's fake clock would never end it.
    await t.runAsync(
      () => repo.registerDevice(
        uuid: _u(9),
        uid32: '20000009',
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
        ...licensed,
        authRepositoryProvider.overrideWithValue(repo),
      ],
    );
    addTearDown(container.dispose);
    container.read(authProvider);
    await t.runAsync(() => Future<void>.delayed(Duration.zero));
    expect(container.read(authProvider), isA<SignedIn>());
    final parsed = parseDeviceRows([
      importColumns,
      ['SN-A', '1', 'tx', _u(1), '10000001'],
      ['SN-DUP', '1', 'rx', _u(2), '20000002'],
      ['SN-B', '', 'tx', _u(3), '10000003'],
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
