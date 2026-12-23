import 'package:aqua_communica/features/auth/otp_screen.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  testWidgets('OTP past its 5-minute window is not submitted', (tester) async {
    var resent = 0;
    await tester.pumpWidget(
      ProviderScope(
        child: MaterialApp(
          home: OtpScreen(
            email: 'a@b.c',
            resend: () async {
              resent++;
              return true;
            },
          ),
        ),
      ),
    );

    // Let the 300 s window run out.
    await tester.pump(const Duration(seconds: 300));
    expect(find.text('The code has expired. Send a new one.'), findsOneWidget);

    // Typing the full code must not reach the server; the expiry message stays.
    await tester.enterText(find.byKey(const Key('otp')), '1234');
    await tester.pump();
    expect(find.text('Enter the 4-digit code.'), findsNothing);
    // Countdown line plus the error note.
    expect(
      find.text('The code has expired. Send a new one.'),
      findsNWidgets(2),
    );
    expect(resent, 0);
  });
}
