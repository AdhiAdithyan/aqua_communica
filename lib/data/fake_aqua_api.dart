import 'dart:math';

import '../core/api_error.dart';
import 'aqua_api.dart';
import 'customers.dart';
import 'models.dart';

/// Offline server returning spec v1.1 section 12 shapes. Pump rules follow
/// spec 16.4 so the result texts can be seen without hardware.
class FakeAquaApi implements AquaApi {
  /// [staff]: the demo's staff data, so sites set up there have a tank and
  /// take pump commands here too. [customerView]: whether a customer is
  /// signed in, who sees only the demo account's tanks and alerts (staff see
  /// every customer's).
  FakeAquaApi({DateTime Function()? clock, this.staff, this.customerView})
    : _now = clock ?? DateTime.now {
    _tanks = {
      'S1': _FakeTank(lvl: 50, ageS: 40, state: 'OK', battMv: 3050),
      'S2': _FakeTank(
        lvl: 100,
        ageS: 25,
        state: 'OK',
        battMv: 3300,
        flow: true,
      ),
      'S3': _FakeTank(lvl: 25, ageS: 900, state: 'COMM_LOSS', battMv: 2950),
    };
    final n = _now();
    _alerts = [
      {
        'id': 'A1',
        'type': 'COMM_LOSS',
        'severity': 'critical',
        'siteId': 'S3',
        'uid': '20000003',
        'state': 'ACTIVE',
        'raisedAt': n.subtract(const Duration(minutes: 12)).toIso8601String(),
        'detail': 'Gateway not heard for 10 min',
      },
      {
        'id': 'A2',
        'type': 'BATTERY_LOW',
        'severity': 'warning',
        'siteId': 'S1',
        'uid': '10000001',
        'state': 'ACTIVE',
        'raisedAt': n.subtract(const Duration(hours: 3)).toIso8601String(),
        'detail': 'TX battery 3.05 V',
      },
      {
        'id': 'A3',
        'type': 'LOW_WATER',
        'severity': 'info',
        'siteId': 'S2',
        'uid': '10000002',
        'state': 'CLEARED',
        'raisedAt': n.subtract(const Duration(days: 1)).toIso8601String(),
        'clearedAt': n.subtract(const Duration(hours: 20)).toIso8601String(),
      },
    ];
  }

  final DateTime Function() _now;
  final FakeStaffApi? staff;
  final bool Function()? customerView;

  /// Site ids a signed-in demo customer may see, or null for everything.
  Set<String>? get _scope {
    final s = staff;
    if (s == null || customerView?.call() != true) return null;
    return {for (final c in s.demoAccountSites) c.siteId};
  }

  /// A site outside the signed-in demo customer's scope is "not found", as on
  /// the server.
  void _inScope(String siteId) {
    final scope = _scope;
    if (scope != null && !scope.contains(siteId)) {
      throw ApiError('Site not found', status: 404);
    }
  }

  /// A device outside the signed-in demo customer's sites is "not found", as
  /// on the server.
  void _deviceInScope(String uid) {
    final s = staff;
    if (_scope == null || s == null) return;
    final mine = {
      for (final c in s.demoAccountSites)
        for (final d in c.devices) d.uid,
    };
    if (!mine.contains(uid)) throw ApiError('Device not found', status: 404);
  }

  late final Map<String, _FakeTank> _tanks;
  late final List<Map<String, dynamic>> _alerts;
  final _cmds = <String, _FakeCmd>{};
  final _byKey = <String, String>{};
  final _rnd = Random(7);
  var _seq = 0;

  Future<void> _lag() =>
      Future<void>.delayed(const Duration(milliseconds: 250));

  static final _sites = [
    {
      'siteId': 'S1',
      'name': 'Home – overhead tank',
      'location': 'Thrissur',
      'devices': [
        {'uid': '10000001', 'cls': 'TX'},
        {'uid': '50000001', 'cls': 'RX'},
        {'uid': '30000001', 'cls': 'GW'},
      ],
    },
    {
      'siteId': 'S2',
      'name': 'Farm sump',
      'location': 'Palakkad',
      'devices': [
        {'uid': '10000002', 'cls': 'TX'},
        {'uid': '50000002', 'cls': 'RX'},
      ],
    },
    {
      'siteId': 'S3',
      'name': 'Office terrace tank',
      'location': 'Kochi',
      'devices': [
        {'uid': '10000003', 'cls': 'TX'},
        {'uid': '50000003', 'cls': 'RX'},
        {'uid': '20000003', 'cls': 'GW'},
      ],
    },
  ];

