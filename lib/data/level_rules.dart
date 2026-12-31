import 'models.dart';

/// Screen rules of spec v1.1 section 15, in one place so they are testable.
class LevelView {
  LevelView(this.l);
  final TankLevel l;

  static const _noDataStates = {'COMM_LOSS', 'WAIT_FRESH'};

  bool get sensorFault => l.patFault || l.state == 'SENSOR_FAULT';

  /// Age in seconds: the server's figure plus the time since its answer came
  /// (a failed poll keeps the last answer). `at` is not compared with the
  /// clock of this phone, which may be wrong (A-4).
  int get ageS {
    final since = DateTime.now().difference(l.receivedAt).inSeconds;
    return since > 0 ? l.ageS + since : l.ageS;
  }

  /// Fresh = the server's state is not a no-data state. The server decides
  /// from its own state, not from a fixed age: a transmitter may report less
  /// often than every 10 minutes (server answer 4, 30-12-2026).
  bool get fresh => !_noDataStates.contains(l.state);

  /// Level to display, or null for grey "No data" / sensor fault.
  int? get shownLevel => (sensorFault || !fresh) ? null : l.lvl;

  String get levelText {
    if (sensorFault) return 'Sensor fault – check probes';
    if (!fresh || l.lvl == null) return 'No data';
    return '${l.lvl} %';
  }

  /// Inlet flow is shown only while data is fresh.
  bool? get flowShown => fresh && !sensorFault ? l.flow : null;

  double? get battV => l.battMv == null ? null : l.battMv! / 1000.0;

  String get battText {
    if (l.battMv != null) return '${battV!.toStringAsFixed(2)} V';
    if (l.batt != null) return '${l.batt} %';
    return '—';
  }

  BatteryLevel get battLevel {
    if (l.battMv != null) {
      if (l.battMv! <= 3000) return BatteryLevel.critical;
      if (l.battMv! <= 3200) return BatteryLevel.warning;
      return BatteryLevel.ok;
    }
    if (l.batt != null && l.batt! < 20) return BatteryLevel.warning;
    return BatteryLevel.ok;
  }

  /// The Receiver starts the pump only on a level at most this old, whatever
  /// the server's state says (a transmitter may report less often).
  static const startMaxAgeS = 600;

  bool get _tooOldToStart => ageS > startMaxAgeS;

  /// START is disabled at 100 %, on stale data, on a level the Receiver would
  /// refuse as too old, on a sensor fault, or during stop hold.
  bool get canStart =>
      fresh &&
      !_tooOldToStart &&
      !sensorFault &&
      l.lvl != 100 &&
      l.pump.phase != PumpPhase.stopping;

  String? get startBlockedReason {
    if (sensorFault) return 'Sensor fault – check probes';
    if (!fresh || _tooOldToStart) return 'No fresh level data';
    if (l.lvl == 100) return 'Tank is full';
    if (l.pump.phase == PumpPhase.stopping) {
      return 'Pump is in stop hold, try later';
    }
    return null;
  }
}

enum BatteryLevel { ok, warning, critical }

/// The five reported level bands of spec section 15, top to bottom,
/// as (lowest level in the band, label).
const levelBands = <(int, String)>[
  (100, 'Full (100%)'),
  (75, '75% to <100%'),
  (50, '50% to <75%'),
  (25, '25% to <50%'),
  (0, 'Below 25%'),
];

/// Band label for a reported level, e.g. 50 -> "50% to <75%".
String bandLabel(int level) {
  for (final (min, label) in levelBands) {
    if (level >= min) return label;
  }
  return levelBands.last.$2;
}

extension LevelBandView on LevelView {
  /// Band of the shown level, or null when no level is shown.
  String? get band => shownLevel == null ? null : bandLabel(shownLevel!);

  /// Too old (or in a no-data state) to show; a sensor fault is not "stale".
  bool get isStale => !fresh && !sensorFault;

  /// The Receiver reports the pump itself: an old tank reading does not hide
  /// it. The server sends UNKNOWN when the Receiver is silent (A-9).
  bool get pumpRunningShown => l.pump.phase == PumpPhase.running;

  /// Full, and water still flows in (A-6).
  bool get overflowing => fresh && !sensorFault && l.fullFlow;
}
