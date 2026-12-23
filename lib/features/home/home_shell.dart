import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../data/models.dart';
import '../../data/providers.dart';
import '../account/account_screen.dart';
import '../alerts/alerts_screen.dart';
import '../ble/nearby_screen.dart';
import '../common/theme.dart';
import '../customers/customers_screen.dart';
import '../customers/my_home_screen.dart';
import '../devices/register_device_screen.dart';
import '../sites/sites_screen.dart';

class HomeShell extends ConsumerStatefulWidget {
  const HomeShell({super.key});

  @override
  ConsumerState<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends ConsumerState<HomeShell> {
  /// Selected tab by its label, so a change of the tab list keeps the same tab.
  String? _tabLabel;

  @override
  Widget build(BuildContext context) {
    final user = ref.watch(currentUserProvider);
    final production = user?.role.canRegisterDevices ?? false;
    final staff = user?.role.canManageCustomers ?? false;
    final customer = user?.role.isCustomer ?? false;

    final pages = <(Widget, NavigationDestination)>[
      if (staff)
        (
          const CustomersScreen(),
          const NavigationDestination(
            icon: Icon(Icons.people_outline),
            selectedIcon: Icon(Icons.people),
            label: 'Customers',
          ),
        )
      else if (production)
        (
          const RegisterDeviceScreen(),
          const NavigationDestination(
            icon: Icon(Icons.add_box_outlined),
            selectedIcon: Icon(Icons.add_box),
            label: 'Register',
          ),
        )
      else
        (
          const SitesScreen(),
          const NavigationDestination(
            icon: Icon(Icons.water_drop_outlined),
            selectedIcon: Icon(Icons.water_drop),
            label: 'Tanks',
          ),
        ),
      if (customer)
        (
          const MyHomeScreen(),
          const NavigationDestination(
            icon: Icon(Icons.home_outlined),
            selectedIcon: Icon(Icons.home),
            label: 'Home',
          ),
        ),
      if (!production)
        (
          const AlertsScreen(),
          const NavigationDestination(
            icon: Icon(Icons.notifications_outlined),
            selectedIcon: Icon(Icons.notifications),
            label: 'Alerts',
          ),
        ),
      (
        const NearbyScreen(),
        const NavigationDestination(
          icon: Icon(Icons.sensors_outlined),
          selectedIcon: Icon(Icons.sensors),
          label: 'Nearby',
        ),
      ),
      (
        const AccountScreen(),
        const NavigationDestination(
          icon: Icon(Icons.manage_accounts_outlined),
          selectedIcon: Icon(Icons.manage_accounts),
          label: 'Account',
        ),
      ),
    ];
    // A family member (child_user) sees the Home tab only; the pump is opened
    // from it ("Open live tank"), and log out is on that page.
    if (user?.role == UserRole.childUser) {
      pages.removeWhere((p) => p.$2.label != 'Home');
    }
    var i = _tabLabel == null
        ? 0
        : pages.indexWhere((p) => p.$2.label == _tabLabel);
    if (i < 0) i = 0;

    return Scaffold(
      body: IndexedStack(
        index: i,
        children: [
          // Hidden tabs keep their state but stop animating (battery).
          for (final (k, p) in pages.indexed)
            TickerMode(enabled: k == i, child: p.$1),
        ],
      ),
      bottomNavigationBar: pages.length < 2
          ? null
          : DecoratedBox(
              decoration: const BoxDecoration(
                border: Border(top: BorderSide(color: Aqua.outlineVariant)),
              ),
              child: NavigationBar(
                selectedIndex: i,
                onDestinationSelected: (v) =>
                    setState(() => _tabLabel = pages[v].$2.label),
                destinations: [for (final p in pages) p.$2],
              ),
            ),
    );
  }
}
