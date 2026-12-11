import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../data/providers.dart';
import '../account/account_screen.dart';
import '../alerts/alerts_screen.dart';
import '../ble/nearby_screen.dart';
import '../devices/register_device_screen.dart';
import '../sites/sites_screen.dart';

class HomeShell extends ConsumerStatefulWidget {
  const HomeShell({super.key});

  @override
  ConsumerState<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends ConsumerState<HomeShell> {
  int _tab = 0;

  @override
  Widget build(BuildContext context) {
    final user = ref.watch(currentUserProvider);
    final production = user?.role.canRegisterDevices ?? false;

    final pages = <(Widget, NavigationDestination)>[
      if (production)
        (
          const RegisterDeviceScreen(),
          const NavigationDestination(icon: Icon(Icons.add_box_outlined), label: 'Register'),
        )
      else
        (
          const SitesScreen(),
          const NavigationDestination(icon: Icon(Icons.water_outlined), label: 'Tanks'),
        ),
      if (!production)
        (
          const AlertsScreen(),
          const NavigationDestination(icon: Icon(Icons.notifications_outlined), label: 'Alerts'),
        ),
      (
        const NearbyScreen(),
        const NavigationDestination(icon: Icon(Icons.bluetooth_searching), label: 'Nearby'),
      ),
      (
        const AccountScreen(),
        const NavigationDestination(icon: Icon(Icons.person_outline), label: 'Account'),
      ),
    ];
    final i = _tab.clamp(0, pages.length - 1);

    return Scaffold(
      body: IndexedStack(index: i, children: [for (final p in pages) p.$1]),
      bottomNavigationBar: NavigationBar(
        selectedIndex: i,
        onDestinationSelected: (v) => setState(() => _tab = v),
        destinations: [for (final p in pages) p.$2],
      ),
    );
  }
}
