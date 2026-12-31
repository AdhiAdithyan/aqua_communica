import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../data/level_rules.dart';
import '../../data/models.dart';
import '../../data/providers.dart';
import '../../data/pump_controller.dart';
import '../common/theme.dart';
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
      appBar: AppBar(title: AquaTitle(site.name, subtitle: site.location)),
      body: RefreshIndicator(
        // A failed refresh keeps the last reading on screen.
        onRefresh: () => ref
            .refresh(levelProvider(site.siteId).future)
            .then((_) {}, onError: (_) {}),
        // A failed refresh keeps the last reading on screen.
        child: level.when(
          skipError: true,
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (e, _) => ListView(
            children: [
              ErrorView(
                e,
                onRetry: () => ref.invalidate(levelProvider(site.siteId)),
              ),
            ],
          ),
          data: (l) {
            final v = LevelView(l);
            // Five cards: build them all, so nothing waits on scrolling.
            return SingleChildScrollView(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (level.hasError) ...[
                    const OfflineNote(),
                    const SizedBox(height: 12),
                  ],
                  _LiveStrip(v, site),
                  const SizedBox(height: 12),
                  _LevelCard(v, tx?.uid),
                  const SizedBox(height: 12),
                  if (rx != null) ...[
                    _PumpCard(v, rx.uid),
                    const SizedBox(height: 12),
                  ],
                  _InfoCard(v, site),
                  const SizedBox(height: 16),
                  if (tx != null)
                    OutlinedButton.icon(
                      icon: const Icon(Icons.show_chart),
                      label: const Text('Level history'),
                      onPressed: () => Navigator.of(context).push(
                        MaterialPageRoute<void>(
                          builder: (_) =>
                              HistoryScreen(txUid: tx.uid, title: site.name),
                        ),
                      ),
                    ),
                ],
              ),
            );
          },
        ),
      ),
    );
  }
}

/// "Live · 18 s ago" strip with the uploading device.
class _LiveStrip extends StatelessWidget {
  const _LiveStrip(this.v, this.site);
  final LevelView v;
  final Site site;

  @override
  Widget build(BuildContext context) {
    final at = v.l.at;
    final link = site.byCls('GW') ?? site.byCls('RX');
    return AquaCard(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      child: Row(
        children: [
          Flexible(
            flex: 2,
            child: StatusPill(
              site.byCls('TX') == null && !v.fresh
                  ? 'No Transmitter'
                  : v.fresh
                  ? 'Live${at != null ? ' · ${ago(at)}' : ''}'
                  : 'Stale${at != null ? ' · ${ago(at)}' : ''}',
              tone: v.fresh ? Tone.success : Tone.warning,
              dot: true,
            ),
          ),
          const SizedBox(width: 10),
          if (link != null)
            Expanded(
              child: Text(
                '${link.cls}-${link.uid}',
                overflow: TextOverflow.ellipsis,
                style: Aqua.monoSm.copyWith(color: Aqua.onSurfaceVariant),
              ),
            )
          else
            const Spacer(),
        ],
      ),
    );
  }
}

