import 'package:aqua_communica/features/common/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  Widget app(int? level, {bool filling = false, bool still = false}) =>
      MediaQuery(
        data: MediaQueryData(disableAnimations: still),
        child: Directionality(
          textDirection: TextDirection.ltr,
          child: Center(
            child: TankGauge(level: level, size: 196, filling: filling),
          ),
        ),
      );

  testWidgets('the water moves while a level is shown', (tester) async {
    for (final level in [0, 25, 100]) {
      await tester.pumpWidget(app(level, filling: true));
      await tester.pump(const Duration(seconds: 2));
      expect(tester.hasRunningAnimations, isTrue);
      expect(tester.takeException(), isNull);
    }
  });

  testWidgets('nothing moves once there is no level to show', (tester) async {
    await tester.pumpWidget(app(50));
    await tester.pump(const Duration(milliseconds: 100));
    await tester.pumpWidget(app(null));
    await tester.pump();
    expect(tester.hasRunningAnimations, isFalse);
  });

  testWidgets('less motion: the new level shows at once, standing still', (
    tester,
  ) async {
    await tester.pumpWidget(app(50, still: true));
    await tester.pumpWidget(app(75, filling: true, still: true));
    await tester.pump();
    expect(tester.hasRunningAnimations, isFalse);
  });
}
