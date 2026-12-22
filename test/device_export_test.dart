import 'dart:convert';

import 'package:aqua_communica/ble/device_activation.dart';
import 'package:aqua_communica/data/device_export.dart';
import 'package:aqua_communica/data/given_devices.dart';
import 'package:aqua_communica/features/devices/given_devices_screen.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

CreatedDevice _device(String type, String serial, String uid, [String? name]) =>
    CreatedDevice(
      id: 1,
      deviceType: type,
      serialNumber: serial,
      uid: uid,
      secretCode:
          '0123456789ABCDEF0123456789ABCDEF0123456789ABCDEF0123456789ABCDEF',
      bluetoothName: name ?? 'SILBT1',
      validFrom: '2026-12-17',
      validTo: '2031-12-17',
    );

void main() {
  final tx = GivenDevice(
    _device('transmitter', 'TX1', '1234E567'),
    DateTime(2026, 12, 17, 9, 5),
    previous: _device('transmitter', 'TX0', '1'),
  );
  final gw = GivenDevice(
    _device('gateway', 'GW1', '10000002', '=A1,"x"'),
    DateTime(2026, 12, 16, 8),
  ).ended(GivenEnd.reset, DateTime(2026, 12, 17, 10));

  test('CSV: one row per device, safe in Excel, no secret code', () {
    final bytes = devicesCsv([tx, gw]);
    expect(bytes.take(3), [0xEF, 0xBB, 0xBF]);
    final text = utf8.decode(bytes);
    expect(
      text,
      isNot(
        contains(
          '0123456789ABCDEF0123456789ABCDEF0123456789ABCDEF0123456789ABCDEF',
        ),
      ),
    );
    final lines = text.trim().split('\r\n');
    expect(lines, hasLength(3));
    expect(
      lines[1],
      'TX1,Transmitter (TX),"=""1234E567""",,SILBT1,2026-12-17,2031-12-17,'
      '2026-12-17 09:05,Completed,,TX0',
    );
    expect(
      lines[2],
      'GW1,Gateway,10000002,,"\'=A1,""x""",2026-12-17,2031-12-17,'
      '2026-12-16 08:00,Reset,2026-12-17 10:00,',
    );
  });

  testWidgets('Export shares the devices shown; a failure is told', (t) async {
    t.view.physicalSize = const Size(1080, 2400);
    t.view.devicePixelRatio = 3;
    addTearDown(t.view.reset);
    final store = MemoryGivenDeviceStore();
    await store.add(gw);
    await store.add(tx);
    final files = <(String, String)>[];
    var fail = false;
    await t.pumpWidget(
      ProviderScope(
        overrides: [
          givenDeviceStoreProvider.overrideWithValue(store),
          shareCsvProvider.overrideWithValue((name, bytes, _) async {
            if (fail) throw Exception('no share sheet');
            files.add((name, utf8.decode(bytes)));
          }),
        ],
        child: const MaterialApp(home: GivenDevicesScreen()),
      ),
    );
    await t.pumpAndSettle();
    final export = find.byKey(const Key('exportDevices'));
    expect(find.text('Export 2 devices (CSV)'), findsOneWidget);
    await t.tap(export);
    await t.pumpAndSettle();
    expect(files.single.$1, matches(r'^completed-devices-\d{8}-\d{4}\.csv$'));
    expect(files.single.$2, allOf(contains('TX1'), contains('GW1')));

    await t.tap(find.byKey(const Key('filter-gateway')));
    await t.pumpAndSettle();
    expect(find.text('Export 1 device (CSV)'), findsOneWidget);
    await t.tap(export);
    await t.pumpAndSettle();
    expect(files.last.$2, allOf(isNot(contains('TX1')), contains('GW1')));

    fail = true;
    await t.tap(export);
    await t.pumpAndSettle();
    expect(find.text('The list could not be exported.'), findsOneWidget);

    await t.tap(find.byKey(const Key('filter-receiver')));
    await t.pumpAndSettle();
    expect(export, findsNothing);
  });
}
