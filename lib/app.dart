import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import 'data/providers.dart';
import 'features/auth/login_screen.dart';
import 'features/auth/splash_screen.dart';
import 'features/common/theme.dart';
import 'features/home/home_shell.dart';

final _navigator = GlobalKey<NavigatorState>();

class AquaApp extends ConsumerWidget {
  const AquaApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final auth = ref.watch(authProvider);
    // Logout or session expiry swaps `home`, but screens pushed on top of it
    // (tank, customer, import...) would stay over the sign-in page: close
    // them.
    ref.listen(authProvider, (prev, next) {
      if (prev is SignedIn && next is! SignedIn) {
        _navigator.currentState?.popUntil((r) => r.isFirst);
      }
    });
    return MaterialApp(
      navigatorKey: _navigator,
      title: ref.watch(flavorProvider).appName,
      debugShowCheckedModeBanner: false,
      theme: Aqua.theme(),
      home: switch (auth) {
        AuthLoading() => const SplashScreen(),
        SignedOut(:final notice) => LoginScreen(notice: notice),
        SignedIn() => const HomeShell(),
      },
    );
  }
}
