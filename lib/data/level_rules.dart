import '../core/config.dart';
import 'models.dart';

/// Screen rules of spec v1.1 section 15, in one place so they are testable.
class LevelView {
  LevelView(this.l);
  final TankLevel l;

  static const _noDataStates = {'COMM_LOSS', 'WAIT_FRESH'};

  bool get sensorFault => l.patFault || l.state == 'SENSOR_FAULT';

  /// Fresh = not older than 600 s and not in a no-data state.
  bool get fresh => l.ageS <= AppConfig.staleAfterS && !_noDataStates.contains(l.state);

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

  /// START is disabled at 100 %, on stale data, or during stop hold.
  bool get canStart =>
      fresh && !sensorFault && l.lvl != 100 && l.pump.phase != PumpPhase.stopping;

  String? get startBlockedReason {
    if (sensorFault) return 'Sensor fault – check probes';
    if (!fresh) return 'No fresh level data';
    if (l.lvl == 100) return 'Tank is full';
    if (l.pump.phase == PumpPhase.stopping) return 'Pump is in stop hold, try later';
    return null;
  }
}

enum BatteryLevel { ok, warning, critical }
