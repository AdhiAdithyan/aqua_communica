import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../data/license.dart';
import '../common/theme.dart';
import '../common/widgets.dart';

/// License details on the Account tab. Empty in the customer app.
class LicenseCard extends ConsumerStatefulWidget {
  const LicenseCard({super.key});

  @override
  ConsumerState<LicenseCard> createState() => _LicenseCardState();
}

class _LicenseCardState extends ConsumerState<LicenseCard> {
  bool _busy = false;

  Future<void> _refresh() async {
    setState(() => _busy = true);
    final messenger = ScaffoldMessenger.of(context);
    String? problem;
    try {
      problem = await ref.read(licenseProvider.notifier).refresh();
    } catch (_) {
      problem = 'The license could not be checked. Please try again.';
    }
    // Refused: the license page has replaced this one.
    if (!mounted) return;
    setState(() => _busy = false);
    messenger.showSnackBar(
      SnackBar(content: Text(problem ?? 'The license is valid.')),
    );
  }

  @override
  Widget build(BuildContext context) {
    final s = ref.watch(licenseProvider);
    if (s is! LicenseValid) return const SizedBox.shrink();
    final t = Theme.of(context).textTheme;
    final soon = s.daysLeft <= licenseWarningDays;
    final name = s.info.customerName?.trim() ?? '';

    Widget row(String title, String value) => Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        children: [
          Expanded(child: Text(title, style: t.bodyMedium)),
          const SizedBox(width: 12),
          Flexible(
            child: Text(
              value,
              textAlign: TextAlign.end,
              style: Aqua.monoSm.copyWith(color: Aqua.onSurfaceVariant),
            ),
          ),
        ],
      ),
    );

    return Padding(
      padding: const EdgeInsets.only(top: 12),
      child: AquaCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                const IconTile(Icons.verified_outlined, size: 36),
                const SizedBox(width: 12),
                Expanded(child: Text('License', style: t.titleSmall)),
                StatusPill(
                  !soon
                      ? 'Active'
                      : s.daysLeft == 0
                      ? 'Ends today'
                      : s.daysLeft == 1
                      ? '1 day left'
                      : '${s.daysLeft} days left',
                  tone: soon ? Tone.warning : Tone.success,
                ),
              ],
            ),
            const SizedBox(height: 8),
            if (name.isNotEmpty) row('Company', name),
            row('Customer ID', '${s.info.customerId}'),
            row('Valid until', DateFormat('d MMM yyyy').format(s.expiry)),
            Align(
              alignment: Alignment.centerRight,
              child: TextButton(
                onPressed: _busy ? null : _refresh,
                child: Text(_busy ? 'Checking…' : 'Check license'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
