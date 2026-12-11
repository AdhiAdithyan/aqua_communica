import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../data/level_rules.dart';
import '../../data/models.dart';
import '../../data/providers.dart';
import '../../data/pump_controller.dart';
import '../common/widgets.dart';
import '../history/history_screen.dart';

class TankDetailScreen extends ConsumerWidget {
  const TankDetailScreen({super.key, required this.site});
  final Site site;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final level = ref.watch(levelProvider(site.siteId));
    final rx = site.byCls('RX');
    final tx = site.byCls('TX');
    return Scaffold(
      appBar: AppBar(title: Text(site.name)),
      body: RefreshIndicator(
        onRefresh: () async => ref.invalidate(levelProvider(site.siteId)),
        child: level.when(
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (e, _) =>
              ListView(children: [ErrorView(e, onRetry: () => ref.invalidate(levelProvider(site.siteId)))]),
          data: (l) {
            final v = LevelView(l);
            return ListView(padding: const EdgeInsets.all(16), children: [
              _LevelCard(v),
              const SizedBox(height: 12),
              _InfoCard(v, site),
              const SizedBox(height: 12),
              if (rx != null) _PumpCard(v, rx.uid),
              const SizedBox(height: 12),
              if (tx != null)
                OutlinedButton.icon(
                  icon: const Icon(Icons.show_chart),
                  label: const Text('Level history'),
                  onPressed: () => Navigator.of(context).push(MaterialPageRoute<void>(
                      builder: (_) => HistoryScreen(txUid: tx.uid, title: site.name))),
                ),
            ]);
          },
        ),
      ),
    );
  }
}

class _LevelCard extends StatelessWidget {
  const _LevelCard(this.v);
  final LevelView v;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    final grey = v.shownLevel == null;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Row(children: [
          TankGauge(level: v.shownLevel, size: 120),
          const SizedBox(width: 24),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('Water level', style: t.textTheme.labelLarge),
              Text(
                v.levelText,
                key: const Key('levelText'),
                style: (v.sensorFault ? t.textTheme.titleMedium : t.textTheme.displaySmall)?.copyWith(
                  color: v.sensorFault ? t.colorScheme.error : (grey ? Colors.grey : t.colorScheme.primary),
                  fontWeight: FontWeight.bold,
                ),
              ),
              const SizedBox(height: 8),
              if (v.flowShown != null)
                Row(children: [
                  Icon(Icons.water, size: 18, color: v.flowShown! ? Colors.blue : Colors.grey),
                  const SizedBox(width: 4),
                  Flexible(child: Text(v.flowShown! ? 'Water flowing in' : 'No inflow')),
                ]),
              if (v.l.at != null)
                Text('Updated ${ago(v.l.at!)}', style: t.textTheme.bodySmall),
              if (v.l.lowAlarm && v.fresh) Text('Low water', style: TextStyle(color: t.colorScheme.error)),
            ]),
          ),
        ]),
      ),
    );
  }
}

class _InfoCard extends ConsumerWidget {
  const _InfoCard(this.v, this.site);
  final LevelView v;
  final Site site;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final battColor = switch (v.battLevel) {
      BatteryLevel.critical => Colors.red,
      BatteryLevel.warning => Colors.orange,
      BatteryLevel.ok => Colors.green,
    };
    // Online status comes from the device that uploads: Gateway if present, else Receiver.
    final link = site.byCls('GW') ?? site.byCls('RX');
    return Card(
      child: Column(children: [
        ListTile(
          leading: Icon(Icons.battery_std, color: battColor),
          title: const Text('Transmitter battery'),
          trailing: Text(v.battText, key: const Key('battText')),
          subtitle: switch (v.battLevel) {
            BatteryLevel.critical => const Text('Critical – replace the battery'),
            BatteryLevel.warning => const Text('Low – plan a replacement'),
            BatteryLevel.ok => null,
          },
        ),
        if (link != null)
          ref.watch(deviceProvider(link.uid)).when(
                loading: () => const ListTile(title: Text('Connection'), trailing: Text('…')),
                error: (e, _) => ListTile(title: const Text('Connection'), subtitle: Text(errorText(e))),
                data: (d) => ListTile(
                  leading: Icon(d.online ? Icons.wifi : Icons.wifi_off,
                      color: d.online ? Colors.green : Colors.grey),
                  title: Text(d.online ? 'Online' : 'Offline'),
                  subtitle: !d.online && d.lastSeen != null ? Text('Last seen ${ago(d.lastSeen!)}') : null,
                  trailing: Text('${d.cls} ${d.uid}'),
                ),
              ),
        ListTile(
          leading: const Icon(Icons.info_outline),
          title: const Text('Receiver state'),
          trailing: Text(v.l.state),
        ),
      ]),
    );
  }
}

