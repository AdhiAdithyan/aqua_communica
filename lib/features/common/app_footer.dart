import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/config.dart';
import '../../data/license.dart';
import 'theme.dart';

/// Bottom line of the app: the device ID (as sent through the license, fetched
/// as in SIL WhatsApp) and the application version.
class DeviceFooter extends ConsumerWidget {
  const DeviceFooter({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final id = ref.watch(licenseDeviceIdProvider);
    final shown = id.when(
      data: (v) => v,
      loading: () => '…',
      error: (e, s) => 'unavailable',
    );
    // The footer sits outside every Scaffold and Material, so it gets its own
    // Material, background and text style (no debug underline).
    return Material(
      color: Aqua.background,
      child: DecoratedBox(
        decoration: const BoxDecoration(
          border: Border(top: BorderSide(color: Aqua.outlineVariant)),
        ),
        child: SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
            child: Text(
              'Device ID $shown · Version ${AppConfig.appVersion}',
              textAlign: TextAlign.center,
              style: Aqua.monoMd.copyWith(
                fontSize: 13,
                color: Aqua.onSurface,
                decoration: TextDecoration.none,
              ),
            ),
          ),
        ),
      ),
    );
  }
}
