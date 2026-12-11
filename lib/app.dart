import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import 'data/providers.dart';
import 'features/auth/login_screen.dart';
import 'features/home/home_shell.dart';

const aquaBlue = Color(0xFF012A6A);

class AquaApp extends ConsumerWidget {
  const AquaApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final auth = ref.watch(authProvider);
    return MaterialApp(
      title: 'AQUA COMMUNICA',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(seedColor: aquaBlue),
        inputDecorationTheme: const InputDecorationTheme(border: OutlineInputBorder()),
      ),
      home: switch (auth) {
        AuthLoading() => const Scaffold(body: Center(child: CircularProgressIndicator())),
        SignedOut(:final notice) => LoginScreen(notice: notice),
        SignedIn() => const HomeShell(),
      },
    );
  }
}
