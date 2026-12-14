import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../data/providers.dart';

import '../common/theme.dart';
import '../common/widgets.dart';

/// Shown while the stored session is restored.
class SplashScreen extends StatelessWidget {
  const SplashScreen({super.key});

  @override
  Widget build(BuildContext context) => Scaffold(
    body: SafeArea(
      child: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(16),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 420),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: const [
                BrandHero(),
                SizedBox(height: 32),
                SizedBox(
                  width: 28,
                  height: 28,
                  child: CircularProgressIndicator(strokeWidth: 3),
                ),
              ],
            ),
          ),
        ),
      ),
    ),
  );
}

/// Brand card: mark, name, promise and the five level bands.
class BrandHero extends ConsumerWidget {
  const BrandHero({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = Theme.of(context).textTheme;
    return Card(
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(24, 24, 24, 20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    const IconTile(
                      Icons.water_drop_outlined,
                      color: Colors.white,
                      background: Aqua.primary,
                      size: 48,
                    ),
                    const Spacer(),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: Aqua.surfaceLow,
                        borderRadius: BorderRadius.circular(999),
                      ),
                      child: Text(
                        '5 LEVEL BANDS',
                        style: Aqua.monoSm.copyWith(color: Aqua.primary),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                Text(ref.watch(flavorProvider).appName, style: t.displayMedium),
                const SizedBox(height: 8),
                Text(
                  'Honest tank levels and safe pump control, from the factory to your home.',
                  style: t.bodyLarge?.copyWith(color: Aqua.onSurfaceVariant),
                ),
                const SizedBox(height: 16),
                const Divider(),
                const SizedBox(height: 12),
                Row(
                  children: [
                    for (final (i, label) in const [
                      '<25%',
                      '<50%',
                      '<75%',
                      '<100%',
                      'Full',
                    ].indexed) ...[
                      if (i > 0) const SizedBox(width: 4),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Container(
                              height: 8,
                              decoration: BoxDecoration(
                                color: i < 3
                                    ? Aqua.primary
                                    : Aqua.surfaceContainer,
                                borderRadius: BorderRadius.circular(4),
                              ),
                            ),
                            const SizedBox(height: 6),
                            Text(
                              label,
                              style: Aqua.monoSm.copyWith(
                                color: Aqua.onSurfaceVariant,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ],
                ),
              ],
            ),
          ),
          Container(
            height: 10,
            color: Aqua.waterSurface.withValues(alpha: 0.5),
          ),
        ],
      ),
    );
  }
}
