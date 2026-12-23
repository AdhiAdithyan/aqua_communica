import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/config.dart';
import '../../data/providers.dart';
import '../common/theme.dart';
import '../common/widgets.dart';
import '../license/license_card.dart';

class AccountScreen extends ConsumerWidget {
  const AccountScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final u = ref.watch(currentUserProvider);
    final t = Theme.of(context).textTheme;

    Widget row(IconData icon, String title, Widget value) => Padding(
      padding: const EdgeInsets.symmetric(vertical: 12),
      child: Row(
        children: [
          IconTile(icon, size: 36),
          const SizedBox(width: 12),
          Expanded(child: Text(title, style: t.titleSmall)),
          const SizedBox(width: 12),
          Flexible(child: value),
        ],
      ),
    );

    return Scaffold(
      appBar: AppBar(
        title: const AquaTitle('Account', subtitle: 'Profile and session'),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
        children: [
          if (u != null)
            AquaCard(
              child: Row(
                children: [
                  Container(
                    width: 52,
                    height: 52,
                    decoration: const BoxDecoration(
                      color: Aqua.secondaryContainer,
                      shape: BoxShape.circle,
                    ),
                    child: const Icon(
                      Icons.person_outline,
                      color: Aqua.primary,
                      size: 28,
                    ),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(u.name, style: t.titleLarge),
                        Text(
                          u.email,
                          style: Aqua.monoSm.copyWith(
                            color: Aqua.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          const SizedBox(height: 12),
          AquaCard(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
            child: Column(
              children: [
                if (u != null) ...[
                  row(
                    Icons.badge_outlined,
                    'Role',
                    Align(
                      alignment: Alignment.centerRight,
                      child: StatusPill(u.role.label, tone: Tone.primary),
                    ),
                  ),
                  const Divider(),
                ],
                row(
                  Icons.dns_outlined,
                  'Server',
                  Text(
                    AppConfig.apiOrigin,
                    textAlign: TextAlign.end,
                    overflow: TextOverflow.ellipsis,
                    style: Aqua.monoSm.copyWith(color: Aqua.onSurfaceVariant),
                  ),
                ),
              ],
            ),
          ),
          const LicenseCard(),
          if (AppConfig.useFakeData) ...[
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: Aqua.warningContainer,
                borderRadius: BorderRadius.circular(Aqua.rMd),
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Icon(
                    Icons.science_outlined,
                    color: Aqua.onWarningContainer,
                    size: 20,
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Demo data',
                          style: t.titleSmall?.copyWith(
                            color: Aqua.onWarningContainer,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          'Tanks, alerts, history and pump use demo data until the server endpoints are ready.',
                          style: t.bodySmall?.copyWith(
                            color: Aqua.onWarningContainer,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ],
          const SizedBox(height: 24),
          OutlinedButton.icon(
            style: OutlinedButton.styleFrom(foregroundColor: Aqua.error),
            icon: const Icon(Icons.logout),
            label: const Text('Log out'),
            onPressed: () async {
              final note = ref.read(flavorProvider).usesOtp
                  ? 'You will need your password and a new email code to sign in again.'
                  : 'You will need your password to sign in again.';
              final auth = ref.read(authProvider.notifier);
              final ok = await showDialog<bool>(
                context: context,
                builder: (c) => AlertDialog(
                  title: const Text('Log out?'),
                  content: Text(note),
                  actions: [
                    TextButton(
                      onPressed: () => Navigator.pop(c, false),
                      child: const Text('Cancel'),
                    ),
                    FilledButton(
                      style: FilledButton.styleFrom(
                        backgroundColor: Aqua.error,
                      ),
                      onPressed: () => Navigator.pop(c, true),
                      child: const Text('Log out'),
                    ),
                  ],
                ),
              );
              // The screen can be gone once the dialog closes: keep the notifier
              // from before the await, not ref.
              if (ok == true) await auth.logout();
            },
          ),
        ],
      ),
    );
  }
}
