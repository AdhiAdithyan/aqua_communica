import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../data/auth_repository.dart' show deviceTypes;
import '../../data/device_export.dart';
import '../../data/given_devices.dart';
import '../common/theme.dart';
import '../common/widgets.dart';
import 'print_label.dart';

/// Production: every device set up on this phone, newest first. Those reset or
/// replaced on this phone are marked.
class GivenDevicesScreen extends ConsumerStatefulWidget {
  const GivenDevicesScreen({super.key});

  @override
  ConsumerState<GivenDevicesScreen> createState() => _GivenDevicesScreenState();
}

class _GivenDevicesScreenState extends ConsumerState<GivenDevicesScreen> {
  String _query = '';

  /// Null: every type.
  String? _type;
  bool _exporting = false;

  Future<void> _export(BuildContext button, List<GivenDevice> devices) async {
    final box = button.findRenderObject() as RenderBox?;
    final messenger = ScaffoldMessenger.of(context);
    setState(() => _exporting = true);
    try {
      await ref.read(shareCsvProvider)(
        'completed-devices-'
        '${DateFormat('yyyyMMdd-HHmm').format(DateTime.now())}.csv',
        devicesCsv(devices),
        box == null ? null : box.localToGlobal(Offset.zero) & box.size,
      );
    } catch (_) {
      messenger.showSnackBar(
        const SnackBar(content: Text('The list could not be exported.')),
      );
    } finally {
      if (mounted) setState(() => _exporting = false);
    }
  }

  bool _matches(GivenDevice g) => [
    g.identity.serialNumber,
    g.identity.uid,
    g.identity.bluetoothName,
  ].any((v) => v.toLowerCase().contains(_query));

  @override
  Widget build(BuildContext context) {
    final all = ref.watch(givenDevicesProvider);
    final t = Theme.of(context).textTheme;
    return Scaffold(
      appBar: AppBar(title: const Text('Completed devices')),
      body: SafeArea(
        child: switch (all) {
          AsyncData(:final value) when value.isEmpty => const Padding(
            padding: EdgeInsets.all(16),
            child: NoteBox(
              'No device has been set up on this phone yet.',
              icon: Icons.info_outline,
            ),
          ),
          AsyncData(:final value) => _list(value, t),
          AsyncError() => Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              children: [
                const NoteBox(
                  'The saved devices could not be read.',
                  icon: Icons.error_outline,
                  tone: Tone.error,
                ),
                TextButton(
                  onPressed: () => ref.invalidate(givenDevicesProvider),
                  child: const Text('Try again'),
                ),
              ],
            ),
          ),
          _ => const Center(child: CircularProgressIndicator()),
        },
      ),
    );
  }

  Widget _list(List<GivenDevice> all, TextTheme t) {
    // The counts follow the search, so they say what each chip would show.
    final matching = all.where(_matches).toList();
    int count(String? type) => type == null
        ? matching.length
        : matching.where((g) => g.identity.deviceType == type).length;
    final shown = [
      for (final g in matching)
        if (_type == null || g.identity.deviceType == _type) g,
    ];
    // Pump controllers cannot be created in the app.
    final types = [
      null,
      ...deviceTypes.keys.where((k) => k != 'pump_controller'),
    ];
    return ListView.builder(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
      itemCount: shown.length + 1,
      itemBuilder: (context, i) {
        if (i == 0) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              TextField(
                key: const Key('searchDevices'),
                decoration: const InputDecoration(
                  hintText: 'Search serial number, UID or Bluetooth name',
                  prefixIcon: Icon(Icons.search, size: 20),
                ),
                onChanged: (v) =>
                    setState(() => _query = v.trim().toLowerCase()),
              ),
              const SizedBox(height: 12),
              Wrap(
                spacing: 8,
                children: [
                  for (final type in types)
                    ChoiceChip(
                      key: Key('filter-${type ?? 'all'}'),
                      label: Text(
                        '${type == null ? 'All' : deviceTypes[type]} '
                        '(${count(type)})',
                      ),
                      selected: _type == type,
                      onSelected: (_) => setState(() => _type = type),
                    ),
                ],
              ),
              SectionHeader('On this phone', trailing: '${shown.length}'),
              if (shown.isEmpty)
                const Text('No matching device.')
              else ...[
                Builder(
                  builder: (button) => OutlinedButton.icon(
                    key: const Key('exportDevices'),
                    onPressed: _exporting ? null : () => _export(button, shown),
                    icon: const Icon(Icons.ios_share),
                    label: Text(
                      'Export ${shown.length} '
                      '${shown.length == 1 ? 'device' : 'devices'} (CSV)',
                    ),
                  ),
                ),
                const SizedBox(height: 12),
              ],
            ],
          );
        }
        final g = shown[i - 1], d = g.identity;
        return Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: AquaCard(
            onTap: () => Navigator.of(
              context,
            ).push(MaterialPageRoute<void>(builder: (_) => _DetailScreen(g))),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(d.serialNumber, style: t.titleSmall),
                      Text(
                        '${deviceTypes[d.deviceType] ?? d.deviceType} · '
                        '${DateFormat('d MMM yyyy, HH:mm').format(g.at)}',
                        style: t.bodySmall?.copyWith(
                          color: Aqua.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
                if (g.end case final end?) ...[
                  StatusPill(end.label, tone: _tone(end)),
                  const SizedBox(width: 4),
                ],
                const Icon(Icons.chevron_right),
              ],
            ),
          ),
        );
      },
    );
  }
}

Tone _tone(GivenEnd end) => switch (end) {
  GivenEnd.reset => Tone.error,
  GivenEnd.replaced => Tone.warning,
};

class _DetailScreen extends StatelessWidget {
  const _DetailScreen(this.device);
  final GivenDevice device;

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: Text(
        device.identity.serialNumber,
        maxLines: 2,
        overflow: TextOverflow.ellipsis,
      ),
    ),
    body: SafeArea(
      child: ListView(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
        children: [
          if (device.end case final end?) ...[
            NoteBox(
              switch (end) {
                GivenEnd.reset =>
                  'This device was reset. Its serial number is not valid any '
                      'more.',
                GivenEnd.replaced =>
                  'This device was replaced. Another device uses its serial '
                      'number now.',
              },
              icon: Icons.info_outline,
              tone: _tone(end),
            ),
            const SizedBox(height: 16),
          ],
          AquaCard(child: DeviceDetails(device)),
          const SizedBox(height: 16),
          PrintLabel(device),
        ],
      ),
    ),
  );
}