class _PumpCard extends ConsumerStatefulWidget {
  const _PumpCard(this.v, this.rxUid);
  final LevelView v;
  final String rxUid;

  @override
  ConsumerState<_PumpCard> createState() => _PumpCardState();
}

class _PumpCardState extends ConsumerState<_PumpCard> {
  Timer? _tick;
  int _left = 0;

  @override
  void initState() {
    super.initState();
    _left = widget.v.l.pump.leftS;
    _tick = Timer.periodic(const Duration(seconds: 1), (_) {
      if (_left > 0) setState(() => _left--);
    });
  }

  @override
  void didUpdateWidget(covariant _PumpCard old) {
    super.didUpdateWidget(old);
    _left = widget.v.l.pump.leftS;
  }

  @override
  void dispose() {
    _tick?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    final ps = ref.watch(pumpProvider(widget.rxUid));
    final ctl = ref.read(pumpProvider(widget.rxUid).notifier);
    final phase = widget.v.l.pump.phase;
    final (label, color) = switch (phase) {
      PumpPhase.running => ('RUNNING  ${mmss(_left)}', Colors.green),
      PumpPhase.stopping => ('STOPPING (stop hold)', Colors.orange),
      PumpPhase.idle => ('IDLE', Colors.grey),
      PumpPhase.unknown => ('—', Colors.grey),
    };
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Row(children: [
            Icon(Icons.settings_input_component, color: color),
            const SizedBox(width: 8),
            Text('Pump', style: t.textTheme.titleMedium),
            const SizedBox(width: 12),
            Expanded(
              child: Text(label,
                  key: const Key('pumpPhase'),
                  textAlign: TextAlign.end,
                  style: TextStyle(color: color, fontWeight: FontWeight.bold)),
            ),
          ]),
          const SizedBox(height: 16),
          Row(children: [
            Expanded(
              child: FilledButton.icon(
                key: const Key('pumpStart'),
                icon: const Icon(Icons.play_arrow),
                label: const Text('START'),
                onPressed: ps.busy || !widget.v.canStart ? null : () => ctl.send('PUMP_START'),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: OutlinedButton.icon(
                key: const Key('pumpStop'),
                icon: const Icon(Icons.stop),
                label: const Text('STOP'),
                onPressed: ps.busy ? null : () => ctl.send('PUMP_STOP'),
              ),
            ),
          ]),
          if (!widget.v.canStart && !ps.busy && widget.v.startBlockedReason != null) ...[
            const SizedBox(height: 8),
            Text('Start not available: ${widget.v.startBlockedReason}', style: t.textTheme.bodySmall),
          ],
          if (ps.busy || ps.message != null) ...[
            const SizedBox(height: 12),
            Row(children: [
              if (ps.busy)
                const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2))
              else
                Icon(ps.ok == true ? Icons.check_circle : Icons.error,
                    color: ps.ok == true ? Colors.green : t.colorScheme.error),
              const SizedBox(width: 8),
              Expanded(child: Text(ps.message ?? '', key: const Key('pumpResult'))),
            ]),
          ],
        ]),
      ),
    );
  }
}
