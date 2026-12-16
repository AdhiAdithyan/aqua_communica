import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sil_license/sil_license.dart';

void main() {
  const config = SilLicenseConfig(
    projectName: 'Demo',
    appVersion: '1.0.0',
    storageKeyPrefix: 'test_app',
  );

  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  test('resolve prefers ANDROID_ID over install UUID on slow MAC path', () async {
    final prefs = await SharedPreferences.getInstance();
    final service = DeviceIdService(
      config: config,
      prefs: prefs,
      debugForceAndroid: true,
      debugAndroidId: () async => 'd4d463d6b7281e18',
      debugMacId: () async {
        await Future<void>.delayed(const Duration(seconds: 4));
        return 'AA:BB:CC:DD:EE:FF';
      },
      debugDeviceModel: () async => 'Test Brand Model',
    );

    final first = await service.resolve();
    expect(first.identifier1, 'd4d463d6b7281e18');
    expect(first.identifier2, 'd4d463d6b7281e18');

    final second = await service.resolve();
    expect(second.identifier1, first.identifier1);
  });

  test('timeout fallback uses ANDROID_ID hint, not a new UUID', () async {
    final prefs = await SharedPreferences.getInstance();
    final service = DeviceIdService(
      config: config,
      prefs: prefs,
      debugForceAndroid: true,
      debugAndroidId: () async => 'abcd1234efgh5678',
      debugMacId: () async {
        await Future<void>.delayed(const Duration(seconds: 10));
        return 'AA:BB:CC:DD:EE:FF';
      },
      debugDeviceModel: () async {
        await Future<void>.delayed(const Duration(seconds: 10));
        return 'Slow Model';
      },
    );

    final identity = await service.resolve();
    expect(identity.identifier1, 'abcd1234efgh5678');
    expect(
      RegExp(
        r'^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$',
      ).hasMatch(identity.identifier1),
      isFalse,
    );
  });

  test('cached MAC is reused across resolve calls', () async {
    SharedPreferences.setMockInitialValues({
      config.stableDeviceIdentifier1Key: '11:22:33:44:55:66',
    });
    final prefs = await SharedPreferences.getInstance();
    var androidReads = 0;
    final service = DeviceIdService(
      config: config,
      prefs: prefs,
      debugForceAndroid: true,
      debugAndroidId: () async {
        androidReads++;
        return 'd4d463d6b7281e18';
      },
      debugMacId: () async => 'should-not-be-used',
      debugDeviceModel: () async => 'Cached Device',
    );

    final identity = await service.resolve();
    expect(identity.identifier1, '11:22:33:44:55:66');
    expect(identity.identifier2, 'd4d463d6b7281e18');
    expect(androidReads, 1);
  });

  test('stale UUID cache is ignored in favor of ANDROID_ID', () async {
    SharedPreferences.setMockInitialValues({
      config.stableDeviceIdentifier1Key:
          '91a47003-feae-4372-94a3-e2371dd4b896',
    });
    final prefs = await SharedPreferences.getInstance();
    final service = DeviceIdService(
      config: config,
      prefs: prefs,
      debugForceAndroid: true,
      debugAndroidId: () async => 'd4d463d6b7281e18',
      debugMacId: () async => '',
      debugDeviceModel: () async => 'Recovered',
    );

    final identity = await service.resolve();
    expect(identity.identifier1, 'd4d463d6b7281e18');
    expect(
      prefs.getString(config.stableDeviceIdentifier1Key),
      'd4d463d6b7281e18',
    );
  });
}
