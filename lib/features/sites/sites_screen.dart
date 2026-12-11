import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../data/level_rules.dart';
import '../../data/models.dart';
import '../../data/providers.dart';
import '../common/widgets.dart';
import '../tank/tank_detail_screen.dart';

class SitesScreen extends ConsumerWidget {
  const SitesScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final sites = ref.watch(sitesProvider);
    return Scaffold(
      appBar: AppBar(title: const Text('My tanks')),
      body: RefreshIndicator(
        onRefresh: () async {
          ref.invalidate(levelProvider);
          return ref.refresh(sitesProvider.future);
        },
        child: sites.when(
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (e, _) => ListView(children: [ErrorView(e, onRetry: () => ref.invalidate(sitesProvider))]),
          data: (list) => list.isEmpty
              ? ListView(children: const [
                  Padding(
                    padding: EdgeInsets.all(32),
                    child: Text('No tanks yet. Ask your installer to add your devices.',
                        textAlign: TextAlign.center),
                  ),
                ])
              : ListView.separated(
                  padding: const EdgeInsets.all(12),
                  itemCount: list.length,
                  separatorBuilder: (_, _) => const SizedBox(height: 8),
                  itemBuilder: (_, i) => _SiteCard(list[i]),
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
    final t = Theme.of(context);
    final view = level.whenOrNull(data: LevelView.new);
    return Card(
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: () => Navigator.of(context)
            .push(MaterialPageRoute<void>(builder: (_) => TankDetailScreen(site: site))),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Row(children: [
            TankGauge(level: view?.shownLevel, size: 56),
            const SizedBox(width: 16),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(site.name, style: t.textTheme.titleMedium),
                if (site.location != null) Text(site.location!, style: t.textTheme.bodySmall),
                const SizedBox(height: 4),
                level.when(
                  loading: () => const Text('Loading…'),
                  error: (e, _) => Text(errorText(e), style: TextStyle(color: t.colorScheme.error)),
                  data: (l) {
                    final v = LevelView(l);
                    return Wrap(spacing: 8, children: [
                      Text(v.levelText,
                          style: t.textTheme.titleLarge?.copyWith(
                            color: v.shownLevel == null ? Colors.grey : t.colorScheme.primary,
                            fontWeight: FontWeight.bold,
                          )),
                      if (l.pump.phase == PumpPhase.running)
                        const Chip(label: Text('Pump ON'), visualDensity: VisualDensity.compact),
                    ]);
                  },
                ),
              ]),
            ),
            const Icon(Icons.chevron_right),
          ]),
        ),
      ),
    );
  }
}
