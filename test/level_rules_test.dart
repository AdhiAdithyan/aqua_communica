import 'package:aqua_communica/core/result_texts.dart';
import 'package:aqua_communica/data/level_rules.dart';
import 'package:aqua_communica/data/models.dart';
import 'package:flutter_test/flutter_test.dart';

LevelView v({
  int? lvl = 50,
  int ageS = 30,
  String state = 'NORMAL',
  bool pat = false,
  bool flow = true,
  int? battMv = 3300,
  String phase = 'IDLE',
}) => LevelView(
  TankLevel.fromJson({
    'tx': '10000001',
    'lvl': lvl,
    'flow': flow,
    'patFault': pat,
    'battMv': battMv,
    'ageS': ageS,
    'state': state,
    'pump': {'phase': phase, 'leftS': 0},
  }),
);

void main() {
  group('a failed poll keeps the last reading', () {
    // The server said 5 s old when the reading was taken, 700 s ago by now.
    LevelView old({String phase = 'RUNNING', String state = 'OK'}) => LevelView(
      TankLevel.fromJson({
        'tx': '10000001',
        'lvl': 50,
        'flow': true,
        'patFault': false,
        'ageS': 5,
        'at': DateTime.now()
            .subtract(const Duration(seconds: 700))
            .toIso8601String(),
        'state': state,
        'pump': {'phase': phase, 'leftS': 300},
      }),
    );

    test('an old age with server state OK is still fresh (server decides)', () {
      expect(old().ageS, greaterThan(600));
      expect(old().fresh, isTrue);
      expect(old().shownLevel, 50);
    });

    test('a pump with no-data state is not shown as running', () {
      expect(old(state: 'COMM_LOSS').pumpRunningShown, isFalse);
      expect(old().pumpRunningShown, isTrue);
    });
  });

  group('spec 15 level rule', () {
    test('fresh shows level', () {
      expect(v().levelText, '50 %');
      expect(v().shownLevel, 50);
    });
    test('a long age alone does not make it No data (state decides)', () {
      expect(v(ageS: 601).fresh, isTrue);
      expect(v(ageS: 601).levelText, '50 %');
      expect(v(ageS: 3600).shownLevel, 50);
    });
    test('COMM_LOSS and WAIT_FRESH are No data', () {
      expect(v(state: 'COMM_LOSS').levelText, 'No data');
      expect(v(state: 'WAIT_FRESH').levelText, 'No data');
    });
    test('sensor fault hides level', () {
      expect(v(pat: true).levelText, 'Sensor fault – check probes');
      expect(v(state: 'SENSOR_FAULT').shownLevel, isNull);
    });
    test('flow only while fresh', () {
      expect(v().flowShown, isTrue);
      expect(v(state: 'COMM_LOSS').flowShown, isNull);
    });
  });

  group('battery', () {
    test('volts with thresholds', () {
      expect(v(battMv: 3050).battText, '3.05 V');
      expect(v(battMv: 3201).battLevel, BatteryLevel.ok);
      expect(v(battMv: 3200).battLevel, BatteryLevel.warning);
      expect(v(battMv: 3000).battLevel, BatteryLevel.critical);
    });
  });

  group('start button', () {
    test('disabled at 100 %, stale, stopping', () {
      expect(v().canStart, isTrue);
      expect(v(lvl: 100).canStart, isFalse);
      expect(v(state: 'COMM_LOSS').canStart, isFalse);
      expect(v(phase: 'STOPPING').canStart, isFalse);
    });
    test('disabled on a level the Receiver refuses as too old', () {
      expect(v(ageS: 600).canStart, isTrue);
      expect(v(ageS: 601).canStart, isFalse);
      expect(v(ageS: 601).startBlockedReason, 'No fresh level data');
    });
  });

  test('result texts', () {
    expect(resultText(2), 'Tank is full');
    expect(resultText(4), 'Security check failed, try again');
    expect(resultText(5), 'Security check failed, try again');
    expect(resultText(6), 'Pump is not running');
    expect(resultText(11), 'Command expired, or the device clock is not set');
  });
}
