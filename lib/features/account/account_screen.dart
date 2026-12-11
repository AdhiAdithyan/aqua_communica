import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/config.dart';
import '../../data/providers.dart';

class AccountScreen extends ConsumerWidget {
  const AccountScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final u = ref.watch(currentUserProvider);
    return Scaffold(
      appBar: AppBar(title: const Text('Account')),
      body: ListView(children: [
        if (u != null) ...[
          ListTile(leading: const Icon(Icons.person), title: Text(u.name), subtitle: Text(u.email)),
          ListTile(leading: const Icon(Icons.badge_outlined), title: const Text('Role'), trailing: Text(u.role.label)),
        ],
        ListTile(
          leading: const Icon(Icons.dns_outlined),
          title: const Text('Server'),
          subtitle: Text(AppConfig.apiOrigin),
        ),
        if (AppConfig.useFakeData)
          const ListTile(
            leading: Icon(Icons.science_outlined),
            title: Text('Demo data'),
            subtitle: Text('Tanks, alerts, history and pump use demo data until the server endpoints are ready.'),
          ),
        const Divider(),
        ListTile(
          leading: const Icon(Icons.logout),
          title: const Text('Log out'),
          onTap: () async {
            final ok = await showDialog<bool>(
              context: context,
              builder: (c) => AlertDialog(
                title: const Text('Log out?'),
                actions: [
                  TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Cancel')),
                  FilledButton(onPressed: () => Navigator.pop(c, true), child: const Text('Log out')),
                ],
              ),
            );
            if (ok == true) await ref.read(authProvider.notifier).logout();
          },
        ),
      ]),
    );
  }
}
