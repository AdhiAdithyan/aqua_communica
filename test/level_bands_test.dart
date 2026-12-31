import 'package:aqua_communica/data/level_rules.dart';
import 'package:aqua_communica/data/models.dart';
import 'package:flutter_test/flutter_test.dart';

LevelView v({
  int? lvl = 50,
  int ageS = 30,
  String state = 'NORMAL',
  bool pat = false,
  String phase = 'IDLE',
}) => LevelView(
  TankLevel.fromJson({
    'tx': '10000001',
    'lvl': lvl,
    'flow': false,
    'patFault': pat,
    'battMv': 3300,
    'ageS': ageS,
    'state': state,
    'pump': {'phase': phase, 'leftS': 0},
  }),
);

void main() {
  test('band labels for the five reported levels', () {
    expect(
      [
        for (final l in [0, 25, 50, 75, 100]) bandLabel(l),
      ],
      [
        'Below 25%',
        '25% to <50%',
        '50% to <75%',
        '75% to <100%',
        'Full (100%)',
      ],
    );
    expect(v().band, '50% to <75%');
    expect(v(state: 'COMM_LOSS').band, isNull);
  });

  test(
    'stale only when data is old, not for missing level or sensor fault',
    () {
      expect(v(state: 'COMM_LOSS').isStale, isTrue);
      expect(v(state: 'WAIT_FRESH').isStale, isTrue);
      expect(v(lvl: null).isStale, isFalse); // fresh, no level
      expect(v(state: 'COMM_LOSS', pat: true).isStale, isFalse); // sensor fault
    },
  );

  test('a running pump is shown with old tank data too (A-9)', () {
    expect(v(phase: 'RUNNING').pumpRunningShown, isTrue);
    expect(v(phase: 'RUNNING', state: 'COMM_LOSS').pumpRunningShown, isTrue);
  });
}
