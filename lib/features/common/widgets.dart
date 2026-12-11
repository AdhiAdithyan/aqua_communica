import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/api_error.dart';

String errorText(Object e) => e is ApiError ? e.message : 'Something went wrong: $e';

class ErrorView extends StatelessWidget {
  const ErrorView(this.error, {super.key, this.onRetry});
  final Object error;
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) => Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Icon(Icons.cloud_off, size: 48, color: Theme.of(context).colorScheme.error),
            const SizedBox(height: 12),
            Text(errorText(error), textAlign: TextAlign.center),
            if (onRetry != null) ...[
              const SizedBox(height: 12),
              OutlinedButton(onPressed: onRetry, child: const Text('Try again')),
            ],
          ]),
        ),
      );
}

String ago(DateTime t) {
  final d = DateTime.now().difference(t);
  if (d.inSeconds < 60) return '${d.inSeconds} s ago';
  if (d.inMinutes < 60) return '${d.inMinutes} min ago';
  if (d.inHours < 24) return '${d.inHours} h ago';
  return DateFormat('d MMM, HH:mm').format(t.toLocal());
}

String mmss(int s) => '${s ~/ 60}:${(s % 60).toString().padLeft(2, '0')}';

/// Tank drawing: 0/25/50/75/100 bands; grey when [level] is null.
class TankGauge extends StatelessWidget {
  const TankGauge({super.key, required this.level, this.size = 64});
  final int? level;
  final double size;

  @override
  Widget build(BuildContext context) {
    final c = Theme.of(context).colorScheme;
    final fill = level == null ? 0.0 : level! / 100;
    return Container(
      width: size * 0.75,
      height: size,
      decoration: BoxDecoration(
        border: Border.all(color: level == null ? Colors.grey : c.primary, width: 2),
        borderRadius: BorderRadius.circular(8),
        color: level == null ? Colors.grey.shade200 : null,
      ),
      clipBehavior: Clip.antiAlias,
      alignment: Alignment.bottomCenter,
      child: FractionallySizedBox(
        heightFactor: fill,
        widthFactor: 1,
        child: Container(color: fill >= 1 ? c.primary : c.primary.withValues(alpha: 0.7)),
      ),
    );
  }
}
