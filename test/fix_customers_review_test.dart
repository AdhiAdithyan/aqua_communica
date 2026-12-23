// Alerts: while an acknowledgement is in flight, Ack is disabled, so a second
// tap cannot open a second dialog or send a second ack.
import 'dart:async';

import 'package:aqua_communica/data/fake_aqua_api.dart';
import 'package:aqua_communica/data/models.dart';
import 'package:aqua_communica/data/providers.dart';
import 'package:aqua_communica/features/alerts/alerts_screen.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

/// An ack that does not finish until the test completes [gate].
class _GatedAck extends FakeAquaApi {
  final gate = Completer<void>();
  int acks = 0;

  @override
  Future<void> ackAlert(String id, {String? note}) {
    acks++;
    return gate.future;
  }
}

void main() {
  testWidgets('Ack is disabled while the ack is in flight', (t) async {
    final api = _GatedAck();
    addTearDown(() {
      if (!api.gate.isCompleted) api.gate.complete();
    });
    final alert = AquaAlert(
      id: 'a1',
      type: 'LOW_WATER',
      severity: AlertSeverity.warning,
      siteId: 's1',
      uid: 'u1',
      active: true,
      raisedAt: DateTime(2026, 12, 1),
    );
    await t.pumpWidget(
      ProviderScope(
        overrides: [
          aquaApiProvider.overrideWithValue(api),
          alertsProvider.overrideWith((ref) => Stream.value([alert])),
          siteLabelsProvider.overrideWith((ref) async => <String, String>{}),
        ],
        child: const MaterialApp(home: AlertsScreen()),
      ),
    );
    await t.pumpAndSettle();

    await t.tap(find.text('Ack'));
    await t.pumpAndSettle();
    await t.tap(find.text('Acknowledge'));
    await t.pumpAndSettle();

    // The ack is still pending: the button is disabled, no second dialog.
    final ack = t.widget<OutlinedButton>(
      find.widgetWithText(OutlinedButton, 'Ack'),
    );
    expect(ack.onPressed, isNull);
    expect(find.text('Acknowledge alert'), findsNothing);
    expect(api.acks, 1);
  });
}
