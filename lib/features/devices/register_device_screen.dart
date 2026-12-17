import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../data/label_printer.dart';
import '../../data/providers.dart';
import '../common/theme.dart';
import '../common/widgets.dart';
import 'device_service_screen.dart';
import 'give_life_screen.dart';
import 'given_devices_screen.dart';
import 'printer_screen.dart';

/// Production's Register tab. The server creates every device identity, so
/// nothing is typed in or imported here.
class RegisterDeviceScreen extends ConsumerWidget {
  const RegisterDeviceScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = Theme.of(context).textTheme;
    return Scaffold(
      appBar: AppBar(
        title: AquaTitle(
          'Register device',
          subtitle: ref.watch(currentUserProvider)?.email,
        ),
        actions: [
          if (ref.watch(labelPrinterProvider).supported)
            IconButton(
              key: const Key('printer'),
              tooltip: 'Printer',
              icon: const Icon(Icons.print_outlined),
              onPressed: () => Navigator.of(context).push(
                MaterialPageRoute<void>(builder: (_) => const PrinterScreen()),
              ),
            ),
        ],
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text('Add AQUA products', style: t.headlineMedium),
            const SizedBox(height: 4),
            Text(
              'Switch on the blank device and keep the phone close to it. The '
              'server creates its serial number and the app sends it to the '
              'device over Bluetooth.',
              style: t.bodyMedium?.copyWith(color: Aqua.onSurfaceVariant),
            ),
            const SizedBox(height: 24),
            FilledButton.icon(
              key: const Key('giveLife'),
              icon: const Icon(Icons.bolt),
              label: const Text('Give Life To Device'),
              onPressed: () => Navigator.of(context).push(
                MaterialPageRoute<void>(builder: (_) => const GiveLifeScreen()),
              ),
            ),
            for (final (action, icon) in const [
              (DeviceAction.reset, Icons.restart_alt),
              (DeviceAction.replace, Icons.swap_horiz),
            ]) ...[
              const SizedBox(height: 12),
              OutlinedButton.icon(
                key: Key('${action.name}Device'),
                icon: Icon(icon),
                label: Text(action.title),
                onPressed: () => Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) => DeviceServiceScreen(action),
                  ),
                ),
              ),
            ],
            const SizedBox(height: 12),
            OutlinedButton.icon(
              key: const Key('completedDevices'),
              icon: const Icon(Icons.history),
              label: const Text('Completed devices'),
              onPressed: () => Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) => const GivenDevicesScreen(),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
