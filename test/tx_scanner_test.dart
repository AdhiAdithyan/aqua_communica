// Nearby scan classification with real Origin24 vectors from aqua_kit.
import 'package:aqua_communica/ble/tx_scanner.dart';
import 'package:flutter_blue_plus/flutter_blue_plus.dart';
import 'package:flutter_test/flutter_test.dart';

const vecA = '0103000010C8B91680FF850030030D0100000000A6481AF5';

List<int> hex(String h) => [
  for (var i = 0; i < h.length; i += 2)
    int.parse(h.substring(i, i + 2), radix: 16),
];

ScanResult adv({String name = '', Map<int, List<int>> msd = const {}}) =>
    ScanResult(
      device: BluetoothDevice.fromId('AA:BB:CC:DD:EE:FF'),
      advertisementData: AdvertisementData(
        advName: name,
        txPowerLevel: null,
        appearance: null,
        connectable: true,
        manufacturerData: msd,
        serviceData: const {},
        serviceUuids: const [],
      ),
      rssi: -60,
      timeStamp: DateTime(2026),
    );

void main() {
  test('0x2ED0 advert decodes to an Origin24 record', () {
    final d = classify(adv(msd: {companyAqua: hex(vecA)}))!;
    expect(d.record, isNotNull);
    expect(d.record!.tx, '10000003');
    expect(d.isReceiver, isFalse);
  });

  test('corrupt 0x2ED0 advert is flagged, not crashed', () {
    final bad = hex(vecA)..[5] ^= 0xFF;
    final d = classify(adv(msd: {companyAqua: bad}))!;
    expect(d.record, isNull);
    expect(d.error, 'CRC mismatch');
  });

  test('legacy 0x01D9 transmitter is recognised', () {
    expect(
      classify(
        adv(
          msd: {
            companyLegacy: [1, 2, 3],
          },
        ),
      )!.legacy,
      isTrue,
    );
  });

  test('SILRX receiver by advertised name (production name)', () {
    final d = classify(adv(name: 'SILRX0001'))!;
    expect(d.isReceiver, isTrue);
    expect(d.name, 'SILRX0001');
  });

  test('AQRX- receiver by advertised name', () {
    final d = classify(adv(name: 'AQRX-50000001'))!;
    expect(d.isReceiver, isTrue);
    expect(d.name, 'AQRX-50000001');
  });

  test('AQUA-RX receiver by advertised name (firmware, management off)', () {
    final d = classify(adv(name: 'AQUA-RX'))!;
    expect(d.isReceiver, isTrue);
    expect(d.name, 'AQUA-RX');
  });

  test('unrelated devices are ignored', () {
    expect(classify(adv(name: 'Headphones')), isNull);
  });
}
