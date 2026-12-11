import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../data/models.dart';
import '../../data/providers.dart';
import '../common/widgets.dart';

class AlertsScreen extends ConsumerWidget {
  const AlertsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final alerts = ref.watch(alertsProvider);
    return Scaffold(
      appBar: AppBar(title: const Text('Alerts')),
      body: RefreshIndicator(
        onRefresh: () async => ref.invalidate(alertsProvider),
        child: alerts.when(
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (e, _) => ListView(children: [ErrorView(e, onRetry: () => ref.invalidate(alertsProvider))]),
          data: (list) => list.isEmpty
              ? ListView(children: const [
                  Padding(padding: EdgeInsets.all(32), child: Center(child: Text('No alerts.'))),
                ])
              : ListView.builder(
                  itemCount: list.length,
                  itemBuilder: (_, i) => _AlertTile(list[i]),
                ),
        ),
      ),
    );
  }
}

class _AlertTile extends ConsumerWidget {
  const _AlertTile(this.a);
  final AquaAlert a;

  static String title(String type) => switch (type) {
        'DEVICE_OFFLINE' => 'Device offline',
        'LOW_WATER' => 'Low water',
        'LOW_BATTERY' => 'Low battery',
        'SENSOR_FAULT' => 'Sensor fault',
        'COMM_LOSS' => 'No data from transmitter',
        _ => type.replaceAll('_', ' '),
      };

  Future<void> _ack(BuildContext context, WidgetRef ref) async {
    final note = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Acknowledge alert'),
        content: TextField(
          controller: note,
          decoration: const InputDecoration(labelText: 'Note (optional)'),
          maxLines: 2,
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(c, true), child: const Text('Acknowledge')),
        ],
      ),
    );
    if (ok != true) return;
    try {
      await ref.read(aquaApiProvider).ackAlert(a.id, note: note.text.trim());
      ref.invalidate(alertsProvider);
    } catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(errorText(e))));
      }
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final color = !a.active
        ? Colors.grey
        : switch (a.severity) {
            AlertSeverity.critical => Colors.red,
            AlertSeverity.warning => Colors.orange,
            AlertSeverity.info => Colors.blue,
          };
    return ListTile(
      leading: Icon(a.active ? Icons.warning_amber : Icons.check_circle_outline, color: color),
      title: Text(title(a.type), style: TextStyle(color: a.active ? null : Colors.grey)),
      subtitle: Text([
        if (a.detail != null) a.detail!,
        'Raised ${ago(a.raisedAt)}',
        if (a.clearedAt != null) 'cleared ${ago(a.clearedAt!)}',
        if (a.acked) 'acknowledged${a.note != null ? ': ${a.note}' : ''}',
      ].join(' · ')),
      trailing: a.active && !a.acked
          ? TextButton(onPressed: () => _ack(context, ref), child: const Text('Ack'))
          : null,
    );
  }
}
