import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import 'data/license.dart';
import 'data/providers.dart';
import 'features/auth/login_screen.dart';
import 'features/auth/splash_screen.dart';
import 'features/common/theme.dart';
import 'features/common/app_footer.dart';
import 'features/home/home_shell.dart';
import 'features/license/license_screen.dart';

final _navigator = GlobalKey<NavigatorState>();

class AquaApp extends ConsumerStatefulWidget {
  const AquaApp({super.key});

  @override
  ConsumerState<AquaApp> createState() => _AquaAppState();
}

class _AquaAppState extends ConsumerState<AquaApp> {
  late final _lifecycle = AppLifecycleListener(
    onResume: () => ref.read(licenseProvider.notifier).check(),
  );

  @override
  void initState() {
    super.initState();
    _lifecycle; // starts listening
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final auth = ref.watch(authProvider);
    final license = ref.watch(licenseProvider);
    // The license page replaces everything, also when it ends during use.
    ref.listen(licenseProvider, (prev, next) {
      if (prev is LicenseValid && next is LicenseRequired) {
        _navigator.currentState?.popUntil((r) => r.isFirst);
      }
    });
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
      // The device ID and version line sits under every screen.
      builder: (context, child) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Expanded(child: child ?? const SizedBox.shrink()),
          const DeviceFooter(),
        ],
      ),
      home: switch (license) {
        LicenseLoading() => const SplashScreen(),
        LicenseRequired() => const LicenseScreen(),
        LicenseNotNeeded() || LicenseValid() => switch (auth) {
          AuthLoading() => const SplashScreen(),
          SignedOut(:final notice) => LoginScreen(notice: notice),
          SignedIn() => const HomeShell(),
        },
      },
    );
  }
}
