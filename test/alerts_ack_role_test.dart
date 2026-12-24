// Alerts: a child_user (family member) sees alerts but has no Ack button (D-11).
import 'package:aqua_communica/data/fake_aqua_api.dart';
import 'package:aqua_communica/data/models.dart';
import 'package:aqua_communica/data/providers.dart';
import 'package:aqua_communica/features/alerts/alerts_screen.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

AquaAlert _alert() => AquaAlert(
  id: 'a1',
  type: 'LOW_WATER',
  severity: AlertSeverity.warning,
  siteId: 's1',
  uid: 'u1',
  active: true,
  raisedAt: DateTime(2026, 12, 1),
);

Future<void> _pump(WidgetTester t, UserRole role) async {
  await t.pumpWidget(
    ProviderScope(
      overrides: [
        aquaApiProvider.overrideWithValue(FakeAquaApi()),
        currentUserProvider.overrideWithValue(
          AppUser(
            id: 1,
            email: 'x@example.in',
            firstName: 'X',
            lastName: 'Y',
            role: role,
          ),
        ),
        alertsProvider.overrideWith((ref) => Stream.value([_alert()])),
        siteLabelsProvider.overrideWith((ref) async => <String, String>{}),
      ],
      child: const MaterialApp(home: AlertsScreen()),
    ),
  );
  await t.pumpAndSettle();
}

void main() {
  testWidgets('child_user sees the alert but no Ack button', (t) async {
    await _pump(t, UserRole.childUser);
    expect(find.text('Ack'), findsNothing);
  });

  testWidgets('parent_user keeps the Ack button', (t) async {
    await _pump(t, UserRole.parentUser);
    expect(find.text('Ack'), findsOneWidget);
  });
}
