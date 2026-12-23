import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../data/customers.dart';
import '../../data/providers.dart';
import '../common/theme.dart';
import '../common/widgets.dart';
import 'customer_detail_screen.dart';

/// Staff (dealer, executive): the customers allocated to them.
class CustomersScreen extends ConsumerStatefulWidget {
  const CustomersScreen({super.key});

  @override
  ConsumerState<CustomersScreen> createState() => _CustomersScreenState();
}

class _CustomersScreenState extends ConsumerState<CustomersScreen> {
  String _q = '';

  /// Kept in State: the field is rebuilt after an error and retry, or when
  /// it scrolls out of the list, and must still show the active filter.
  final _search = TextEditingController();

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final user = ref.watch(currentUserProvider);
    final async = ref.watch(customersProvider);
    return Scaffold(
      appBar: AppBar(title: AquaTitle('My customers', subtitle: user?.name)),
      body: RefreshIndicator(
        // A failed refresh keeps the last list on screen.
        onRefresh: () =>
            ref.refresh(customersProvider.future).then((_) {}, onError: (_) {}),
        child: async.when(
          // A failed refresh keeps the last list on screen.
          skipError: true,
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (e, _) => ListView(
            children: [
              ErrorView(e, onRetry: () => ref.invalidate(customersProvider)),
            ],
          ),
          data: (all) {
            final list = all.where((c) => c.matches(_q)).toList();
            return ListView(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
              children: [
                if (async.hasError) const OfflineNote(),
                TextField(
                  key: const Key('customerSearch'),
                  controller: _search,
                  decoration: const InputDecoration(
                    hintText: 'Search name, email, phone or place',
                    prefixIcon: Icon(Icons.search),
                  ),
                  textInputAction: TextInputAction.search,
                  onChanged: (v) => setState(() => _q = v),
                  onTapOutside: (_) =>
                      FocusManager.instance.primaryFocus?.unfocus(),
                ),
                const SizedBox(height: 8),
                SectionHeader(
                  'Allocated to you',
                  trailing:
                      '${list.length} ${list.length == 1 ? 'customer' : 'customers'}',
                ),
                if (all.isEmpty)
                  const NoteBox(
                    'No customers are allocated to you yet. '
                    'Ask your administrator to allocate them.',
                    icon: Icons.info_outline,
                  )
                else if (list.isEmpty)
                  const NoteBox('No customer matches.', icon: Icons.search_off),
                for (final c in list) ...[
                  _CustomerCard(c),
                  const SizedBox(height: 12),
                ],
              ],
            );
          },
        ),
      ),
    );
  }
}

class _CustomerCard extends StatelessWidget {
  const _CustomerCard(this.c);
  final Customer c;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final sub = t.bodySmall?.copyWith(color: Aqua.onSurfaceVariant);
    return AquaCard(
      onTap: () {
        // Drop the search focus so the keyboard does not pop up again when
        // this screen comes back.
        FocusManager.instance.primaryFocus?.unfocus();
        Navigator.of(context).push(
          MaterialPageRoute<void>(
            builder: (_) =>
                CustomerDetailScreen(customerId: c.id, name: c.name),
          ),
        );
      },
      child: Row(
        children: [
          IconTile(Icons.person_outline),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(c.name, style: t.titleMedium),
                Text(
                  [c.email, if (c.address != null) c.address!].join(' · '),
                  style: sub,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    StatusPill(
                      '${c.sites.length} ${c.sites.length == 1 ? 'site' : 'sites'}',
                    ),
                    StatusPill(
                      '${c.deviceCount} ${c.deviceCount == 1 ? 'device' : 'devices'}',
                    ),
                    if (c.incompleteSites > 0)
                      const StatusPill('Set-up pending', tone: Tone.warning)
                    else
                      const StatusPill('Ready', tone: Tone.success),
                  ],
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