  Future<String> _siteOfRx(String rx) async {
    // With staff data, it is the source of truth: a Receiver replaced or
    // removed there must not keep taking commands from the hard-coded sites.
    final s = staff;
    if (s != null) {
      // Only a Receiver takes pump commands, not a Transmitter or Gateway.
      for (final c in await s.customers()) {
        for (final site in c.sites) {
          if (site.devices.any((d) => d.uid == rx && d.cls == 'RX')) {
            return site.siteId;
          }
        }
      }
      throw ApiError('Device not found', status: 404);
    }
    for (final s in _sites) {
      final devices = s['devices'] as List;
      if (devices.any((d) => (d as Map)['uid'] == rx && d['cls'] == 'RX')) {
        return s['siteId'] as String;
      }
    }
    throw ApiError('Device not found', status: 404);
  }

  /// Tank of [siteId]. A site staff set up in the demo gets a fresh tank on
  /// first use; any other unknown site is a 404.
  _FakeTank _tank(String siteId) {
    final s = staff;
    final known = s?.hasSite(siteId) ?? false;
    var t = _tanks[siteId];
    if (t == null) {
      if (!known) throw ApiError('Site not found', status: 404);
      t = _tanks[siteId] = _FakeTank(
        lvl: 50,
        ageS: 30,
        state: 'OK',
        battMv: 3300,
      );
    }
    // Devices can be added and removed at any time.
    t.hasTx = !known || s!.hasTransmitter(siteId);
    return t;
  }

  /// The caller's tanks. With [staff] (the app's demo) these are the demo
  /// account's sites, so a site added or changed on the Home tab shows here.
  @override
  Future<List<Site>> sites() async {
    await _lag();
    final s = staff;
    if (s != null) return [for (final c in s.demoAccountSites) c.asSite];
    return [for (final s in _sites) Site.fromJson(s)];
  }

  @override
  Future<TankLevel> level(String siteId) async {
    await _lag();
    _inScope(siteId);
    final t = _tank(siteId);
    t.tick(_now());
    return TankLevel.fromJson(t.toJson(_now()));
  }

  @override
  Future<DeviceInfo> device(String uid) async {
    await _lag();
    if (uid.isEmpty) throw ApiError('Device not found', status: 404);
    _deviceInScope(uid);
    final offline = uid.startsWith('2');
    return DeviceInfo.fromJson({
      'uid': uid,
      'cls': switch (uid[0]) {
        '1' => 'TX',
        '5' => 'RX',
        _ => 'GW',
      },
      'fw': '1.1.0',
      'online': !offline,
      'reporting': !uid.startsWith('5'),
      'lastSeen': _now()
          .subtract(Duration(seconds: offline ? 900 : 20))
          .toIso8601String(),
    });
  }

  @override
  Future<List<LevelPoint>> levels(
    String txUid,
    DateTime from,
    DateTime to,
    String bucket,
  ) async {
    await _lag();
    _deviceInScope(txUid);
    var step = switch (bucket) {
      '5m' => const Duration(minutes: 5),
      '1h' => const Duration(hours: 1),
      '1d' => const Duration(days: 1),
      _ => const Duration(minutes: 1),
    };
    // Cap the point count (a year of 1 m buckets is ~525k points on the UI
    // isolate): widen the step, keeping the same shape.
    final span = to.difference(from);
    if (span > step * 2000) {
      step = Duration(microseconds: (span.inMicroseconds / 2000).ceil());
    }
    final out = <LevelPoint>[];
    var lvl = 50;
    for (var t = from; t.isBefore(to); t = t.add(step)) {
      final r = _rnd.nextInt(10);
      if (r == 0 && lvl > 0) lvl -= 25;
      if (r == 1 && lvl < 100) lvl += 25;
      out.add(LevelPoint(t, lvl, r == 1));
    }
    return out;
  }

  @override
  Future<List<AquaAlert>> alerts() async {
    await _lag();
    final scope = _scope;
    return [
      for (final a in _alerts)
        if (scope == null || scope.contains(a['siteId'])) AquaAlert.fromJson(a),
    ];
  }

  @override
  Future<void> ackAlert(String id, {String? note}) async {
    await _lag();
    final a = _alerts.firstWhere(
      (x) => x['id'] == id,
      orElse: () => throw ApiError('Alert not found', status: 404),
    );
    _inScope('${a['siteId']}');
    a['ackAt'] = _now().toIso8601String();
    a['ackBy'] = 'me';
    if (note != null && note.isNotEmpty) a['note'] = note;
  }

