import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import 'data/providers.dart';
import 'features/auth/login_screen.dart';
import 'features/auth/splash_screen.dart';
import 'features/common/theme.dart';
import 'features/home/home_shell.dart';

class AquaApp extends ConsumerWidget {
  const AquaApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final auth = ref.watch(authProvider);
    return MaterialApp(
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
