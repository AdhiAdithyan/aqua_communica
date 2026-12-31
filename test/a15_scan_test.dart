// ignore_for_file: depend_on_referenced_packages
import 'dart:async';

import 'package:aqua_communica/ble/config_link.dart';
import 'package:aqua_communica/ble/device_mapping.dart';
import 'package:flutter_blue_plus_platform_interface/flutter_blue_plus_platform_interface.dart';
import 'package:flutter_test/flutter_test.dart';

final class FakeBle extends FlutterBluePlusPlatform {
  final names = <String>[];
  final _scan = StreamController<BmScanResponse>.broadcast();
  @override
  Stream<BmScanResponse> get onScanResponse => _scan.stream;
  @override
  Future<BmBluetoothAdapterState> getAdapterState(
    BmBluetoothAdapterStateRequest r,
  ) async => BmBluetoothAdapterState(adapterState: BmAdapterStateEnum.on);
  @override
  Future<bool> isSupported(BmIsSupportedRequest r) async => true;
  @override
  Future<bool> setOptions(BmSetOptionsRequest r) async => true;
  @override
  Future<bool> stopScan(BmStopScanRequest r) async => true;
  @override
  Future<bool> startScan(BmScanSettings r) async {
    Timer(const Duration(milliseconds: 20), () {
      for (final (i, n) in names.indexed) {
        _scan.add(
          BmScanResponse(
            success: true,
            errorCode: 0,
            errorString: '',
            advertisements: [
              BmScanAdvertisement(
                remoteId: DeviceIdentifier('AA:BB:CC:DD:EE:0$i'),
                platformName: n,
                advName: n,
                connectable: true,
                txPowerLevel: null,
                appearance: null,
                manufacturerData: {},
                serviceData: {},
                serviceUuids: [],
                rssi: -40,
              ),
            ],
          ),
        );
      }
    });
    return true;
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final ble = FakeBle();
  setUp(() {
    FlutterBluePlusPlatform.instance = ble;
    ble.names.clear();
  });
  final link = ConfigLink(scanTime: const Duration(milliseconds: 300));
  test('A-15 only an old Receiver nearby: told to update', () async {
    ble.names.add('AQRX-50000001');
    await expectLater(
      link.scan('SILRX'),
      throwsA(
        isA<MappingException>().having(
          (e) => e.message,
          'm',
          contains('old firmware'),
        ),
      ),
    );
  });
  test(
    'A-15 a good Receiver and an old one nearby: the good one is offered',
    () async {
      ble.names.addAll(['SILRX', 'AQRX-50000001']);
      expect((await link.scan('SILRX')).map((d) => d.name), ['SILRX']);
    },
  );
}
