import 'package:aqua_communica/features/common/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  Widget app({required bool still}) => MediaQuery(
    data: MediaQueryData(disableAnimations: still),
    child: const Directionality(
      textDirection: TextDirection.ltr,
      child: Center(child: AnimatedBrandMark()),
    ),
  );

  testWidgets('the loading logo moves', (tester) async {
    await tester.pumpWidget(app(still: false));
    await tester.pump(const Duration(milliseconds: 100));
    expect(tester.hasRunningAnimations, isTrue);
    expect(tester.takeException(), isNull);
  });

  testWidgets('it stands still when the phone asks for less motion', (
    tester,
  ) async {
    await tester.pumpWidget(app(still: true));
    await tester.pump();
    expect(tester.hasRunningAnimations, isFalse);
  });

  testWidgets('it stops when less motion is turned on meanwhile', (
    tester,
  ) async {
    await tester.pumpWidget(app(still: false));
    await tester.pumpWidget(app(still: true));
    await tester.pump();
    expect(tester.hasRunningAnimations, isFalse);
  });
}
