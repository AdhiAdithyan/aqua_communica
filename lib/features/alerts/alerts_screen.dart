import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../data/models.dart';
import '../../data/providers.dart';
import '../common/theme.dart';
import '../common/widgets.dart';

class AlertsScreen extends ConsumerWidget {
  const AlertsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final alerts = ref.watch(alertsProvider);
    final labels = ref.watch(siteLabelsProvider).value ?? const {};
    return Scaffold(
      appBar: AppBar(
        title: const AquaTitle('Alerts', subtitle: 'Active alerts first'),
      ),
      body: RefreshIndicator(
        // A failed refresh keeps the last list on screen.
        onRefresh: () =>
            ref.refresh(alertsProvider.future).then((_) {}, onError: (_) {}),
        // A failed refresh keeps the last list on screen.
        child: alerts.when(
          skipError: true,
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (e, _) => ListView(
            children: [
              ErrorView(e, onRetry: () => ref.invalidate(alertsProvider)),
            ],
          ),
          data: (list) => list.isEmpty
              ? ListView(
                  children: [
                    if (alerts.hasError)
                      const Padding(
                        padding: EdgeInsets.fromLTRB(16, 12, 16, 0),
                        child: OfflineNote(),
                      ),
                    const Padding(
                      padding: EdgeInsets.all(32),
                      child: Center(child: Text('No alerts.')),
                    ),
                  ],
                )
              : ListView(
                  padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
                  children: [
                    if (alerts.hasError) const OfflineNote(),
                    SectionHeader(
                      'Alerts',
                      trailing:
                          '${list.where((a) => a.active && !a.acked).length} open',
                    ),
                    Card(
                      clipBehavior: Clip.antiAlias,
                      child: Column(
                        children: [
                          for (final (i, a) in list.indexed) ...[
                            if (i > 0) const Divider(),
                            _AlertTile(a, site: labels[a.siteId]),
                          ],
                        ],
                      ),
                    ),
                  ],
                ),
        ),
      ),
    );
  }
}

class _AlertTile extends ConsumerWidget {
  const _AlertTile(this.a, {this.site});
  final AquaAlert a;

  /// Tank or site name (and customer, for staff), when known.
  final String? site;

  static String title(String type) => switch (type) {
    'LOW_WATER' => 'Low water',
    'BATTERY_LOW' => 'Low battery',
    'SENSOR_FAULT' => 'Sensor fault',
    'COMM_LOSS' => 'No data from transmitter',
    _ => type.replaceAll('_', ' '),
  };

  Future<void> _ack(BuildContext context, WidgetRef ref) async {
    // Kept before the awaits: the tile may be gone by the time the ack ends.
    final container = ProviderScope.containerOf(context, listen: false);
    // The dialog owns its controller: it is disposed with the dialog, not
    // while the dialog is still on screen.
    final text = await showDialog<String>(
      context: context,
      builder: (_) => const _AckDialog(),
    );
    if (text == null) return;
    try {
      await ref.read(aquaApiProvider).ackAlert(a.id, note: text);
      container.invalidate(alertsProvider);
    } catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(errorText(e))));
      }
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = Theme.of(context).textTheme;
    final tone = !a.active
        ? Tone.success
        : switch (a.severity) {
            AlertSeverity.critical => Tone.error,
            AlertSeverity.warning => Tone.warning,
            AlertSeverity.info => Tone.primary,
          };
    final c = toneColors(tone);
    return ListTile(
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
      leading: IconTile(
        a.active ? Icons.warning_amber_rounded : Icons.check_circle_outline,
        color: c.fg,
        background: c.bg,
        size: 40,
      ),
      title: Text(
        title(a.type),
        style: t.titleMedium?.copyWith(
          color: a.active ? Aqua.onSurface : Aqua.onSurfaceVariant,
        ),
      ),
      subtitle: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (site != null)
            Text(site!, style: t.bodyMedium?.copyWith(color: Aqua.onSurface)),
          Text(
            [
              if (a.detail != null) a.detail!,
              'Raised ${ago(a.raisedAt)}',
              if (a.clearedAt != null) 'cleared ${ago(a.clearedAt!)}',
              if (a.acked) 'acknowledged${a.note != null ? ': ${a.note}' : ''}',
            ].join(' · '),
            style: t.bodySmall?.copyWith(color: Aqua.onSurfaceVariant),
          ),
        ],
      ),
      trailing: a.active && !a.acked
          ? OutlinedButton(
              style: OutlinedButton.styleFrom(
                minimumSize: const Size(56, 36),
                padding: const EdgeInsets.symmetric(horizontal: 14),
                foregroundColor: Aqua.primary,
                side: const BorderSide(color: Aqua.primary),
              ),
              onPressed: () => _ack(context, ref),
              child: const Text('Ack'),
            )
          : null,
    );
  }
}

/// Asks for the optional note of an acknowledgement. Pops the note ('' when
/// none) on Acknowledge, and nothing on Cancel.
class _AckDialog extends StatefulWidget {
  const _AckDialog();

  @override
  State<_AckDialog> createState() => _AckDialogState();
}

class _AckDialogState extends State<_AckDialog> {
  final _note = TextEditingController();

  @override
  void dispose() {
    _note.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Acknowledge alert'),
      content: TextField(
        controller: _note,
        decoration: const InputDecoration(labelText: 'Note (optional)'),
        maxLines: 2,
        // The server keeps at most 300 characters (views.py ack).
        maxLength: 300,
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(context, _note.text.trim()),
          child: const Text('Acknowledge'),
        ),
      ],
    );
  }
}