  @override
  Future<String> sendCommand(
    String rxUid,
    String cmd, {
    required String idempotencyKey,
  }) async {
    await _lag();
    if (cmd != 'PUMP_START' && cmd != 'PUMP_STOP') {
      throw ApiError('Unknown command', status: 400);
    }
    final existing = _byKey[idempotencyKey];
    if (existing != null) return existing;
    final site = await _siteOfRx(rxUid);
    _inScope(site);
    final t = _tank(site);
    final id = 'C${++_seq}';
    _byKey[idempotencyKey] = id;
    _cmds[id] = _FakeCmd(_now(), t.apply(cmd, _now()), site);
    return id;
  }

  @override
  Future<CommandStatus> command(String cmdId) async {
    await _lag();
    final c =
        _cmds[cmdId] ?? (throw ApiError('Command not found', status: 404));
    _inScope(c.siteId);
    // Receiver answers ~3 s after the server sent the command.
    final done = _now().difference(c.at).inSeconds >= 3;
    return CommandStatus(
      cmdId: cmdId,
      state: done ? CommandState.done : CommandState.sent,
      res: done ? c.res : null,
      leftS: done && c.res == 0 ? 600 : null,
    );
  }

  @override
  Future<List<int>> bleCommandFrame(
    String rxUid, {
    required int cmd,
    int arg1 = 0,
    int arg2 = 0,
    required List<int> challenge,
    required String idempotencyKey,
  }) async {
    throw ApiError(
      'Bluetooth pump control needs the real server (demo data is on).',
      status: 501,
    );
  }

  @override
  Future<(List<int>, int)> bleProfileFrame(
    String rxUid, {
    required String profile,
    required String challenge,
    required String idempotencyKey,
  }) async {
    throw ApiError(
      'Bluetooth run-limit control needs the real server (demo data is on).',
      status: 501,
    );
  }

  @override
  Future<(List<int>, String)> bleWifiFrame(
    String rxUid, {
    required List<int> challenge,
    required String ssid,
    required String password,
    required String ip,
    required String mask,
    required String router,
    required String peerIp,
    required int port,
    required String idempotencyKey,
  }) async {
    throw ApiError(
      'Bluetooth Wi-Fi set-up needs the real server (demo data is on).',
      status: 501,
    );
  }
}

class _FakeCmd {
  _FakeCmd(this.at, this.res, this.siteId);
  final DateTime at;
  final int res;
  final String siteId;
}

class _FakeTank {
  _FakeTank({
    required this.lvl,
    required this.ageS,
    required this.state,
    this.battMv,
    this.flow = false,
  });
  int lvl, ageS;
  String state;
  int? battMv;
  bool flow;

  /// Without a Transmitter there is no reading at all.
  bool hasTx = true;
  String phase = 'IDLE';
  DateTime? runUntil, holdUntil;
  DateTime? _base;

  void tick(DateTime now) {
    _base ??= now;
    if (runUntil != null && now.isAfter(runUntil!)) {
      phase = 'STOPPING';
      runUntil = null;
      holdUntil = now.add(const Duration(minutes: 1));
    }
    if (holdUntil != null && now.isAfter(holdUntil!)) {
      phase = 'IDLE';
      holdUntil = null;
    }
  }

  bool get fresh => hasTx && ageS <= 600 && state == 'OK';

  int apply(String cmd, DateTime now) {
    tick(now);
    if (cmd == 'PUMP_STOP') {
      if (phase != 'RUNNING') return 6;
      phase = 'STOPPING';
      runUntil = null;
      holdUntil = now.add(const Duration(minutes: 1));
      return 0;
    }
    if (!fresh) return 1;
    if (lvl == 100) return 2;
    if (phase == 'STOPPING') return 3;
    phase = 'RUNNING';
    runUntil = now.add(const Duration(minutes: 10));
    return 0;
  }

  Map<String, dynamic> toJson(DateTime now) => {
    'tx': '',
    'lvl': hasTx ? lvl : null,
    'flow': hasTx && flow || phase == 'RUNNING',
    'patFault': false,
    'lowAlarm': hasTx && lvl <= 25,
    'batt': null,
    'battMv': hasTx ? battMv : null,
    'at': hasTx
        ? now.subtract(Duration(seconds: ageS)).toIso8601String()
        : null,
    'ageS': hasTx ? ageS : null,
    // No Transmitter: no reading, so the server's no-data state.
    'state': hasTx ? state : 'WAIT_FRESH',
    'pump': {
      'phase': phase,
      'leftS': runUntil == null ? 0 : runUntil!.difference(now).inSeconds,
    },
  };
}
