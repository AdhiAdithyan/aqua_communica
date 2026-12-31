import 'package:aqua_communica/ble/device_mapping.dart';
import 'package:aqua_communica/core/api_client.dart';
import 'package:aqua_communica/data/customers.dart';
import 'package:aqua_communica/data/level_rules.dart';
import 'package:aqua_communica/data/models.dart';
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';

import 'ble_config_test.dart' as b;

void main() {
  Map level({
    DateTime? at,
    String state = 'OK',
    String phase = 'IDLE',
    int age = 20,
  }) => {
    'tx': '10000001',
    'lvl': 50,
    'flow': false,
    'at': (at ?? DateTime.now().toUtc()).toIso8601String(),
    'ageS': age,
    'state': state,
    'pump': {'phase': phase, 'leftS': 60},
  };
  test(
    'A-4 fast phone clock (reading 20 min "ago", server age 20 s) allows START',
    () {
      expect(
        LevelView(
          TankLevel.fromJson(
            level(at: DateTime.now().subtract(const Duration(minutes: 20))),
          ),
        ).canStart,
        isTrue,
      );
    },
  );
  test('A-4 slow phone clock allows START', () {
    expect(
      LevelView(
        TankLevel.fromJson(
          level(at: DateTime.now().add(const Duration(minutes: 20))),
        ),
      ).canStart,
      isTrue,
    );
  });
  test('A-9 running pump is shown with COMM_LOSS', () {
    expect(
      LevelView(TankLevel.fromJson(level(state: 'COMM_LOSS', phase: 'RUNNING')))
          .pumpRunningShown,
      isTrue,
    );
  });
  for (final code in [
    'pump_control_disabled',
    'ble_signing_disabled',
    'other',
  ]) {
    test('A-7 503 $code', () {
      final o = RequestOptions(path: '/x');
      final e = DioException(
        requestOptions: o,
        type: DioExceptionType.badResponse,
        response: Response(
          requestOptions: o,
          statusCode: 503,
          data: {'success': false, 'message': 'm', 'code': code},
        ),
      );
      expect(RetryInterceptor.isTransient(e), code == 'other');
    });
  }
  test(
    'A-12 the power is cut in the first try, the second try repairs it',
    () async {
      var tries = 0;
      final sets = <String>[];
      final port = b.FakePort((f, n) {
        if (f.startsWith(r'$0')) return [r'$0,mismatch#'];
        sets.add(f);
        return tries == 0 ? [] : [r'$1,saved,10000002,202611TX00000002#'];
      });
      final link = b.linkWith(port);
      await expectLater(
        link.writeIdentity(b.tx, b.txIdentity()),
        throwsA(isA<MappingException>()),
      );
      tries = 1;
      await link.writeIdentity(b.tx, b.txIdentity());
      expect(sets.toSet().length, 1);
    },
  );
  test('A-5 and A-6: active and fullFlow are read', () {
    const set = {'pumpMaxRunMin': 30, 'lowAlarmPct': 25, 'offlineAlertMin': 15};
    expect(
      CustomerSite.fromJson({'siteId': 1, 'active': false, 'settings': set})
          .active,
      isFalse,
    );
    expect(
      CustomerSite.fromJson({'siteId': 1, 'settings': set}).active,
      isTrue,
    );
    final l = TankLevel.fromJson({
      ...level(),
      'lvl': 100,
      'flow': true,
      'fullFlow': true,
    });
    expect(LevelView(l).overflowing, isTrue);
    expect(LevelView(TankLevel.fromJson(level())).overflowing, isFalse);
  });
}
