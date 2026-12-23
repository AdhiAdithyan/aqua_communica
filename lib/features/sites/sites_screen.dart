import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../data/level_rules.dart';
import '../../data/models.dart';
import '../../data/providers.dart';
import '../common/theme.dart';
import '../common/widgets.dart';
import '../tank/tank_detail_screen.dart';

class SitesScreen extends ConsumerWidget {
  const SitesScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final sites = ref.watch(sitesProvider);
    final user = ref.watch(currentUserProvider);
    return Scaffold(
      appBar: AppBar(title: AquaTitle('My tanks', subtitle: user?.name)),
      body: RefreshIndicator(
        onRefresh: () async {
          ref.invalidate(levelProvider);
          // A failed refresh keeps the last list on screen.
          return ref
              .refresh(sitesProvider.future)
              .then((_) {}, onError: (_) {});
        },
        child: sites.when(
          // A failed refresh keeps the last list on screen.
          skipError: true,
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (e, _) => ListView(
            children: [
              ErrorView(e, onRetry: () => ref.invalidate(sitesProvider)),
            ],
          ),
          data: (list) => list.isEmpty
              ? ListView(
                  children: [
                    if (sites.hasError) const OfflineNote(),
                    const Padding(
                      padding: EdgeInsets.all(32),
                      child: Text(
                        'No tanks yet. Ask your installer to add your devices.',
                        textAlign: TextAlign.center,
                      ),
                    ),
                  ],
                )
              : ListView.separated(
                  padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
                  itemCount: list.length + 1,
                  separatorBuilder: (_, i) => SizedBox(height: i == 0 ? 4 : 12),
                  itemBuilder: (_, i) => i == 0
                      ? SectionHeader(
                          'Your tanks',
                          trailing:
                              '${list.length} ${list.length == 1 ? 'tank' : 'tanks'}',
                        )
                      : _SiteCard(list[i - 1]),
                ),
        ),
      ),
    );
  }
}

class _SiteCard extends ConsumerWidget {
  const _SiteCard(this.site);
  final Site site;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final level = ref.watch(levelProvider(site.siteId));
    final t = Theme.of(context).textTheme;
    final view = level.whenOrNull(skipError: true, data: LevelView.new);
    return AquaCard(
      onTap: () => Navigator.of(context).push(
        MaterialPageRoute<void>(builder: (_) => TankDetailScreen(site: site)),
      ),
      child: Row(
        children: [
          TankGauge(
            level: view?.shownLevel,
            size: 72,
            filling: view?.flowShown ?? false,
          ),
          const SizedBox(width: 16),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(site.name, style: t.titleMedium),
                if (site.location != null)
                  Row(
                    children: [
                      const Icon(
                        Icons.place_outlined,
                        size: 14,
                        color: Aqua.onSurfaceVariant,
                      ),
                      const SizedBox(width: 2),
                      Flexible(
                        child: Text(
                          site.location!,
                          style: t.bodySmall?.copyWith(
                            color: Aqua.onSurfaceVariant,
                          ),
                        ),
                      ),
                    ],
                  ),
                if (site.tank.summary case final tank?)
                  Text(
                    tank,
                    style: t.bodySmall?.copyWith(color: Aqua.onSurfaceVariant),
                  ),
                const SizedBox(height: 6),
                level.when(
                  skipError: true,
                  loading: () => const Text('Loading…'),
                  error: (e, _) => Text(
                    errorText(e),
                    style: const TextStyle(color: Aqua.error),
                  ),
                  data: (l) {
                    final v = LevelView(l);
                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        if (level.hasError)
                          Text(
                            'No connection · last update shown',
                            style: t.bodySmall?.copyWith(color: Aqua.error),
                          ),
                        Text(
                          v.levelText,
                          style:
                              (v.sensorFault ? t.titleMedium : t.headlineMedium)
                                  ?.copyWith(
                                    color: v.sensorFault
                                        ? Aqua.error
                                        : (v.shownLevel == null
                                              ? Aqua.outline
                                              : Aqua.primary),
                                  ),
                        ),
                        const SizedBox(height: 4),
                        Wrap(
                          spacing: 6,
                          runSpacing: 4,
                          children: [
                            if (v.shownLevel != null)
                              Text(
                                bandLabel(v.shownLevel!),
                                style: Aqua.monoSm.copyWith(
                                  color: Aqua.onSurfaceVariant,
                                ),
                              ),
                            if (v.pumpRunningShown)
                              const StatusPill(
                                'Pump ON',
                                tone: Tone.success,
                                dot: true,
                              ),
                            if (v.flowShown == true)
                              const StatusPill(
                                'Inflow',
                                tone: Tone.primary,
                                icon: Icons.south,
                              ),
                            if (v.isStale)
                              StatusPill(
                                site.byCls('TX') == null
                                    ? 'No Transmitter'
                                    : 'Stale',
                                tone: Tone.warning,
                                dot: true,
                              ),
                          ],
                        ),
                      ],
                    );
                  },
                ),
              ],
            ),
          ),
          const Icon(Icons.chevron_right, color: Aqua.outline),
        ],
      ),
    );
  }
}
