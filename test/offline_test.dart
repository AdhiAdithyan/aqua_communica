import 'package:aqua_communica/core/api_error.dart';
import 'package:aqua_communica/data/fake_aqua_api.dart';
import 'package:aqua_communica/data/models.dart';
import 'package:aqua_communica/data/providers.dart';
import 'package:aqua_communica/features/common/theme.dart';
import 'package:aqua_communica/features/tank/tank_detail_screen.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

/// Answers the first level request, then loses the connection.
class DroppingApi extends FakeAquaApi {
  int calls = 0;
  bool offline = false;

  @override
  Future<TankLevel> level(String siteId) async {
    calls++;
    if (offline) throw ApiError('No connection to the server.', offline: true);
    return super.level(siteId);
  }
}

void main() {
  testWidgets('the tank keeps its last reading when a refresh fails', (
    t,
  ) async {
    final api = DroppingApi();
    final site = Site(
      siteId: 'S1',
      name: 'Home – overhead tank',
      devices: [
        SiteDevice(uid: '10000001', cls: 'TX'),
        SiteDevice(uid: '50000001', cls: 'RX'),
      ],
    );
    await t.pumpWidget(
      ProviderScope(
        overrides: [aquaApiProvider.overrideWithValue(api)],
        child: MaterialApp(
          theme: Aqua.theme(),
          home: TankDetailScreen(site: site),
        ),
      ),
    );
    await t.pump(const Duration(seconds: 1));
    expect(find.text('50 %'), findsWidgets);
    expect(find.byIcon(Icons.cloud_off), findsNothing);

    // Next poll (30 s) fails: the reading stays, with a note.
    api.offline = true;
    await t.pump(const Duration(seconds: 31));
    await t.pump(const Duration(seconds: 1));
    expect(api.calls, 2);
    expect(find.text('50 %'), findsWidgets);
    expect(
      find.textContaining('No connection. Showing the last update'),
      findsOneWidget,
    );

    // Signal back: the note goes away.
    api.offline = false;
    await t.pump(const Duration(seconds: 31));
    await t.pump(const Duration(seconds: 1));
    expect(find.textContaining('No connection'), findsNothing);

    await t.pumpWidget(const SizedBox());
  });
}
