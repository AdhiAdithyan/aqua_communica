import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/api_error.dart';
import '../../data/customers.dart';
import '../../data/models.dart';
import '../../data/providers.dart';
import '../common/theme.dart';
import '../auth/register_screen.dart';
import '../common/widgets.dart';
import 'site_config_screen.dart';
import 'tank_fields.dart';

/// One allocated customer: contact, sites to set up, family users.
class CustomerDetailScreen extends ConsumerWidget {
  const CustomerDetailScreen({
    super.key,
    required this.customerId,
    required this.name,
    this.own = false,
  });
  final String customerId, name;

  /// The signed-in customer's own account (Home tab), not a staff view.
  final bool own;

  /// Refreshes this customer, the staff list and the customer's tanks. Uses
  /// the app's container, not `ref`, because it runs after awaits that may
  /// outlive this screen.
  void _changed(ProviderContainer c) {
    c.invalidate(customerProvider(customerId));
    c.invalidate(customersProvider);
    c.invalidate(myAccountProvider);
    c.invalidate(sitesProvider);
  }

  Future<void> _transfer(BuildContext context, Customer c) async {
    final container = ProviderScope.containerOf(context, listen: false);
    final email = await Navigator.of(context).push<String>(
      MaterialPageRoute(builder: (_) => RegisterScreen(transferFrom: c)),
    );
    if (email == null) return;
    _changed(container);
    container.invalidate(alertsProvider);
    if (!context.mounted) return;
    await showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Ownership transferred'),
        content: Text(
          'The tanks and devices now belong to $email. '
          'The username and password are sent to that email address.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('OK'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final async = ref.watch(customerProvider(customerId));
    final container = ProviderScope.containerOf(context, listen: false);
    final role = ref.watch(currentUserProvider)?.role;
    final editSites = role?.canEditSites ?? false;
    final family = role?.canManageFamily ?? false;
    // A family member has no Account tab: log out from here.
    final auth = ref.read(authProvider.notifier);
    return Scaffold(
      appBar: AppBar(
        title: own
            ? AquaTitle('My home', subtitle: name, mark: false)
            : AquaTitle(name, subtitle: 'Customer', mark: false),
        actions: [
          if (own && role == UserRole.childUser)
            IconButton(
              key: const Key('childLogout'),
              tooltip: 'Log out',
              icon: const Icon(Icons.logout),
              onPressed: () async {
                final ok = await showDialog<bool>(
                  context: context,
                  builder: (c) => AlertDialog(
                    title: const Text('Log out?'),
                    actions: [
                      TextButton(
                        onPressed: () => Navigator.pop(c, false),
                        child: const Text('Cancel'),
                      ),
                      FilledButton(
                        style: FilledButton.styleFrom(
                          backgroundColor: Aqua.error,
                        ),
                        onPressed: () => Navigator.pop(c, true),
                        child: const Text('Log out'),
                      ),
                    ],
                  ),
                );
                if (ok == true) await auth.logout();
              },
            ),
        ],
      ),
      body: async.when(
        // A failed refresh keeps the account shown, with a note.
        skipError: true,
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => ErrorView(
          e,
          onRetry: () => ref.invalidate(customerProvider(customerId)),
        ),
        data: (c) => RefreshIndicator(
          // A failed refresh keeps the account shown, with a note.
          onRefresh: () => ref
              .refresh(customerProvider(customerId).future)
              .then((_) {}, onError: (_) {}),
          child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
            children: [
              if (async.hasError) ...[
                const OfflineNote(),
                const SizedBox(height: 12),
              ],
              if (role == UserRole.childUser) ...[
                const NoteBox(
                  'You can see this account. Only the account holder can '
                  'add sites, change devices and settings, or add family '
                  'members.',
                  icon: Icons.lock_outline,
                ),
                const SizedBox(height: 12),
              ],
              _ContactCard(c),
              const SizedBox(height: 8),
              SectionHeader(
                'Sites',
                trailing:
                    '${c.sites.length} ${c.sites.length == 1 ? 'site' : 'sites'}',
              ),
              for (final (place, tanks) in c.sitesByPlace) ...[
                _PlaceHeader(
                  place: place,
                  count: tanks.length,
                  onAddTank: !editSites || place == null
                      ? null
                      : () async {
                          final added = await showDialog<bool>(
                            context: context,
                            builder: (_) =>
                                _SiteDialog(customerId: c.id, place: place),
                          );
                          if (added == true) _changed(container);
                        },
                ),
                for (final s in tanks) ...[
                  _SiteCard(customer: c, site: s),
                  const SizedBox(height: 12),
                ],
              ],
              if (editSites)
                OutlinedButton.icon(
                  key: const Key('addSite'),
                  onPressed: () async {
                    final added = await showDialog<bool>(
                      context: context,
                      builder: (_) => _SiteDialog(customerId: c.id),
                    );
                    if (added == true) _changed(container);
                  },
                  icon: const Icon(Icons.add_location_alt_outlined),
                  label: const Text('Add site'),
                ),
              const SizedBox(height: 8),
              SectionHeader(
                'App users',
                trailing:
                    '${c.users.length} ${c.users.length == 1 ? 'user' : 'users'}',
              ),
              Card(
                clipBehavior: Clip.antiAlias,
                child: Column(
                  children: [
                    for (final (i, u) in c.users.indexed) ...[
                      if (i > 0) const Divider(),
                      _UserTile(
                        customerId: c.id,
                        user: u,
                        canRemove: family,
                        onChanged: () => _changed(container),
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(height: 12),
              if (family)
                OutlinedButton.icon(
                  key: const Key('addUser'),
                  onPressed: () async {
                    final added = await showDialog<bool>(
                      context: context,
                      builder: (_) => _UserDialog(customerId: c.id),
                    );
                    if (added == true) _changed(container);
                  },
                  icon: const Icon(Icons.person_add_alt),
                  label: const Text('Add family member'),
                ),
              if (own &&
                  (role?.canTransferOwnership ?? false) &&
                  c.sites.isNotEmpty) ...[
                const SizedBox(height: 8),
                const SectionHeader('Ownership'),
                OutlinedButton.icon(
                  key: const Key('transferOwnership'),
                  onPressed: () => _transfer(context, c),
                  icon: const Icon(Icons.swap_horiz),
                  label: const Text('Transfer ownership'),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _ContactCard extends StatelessWidget {
  const _ContactCard(this.c);
  final Customer c;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    Widget row(IconData i, String v) => Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        children: [
          Icon(i, size: 18, color: Aqua.onSurfaceVariant),
          const SizedBox(width: 10),
          Expanded(child: Text(v, style: t.bodyMedium)),
        ],
      ),
    );
    return AquaCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(c.name, style: t.titleLarge),
          const SizedBox(height: 8),
          row(Icons.mail_outline, c.email),
          if (c.phone != null) row(Icons.phone_outlined, c.phone!),
          if (c.address != null) row(Icons.place_outlined, c.address!),
        ],
      ),
    );
  }
}

/// A location and its tanks, with a button to add another tank there.
class _PlaceHeader extends StatelessWidget {
  const _PlaceHeader({
    required this.place,
    required this.count,
    required this.onAddTank,
  });
  final String? place;
  final int count;
  final VoidCallback? onAddTank;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return Padding(
      padding: const EdgeInsets.fromLTRB(4, 0, 4, 8),
      child: Row(
        children: [
          const Icon(
            Icons.place_outlined,
            size: 18,
            color: Aqua.onSurfaceVariant,
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              '${place ?? 'No place set'} · $count '
              '${count == 1 ? 'tank' : 'tanks'}',
              style: t.titleSmall,
            ),
          ),
          if (onAddTank != null)
            TextButton.icon(
              key: Key('addTank-$place'),
              onPressed: onAddTank,
              icon: const Icon(Icons.add),
              label: const Text('Add tank'),
            ),
        ],
      ),
    );
  }
}

class _SiteCard extends StatelessWidget {
  const _SiteCard({required this.customer, required this.site});
  final Customer customer;
  final CustomerSite site;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final missing = site.missing;
    return AquaCard(
      onTap: () => Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) =>
              SiteConfigScreen(customerId: customer.id, siteId: site.siteId),
        ),
      ),
      child: Row(
        children: [
          const IconTile(Icons.water_drop_outlined),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(site.name, style: t.titleMedium),
                if (site.tank.summary case final tank?)
                  Text(
                    tank,
                    style: t.bodySmall?.copyWith(color: Aqua.onSurfaceVariant),
                  ),
                Text(
                  site.devices.isEmpty
                      ? 'No devices'
                      : site.devices.map((d) => d.cls).join(' · '),
                  style: t.bodySmall?.copyWith(color: Aqua.onSurfaceVariant),
                ),
                const SizedBox(height: 6),
                missing.isEmpty
                    ? const StatusPill('Devices complete', tone: Tone.success)
                    : StatusPill(
                        'Needs ${missing.join(', ')}',
                        tone: Tone.warning,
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

class _UserTile extends ConsumerStatefulWidget {
  const _UserTile({
    required this.customerId,
    required this.user,
    required this.canRemove,
    required this.onChanged,
  });
  final String customerId;
  final CustomerUser user;
  final bool canRemove;
  final VoidCallback onChanged;

  @override
  ConsumerState<_UserTile> createState() => _UserTileState();
}

class _UserTileState extends ConsumerState<_UserTile> {
  bool _busy = false;

  void _unconfirmedRemoval() {
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text(
          'Could not confirm the removal. The list is refreshed; check it.',
        ),
      ),
    );
  }

  Future<void> _remove() async {
    final u = widget.user;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Remove family member?'),
        content: Text(
          '${u.name} (${u.email}) will lose access to this customer\'s tanks.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: Aqua.error),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Remove'),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    setState(() => _busy = true);
    try {
      await ref.read(staffApiProvider).removeUser(widget.customerId, u.id);
      widget.onChanged();
    } on ApiError catch (e) {
      if (e.offline) {
        // The server may have removed the member: refresh, do not keep a
        // stale row.
        widget.onChanged();
        if (mounted) _unconfirmedRemoval();
      } else if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(e.message)));
      }
    } catch (_) {
      // Not an API answer: the removal may have gone through, so refresh.
      widget.onChanged();
      if (mounted) _unconfirmedRemoval();
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final u = widget.user;
    final holder = u.role == UserRole.parentUser;
    return ListTile(
      leading: IconTile(
        holder ? Icons.person : Icons.family_restroom,
        size: 36,
      ),
      title: Text(u.name.isEmpty ? u.email : u.name),
      subtitle: Text(
        '${holder ? 'Account holder' : 'Family member'} · ${u.email}',
        maxLines: 2,
        overflow: TextOverflow.ellipsis,
      ),
      trailing: holder || !widget.canRemove
          ? null
          : _busy
          ? const SizedBox(
              width: 20,
              height: 20,
              child: CircularProgressIndicator(strokeWidth: 2),
            )
          : IconButton(
              tooltip: 'Remove ${u.name}',
              icon: const Icon(Icons.person_remove_outlined),
              onPressed: _remove,
            ),
    );
  }
}

/// Shared shape of the small create forms: fields, error line, busy button.
abstract class _FormDialogState<T extends ConsumerStatefulWidget>
    extends ConsumerState<T> {
  final form = GlobalKey<FormState>();
  bool busy = false;
  String? error;

  String get title;
  String get action;
  List<Widget> fields();
  Future<void> send();

  Future<void> _submit() async {
    if (!form.currentState!.validate()) return;
    setState(() {
      busy = true;
      error = null;
    });
    try {
      await send();
      if (mounted) Navigator.pop(context, true);
    } on ApiError catch (e) {
      if (!mounted) return;
      // No connection or no answer in time: the server may have saved the
      // row, so it is not an error to show. Close and refresh instead.
      if (e.offline) {
        _unconfirmed();
        return;
      }
      setState(
        () => error = e.fieldErrors.isEmpty
            ? e.message
            : e.fieldErrors.values.expand((v) => v).join(' '),
      );
    } catch (e, s) {
      // Not an API answer: the server may have saved. Report it, then close
      // and let the screen refresh, so a retry does not save the change twice.
      reportUnexpected(e, s);
      if (mounted) _unconfirmed();
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  /// The save may or may not have reached the server: say so, close, and let
  /// the caller refresh the list. Never offer to save again from here.
  void _unconfirmed() {
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text(
          'Could not confirm the save. The list is refreshed; check it before saving again.',
        ),
      ),
    );
    Navigator.pop(context, true);
  }

  // While saving, the dialog cannot be closed (barrier or Back): the result
  // must reach the caller so the screen refreshes.
  @override
  Widget build(BuildContext context) => PopScope(
    canPop: !busy,
    child: AlertDialog(
      title: Text(title),
      content: Form(
        key: form,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              ...fields(),
              if (error != null) ...[
                const SizedBox(height: 12),
                NoteBox(error!, icon: Icons.error_outline, tone: Tone.error),
              ],
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: busy ? null : () => Navigator.pop(context, false),
          child: const Text('Cancel'),
        ),
        FilledButton(
          key: const Key('dialogSave'),
          onPressed: busy ? null : _submit,
          child: busy
              ? const SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : Text(action),
        ),
      ],
    ),
  );
}

String? _required(String? v, String what) =>
    (v == null || v.trim().isEmpty) ? 'Enter the $what.' : null;

class _SiteDialog extends ConsumerStatefulWidget {
  const _SiteDialog({required this.customerId, this.place});
  final String customerId;

  /// Set when adding another tank at this location.
  final String? place;

  @override
  ConsumerState<_SiteDialog> createState() => _SiteDialogState();
}

class _SiteDialogState extends _FormDialogState<_SiteDialog> {
  final _name = TextEditingController();
  late final _place = TextEditingController(text: widget.place ?? '');
  final _tank = TankFields();

  @override
  void dispose() {
    _name.dispose();
    _place.dispose();
    _tank.dispose();
    super.dispose();
  }

  @override
  String get title => widget.place == null ? 'Add site' : 'Add tank';
  @override
  String get action => 'Add';

  @override
  List<Widget> fields() => [
    TextFormField(
      key: const Key('siteName'),
      controller: _name,
      decoration: const InputDecoration(labelText: 'Tank or site name'),
      validator: (v) => _required(v, 'site name'),
    ),
    const SizedBox(height: 12),
    TextFormField(
      key: const Key('sitePlace'),
      controller: _place,
      decoration: const InputDecoration(labelText: 'Place (optional)'),
    ),
    const SizedBox(height: 12),
    ..._tank.fields(),
  ];

  @override
  Future<void> send() => ref
      .read(staffApiProvider)
      .addSite(
        widget.customerId,
        name: _name.text.trim(),
        location: _place.text.trim().isEmpty ? null : _place.text.trim(),
        tank: _tank.value,
      );
}

class _UserDialog extends ConsumerStatefulWidget {
  const _UserDialog({required this.customerId});
  final String customerId;

  @override
  ConsumerState<_UserDialog> createState() => _UserDialogState();
}

class _UserDialogState extends _FormDialogState<_UserDialog> {
  final _email = TextEditingController(),
      _first = TextEditingController(),
      _last = TextEditingController();

  @override
  void dispose() {
    _email.dispose();
    _first.dispose();
    _last.dispose();
    super.dispose();
  }

  @override
  String get title => 'Add family member';
  @override
  String get action => 'Add';

  @override
  List<Widget> fields() => [
    Text(
      'They sign in to the AQUA COMMUNICA app with this email and see '
      'this customer\'s tanks.',
      style: Theme.of(context).textTheme.bodySmall
          ?.copyWith(color: Aqua.onSurfaceVariant),
    ),
    const SizedBox(height: 12),
    TextFormField(
      key: const Key('userFirst'),
      controller: _first,
      decoration: const InputDecoration(labelText: 'First name'),
      validator: (v) => _required(v, 'first name'),
    ),
    const SizedBox(height: 12),
    TextFormField(
      key: const Key('userLast'),
      controller: _last,
      decoration: const InputDecoration(labelText: 'Last name (optional)'),
    ),
    const SizedBox(height: 12),
    TextFormField(
      key: const Key('userEmail'),
      controller: _email,
      keyboardType: TextInputType.emailAddress,
      decoration: const InputDecoration(labelText: 'Email address'),
      validator: (v) => (v == null || !RegExp(r'^\S+@\S+\.\S+$').hasMatch(v))
          ? 'Enter a valid email address.'
          : null,
    ),
  ];

  @override
  Future<void> send() => ref
      .read(staffApiProvider)
      .addUser(
        widget.customerId,
        email: _email.text,
        firstName: _first.text.trim(),
        lastName: _last.text,
      );
}
