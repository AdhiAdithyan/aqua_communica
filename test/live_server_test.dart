// Runs the app's HTTP API classes against a real AQUA server (the Django
// backend's /api/v1 data API). Skipped unless the server and a session token
// are given, so the normal `flutter test` run never needs a server:
//
//   flutter test test/live_server_test.dart \
//     --dart-define=LIVE_ORIGIN=http://127.0.0.1:8000 \
//     --dart-define=LIVE_TOKEN=<access token of a parent_user with one site>
//
// The site must have a Transmitter (uid 10000001), a Receiver (uid 50000001)
// and a Gateway, with a recent record: the backend's seed data for local runs.
//
// The pump and Bluetooth-signing tests act on the Receiver (a pump start, a
// signed start frame), so they run only with LIVE_PUMP=true, against a
// local test server. Never set it for a production server.
import 'package:aqua_communica/core/token_store.dart';
import 'package:aqua_communica/core/api_client.dart';
import 'package:aqua_communica/data/aqua_api.dart';
import 'package:aqua_communica/data/customers.dart';
import 'package:aqua_communica/data/models.dart';
import 'package:flutter_test/flutter_test.dart';

const _origin = String.fromEnvironment('LIVE_ORIGIN');
const _token = String.fromEnvironment('LIVE_TOKEN');
final String? _skip = (_origin.isEmpty || _token.isEmpty)
    ? 'set LIVE_ORIGIN and LIVE_TOKEN to run'
    : null;
const _livePump = bool.fromEnvironment('LIVE_PUMP');
final String? _pumpSkip = _livePump
    ? null
    : 'pump and signing tests act on the Receiver: set LIVE_PUMP=true (test servers only)';

void main() {
  late HttpAquaApi api;
  late HttpStaffApi staff;

  setUpAll(() async {
    final tokens = MemoryTokenStore();
    await tokens.save(access: _token);
    final dio = buildDio(
      tokens: tokens,
      onSessionExpired: () {},
      baseUrl: _origin,
      retryDelays: const [],
    );
    api = HttpAquaApi(dio);
    staff = HttpStaffApi(dio);
  });

  group('live data API', () {
    test('sites: the tank with its devices', () async {
      final sites = await api.sites();
      expect(sites, isNotEmpty);
      final site = sites.first;
      expect(site.siteId, isNotEmpty);
      expect(site.devices.map((d) => d.cls), containsAll(['TX', 'RX', 'GW']));
    });

    test('level: reads the newest record of the transmitter', () async {
      final sites = await api.sites();
      final level = await api.level(sites.first.siteId);
      expect(level.tx, '10000001');
      expect(level.lvl, isNotNull);
      expect(level.state, isIn(['OK', 'COMM_LOSS', 'SENSOR_FAULT']));
      expect(level.ageS, isNonNegative);
    });

    test('device: a transmitter shows online with a last-seen time', () async {
      final d = await api.device('10000001');
      expect(d.cls, 'TX');
      expect(d.lastSeen, isNotNull);
    });

    test('levels: history points for the last day', () async {
      final to = DateTime.now().toUtc();
      final points = await api.levels(
        '10000001',
        to.subtract(const Duration(days: 1)),
        to,
        '5m',
      );
      expect(points, isA<List<LevelPoint>>());
    });

    test('alerts: list parses', () async {
      final alerts = await api.alerts();
      expect(alerts, isA<List<AquaAlert>>());
    });

    test(
      'pump command: accepted with a command id, then a status',
      skip: _pumpSkip,
      () async {
        final id = await api.sendCommand(
          '50000001',
          'PUMP_START',
          idempotencyKey: 'live-test-${DateTime.now().microsecondsSinceEpoch}',
        );
        expect(id, isNotEmpty);
        final st = await api.command(id);
        expect(st.cmdId, id);
        expect(st.state, isIn(CommandState.values));
      },
    );

    test(
      'ble-command: returns a 32-byte signed frame',
      skip: _pumpSkip,
      () async {
        final frame = await api.bleCommandFrame(
          '50000001',
          cmd: 1,
          challenge: const [0, 1, 2, 3, 4, 5, 6, 7],
          idempotencyKey: 'live-ble-${DateTime.now().microsecondsSinceEpoch}',
        );
        expect(frame.length, 32);
      },
    );
  }, skip: _skip);

  group('live staff/customer API', () {
    test('customers/me: the own account with its sites and settings', () async {
      final me = await staff.myAccount();
      expect(me.sites, isNotEmpty);
      final site = me.sites.first;
      expect(site.settings.pumpMaxRunMin, isPositive);
      expect(me.users, isNotEmpty);
    });
  }, skip: _skip);
}