class _LevelCard extends StatelessWidget {
  const _LevelCard(this.v, this.txUid);
  final LevelView v;
  final String? txUid;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final grey = v.shownLevel == null;
    return AquaCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Reported water level',
                      style: t.labelLarge?.copyWith(
                        color: Aqua.onSurfaceVariant,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      v.levelText,
                      key: const Key('levelText'),
                      style: (v.sensorFault ? t.titleLarge : t.displayMedium)
                          ?.copyWith(
                            color: v.sensorFault
                                ? Aqua.error
                                : (grey ? Aqua.outline : Aqua.onSurface),
                          ),
                    ),
                    if (!grey)
                      Text(
                        bandLabel(v.shownLevel!),
                        style: Aqua.monoSm.copyWith(color: Aqua.primary),
                      ),
                  ],
                ),
              ),
              if (v.overflowing)
                const StatusPill(
                  'Full, water still flowing in',
                  tone: Tone.warning,
                  icon: Icons.warning_amber,
                )
              else if (v.flowShown != null)
                StatusPill(
                  v.flowShown! ? 'Water flowing in' : 'No inflow',
                  tone: v.flowShown! ? Tone.primary : Tone.neutral,
                  icon: v.flowShown! ? Icons.south : Icons.remove,
                ),
            ],
          ),
          const SizedBox(height: 16),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              TankGauge(
                level: v.shownLevel,
                size: 196,
                probes: true,
                filling: v.flowShown ?? false,
              ),
              const SizedBox(width: 12),
              Expanded(child: LevelBandLadder(level: v.shownLevel)),
            ],
          ),
          if (v.l.lowAlarm && v.fresh) ...[
            const SizedBox(height: 12),
            const NoteBox(
              'Low water',
              icon: Icons.warning_amber,
              tone: Tone.warning,
            ),
          ],
          const SizedBox(height: 12),
          const Divider(),
          const SizedBox(height: 8),
          Row(
            children: [
              if (txUid != null)
                Expanded(
                  child: Text(
                    'TX-$txUid',
                    overflow: TextOverflow.ellipsis,
                    style: Aqua.monoSm.copyWith(color: Aqua.onSurfaceVariant),
                  ),
                )
              else
                const Spacer(),
              if (v.l.at != null)
                Text(
                  'Updated ${ago(v.l.at!)}',
                  style: t.bodySmall?.copyWith(color: Aqua.onSurfaceVariant),
                ),
            ],
          ),
        ],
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
    final t = Theme.of(context).textTheme;
    final battTone = switch (v.battLevel) {
      BatteryLevel.critical => Tone.error,
      BatteryLevel.warning => Tone.warning,
      BatteryLevel.ok => Tone.success,
    };
    final battIcon = switch (v.battLevel) {
      BatteryLevel.critical => Icons.battery_alert,
      BatteryLevel.warning => Icons.battery_3_bar,
      BatteryLevel.ok => Icons.battery_full,
    };
    // Online status comes from the device that uploads: Gateway if present, else Receiver.
    final link = site.byCls('GW') ?? site.byCls('RX');
    final hasTx = site.byCls('TX') != null;
    final hasRx = site.byCls('RX') != null;

    Widget row(
      IconData icon,
      Tone tone,
      Widget title, {
      Widget? subtitle,
      Widget? trailing,
    }) {
      final c = toneColors(tone);
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 10),
        child: Row(
          children: [
            IconTile(icon, color: c.fg, background: c.bg, size: 36),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  DefaultTextStyle.merge(style: t.titleSmall, child: title),
                  if (subtitle != null)
                    DefaultTextStyle.merge(
                      style: t.bodySmall?.copyWith(
                        color: Aqua.onSurfaceVariant,
                      ),
                      child: subtitle,
                    ),
                ],
              ),
            ),
            if (trailing != null)
              DefaultTextStyle.merge(
                style: Aqua.monoMd.copyWith(color: Aqua.onSurface),
                child: trailing,
              ),
          ],
        ),
      );
    }

    return AquaCard(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 6),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text('Device health', style: t.titleLarge),
          const SizedBox(height: 4),
          if (!hasTx && link == null && !hasRx)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 10),
              child: Text('No devices on this tank yet.'),
            ),
          if (hasTx)
            row(
              battIcon,
              battTone,
              const Text('Transmitter battery'),
              subtitle: switch (v.battLevel) {
                BatteryLevel.critical => const Text(
                  'Critical – replace the battery',
                ),
                BatteryLevel.warning => const Text('Low – plan a replacement'),
                BatteryLevel.ok => null,
              },
              trailing: Text(v.battText, key: const Key('battText')),
            ),
          if (link != null) ...[
            if (hasTx) const Divider(),
            ref
                .watch(deviceProvider(link.uid))
                .when(
                  loading: () => row(
                    Icons.wifi,
                    Tone.neutral,
                    const Text('Connection'),
                    trailing: const Text('…'),
                  ),
                  error: (e, _) => row(
                    Icons.wifi_off,
                    Tone.error,
                    const Text('Connection'),
                    subtitle: Text(errorText(e)),
                  ),
                  data: (d) => !d.reporting
                      ? row(
                          Icons.info_outline,
                          Tone.neutral,
                          const Text('Not reported'),
                          subtitle: const Text(
                            'The server gets no data from this device',
                          ),
                          trailing: Text('${d.cls} ${d.uid}'),
                        )
                      : row(
                          d.online ? Icons.wifi : Icons.wifi_off,
                          d.online ? Tone.success : Tone.neutral,
                          Text(d.online ? 'Online' : 'Offline'),
                          subtitle: d.warningText != null
                              ? Text(d.warningText!)
                              : !d.online && d.lastSeen != null
                              ? Text('Last seen ${ago(d.lastSeen!)}')
                              : null,
                          trailing: Text('${d.cls} ${d.uid}'),
                        ),
                ),
          ],
          if (hasRx) ...[
            const Divider(),
            row(
              Icons.memory,
              v.l.state == 'OK' ? Tone.primary : Tone.warning,
              const Text('Level data'),
              trailing: Text(v.l.state),
            ),
          ],
        ],
      ),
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
    // Only a new reading resets the countdown, not a rebuild with the old one.
    if (!identical(old.v.l, widget.v.l)) _left = widget.v.l.pump.leftS;
  }

  @override
  void dispose() {
    _tick?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final ps = ref.watch(pumpProvider(widget.rxUid));
    final ctl = ref.read(pumpProvider(widget.rxUid).notifier);
    // The Receiver reports the pump itself, so an old tank reading does not
    // hide it. The server sends UNKNOWN when the Receiver is silent (A-9).
    final phase = widget.v.l.pump.phase;
    final (label, tone) = switch (phase) {
      PumpPhase.running => ('RUNNING  ${mmss(_left)}', Tone.success),
      PumpPhase.stopping => ('STOPPING (stop hold)', Tone.warning),
      PumpPhase.idle => ('IDLE', Tone.neutral),
      PumpPhase.unknown => ('—', Tone.neutral),
    };
    final pill = toneColors(tone);
    return AquaCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Pump controller', style: t.headlineSmall),
                    Text(
                      'RX-${widget.rxUid}',
                      style: Aqua.monoSm.copyWith(color: Aqua.onSurfaceVariant),
                    ),
                  ],
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 4,
                ),
                decoration: BoxDecoration(
                  color: pill.bg,
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      width: 8,
                      height: 8,
                      decoration: BoxDecoration(
                        color: pill.fg,
                        shape: BoxShape.circle,
                      ),
                    ),
                    const SizedBox(width: 6),
                    Text(
                      label,
                      key: const Key('pumpPhase'),
                      style: t.labelMedium?.copyWith(color: pill.fg),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: Aqua.surfaceLow,
              borderRadius: BorderRadius.circular(Aqua.r),
              border: Border.all(color: Aqua.outlineVariant),
            ),
            child: Row(
              children: [
                Expanded(
                  child: StatCell('State', switch (phase) {
                    PumpPhase.running => 'RUNNING',
                    PumpPhase.stopping => 'STOP HOLD',
                    PumpPhase.idle => 'IDLE',
                    PumpPhase.unknown => '—',
                  }),
                ),
                Expanded(
                  child: StatCell(
                    'Time left',
                    phase == PumpPhase.running ? mmss(_left) : '—',
                  ),
                ),
                Expanded(
                  child: StatCell(
                    'Last command',
                    ps.busy
                        ? 'Sending'
                        : (ps.ok == null ? '—' : (ps.ok! ? 'OK' : 'Failed')),
                    valueColor: ps.ok == null
                        ? null
                        : (ps.ok! ? Aqua.success : Aqua.error),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),
          Row(
            children: [
              Expanded(
                child: OutlinedButton(
                  key: const Key('pumpStart'),
                  onPressed: ps.busy || !widget.v.canStart
                      ? null
                      : () => ctl.send('PUMP_START'),
                  child: const Text('Start pump'),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: FilledButton(
                  key: const Key('pumpStop'),
                  style: FilledButton.styleFrom(
                    backgroundColor: Aqua.error,
                    foregroundColor: Colors.white,
                  ),
                  onPressed: ps.busy ? null : () => ctl.send('PUMP_STOP'),
                  child: const Text('Stop pump'),
                ),
              ),
            ],
          ),
          if (!widget.v.canStart &&
              !ps.busy &&
              widget.v.startBlockedReason != null) ...[
            const SizedBox(height: 10),
            Row(
              children: [
                const Icon(Icons.block, size: 16, color: Aqua.onSurfaceVariant),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    'Start not available: ${widget.v.startBlockedReason}',
                    style: t.bodySmall?.copyWith(color: Aqua.onSurfaceVariant),
                  ),
                ),
              ],
            ),
          ],
          if (ps.busy || ps.message != null) ...[
            const SizedBox(height: 10),
            Row(
              children: [
                if (ps.busy)
                  const SizedBox(
                    width: 16,
                    height: 16,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                else
                  Icon(
                    ps.ok == true ? Icons.check_circle : Icons.error,
                    size: 18,
                    color: ps.ok == true ? Aqua.success : Aqua.error,
                  ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    ps.message ?? '',
                    key: const Key('pumpResult'),
                    style: t.bodyMedium,
                  ),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}
