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
    LevelView old({String phase = 'RUNNING'}) => LevelView(
      TankLevel.fromJson({
        'tx': '10000001',
        'lvl': 50,
        'flow': true,
        'patFault': false,
        'ageS': 5,
        'at': DateTime.now()
            .subtract(const Duration(seconds: 700))
            .toIso8601String(),
        'state': 'OK',
        'pump': {'phase': phase, 'leftS': 300},
      }),
    );

    test('the age keeps growing on this phone: stale, not fresh', () {
      expect(old().ageS, greaterThan(600));
      expect(old().fresh, isFalse);
      expect(old().shownLevel, isNull);
    });

    test('a stale pump is not shown as running', () {
      expect(old().pumpRunningShown, isFalse);
    });
  });

  group('spec 15 level rule', () {
    test('fresh shows level', () {
      expect(v().levelText, '50 %');
      expect(v().shownLevel, 50);
    });
    test('older than 600 s is grey No data', () {
      expect(v(ageS: 600).fresh, isTrue);
      expect(v(ageS: 601).levelText, 'No data');
      expect(v(ageS: 601).shownLevel, isNull);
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
      expect(v(ageS: 900).flowShown, isNull);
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
      expect(v(ageS: 700).canStart, isFalse);
      expect(v(phase: 'STOPPING').canStart, isFalse);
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
