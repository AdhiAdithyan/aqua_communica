import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../ble/device_mapping.dart';
import '../../core/api_error.dart';
import '../../data/auth_repository.dart' show deviceTypes;
import '../../data/customers.dart';
import '../../data/models.dart';
import '../../data/providers.dart';
import '../ble/nearby_screen.dart';
import '../common/theme.dart';
import '../common/widgets.dart';
import '../tank/tank_detail_screen.dart';
import 'tank_fields.dart';

/// Set up one customer site at the customer's place: name, devices,
/// pump and alarm settings, and the Receiver over Bluetooth.
class SiteConfigScreen extends ConsumerWidget {
  const SiteConfigScreen({
    super.key,
    required this.customerId,
    required this.siteId,
  });
  final String customerId, siteId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final async = ref.watch(customerProvider(customerId));
    // Staff and the account holder edit; a family member only views.
    final role = ref.watch(currentUserProvider)?.role;
    final edit = role?.canEditSites ?? false;
    final site = async.value?.sites
        .where((s) => s.siteId == siteId)
        .firstOrNull;
    return Scaffold(
      appBar: AppBar(
        title: AquaTitle(
          site?.name ?? 'Site',
          subtitle: async.value?.name,
          mark: false,
        ),
      ),
      body: switch ((async, site)) {
        // A failed refresh keeps the site shown, with a note.
        (AsyncError(:final error), null) => ErrorView(
          error,
          onRetry: () => ref.invalidate(customerProvider(customerId)),
        ),
        (_, null) when async.isLoading => const Center(
          child: CircularProgressIndicator(),
        ),
        (_, null) => const ErrorView('This site is no longer listed.'),
        (_, final CustomerSite s) => SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (async.hasError) ...[
                const OfflineNote(),
                const SizedBox(height: 12),
              ],
              if (!edit) ...[
                NoteBox(
                  'Only the account holder can change devices and '
                  'settings.',
                  icon: Icons.lock_outline,
                ),
                const SizedBox(height: 12),
              ],
              if (!s.active) ...[
                const NoteBox(
                  'This site is switched off. Its live level is not available.',
                  icon: Icons.power_settings_new,
                  tone: Tone.warning,
                ),
                const SizedBox(height: 12),
              ],
              _DetailsCard(customerId: customerId, site: s, edit: edit),
              const SizedBox(height: 12),
              _DevicesCard(customerId: customerId, site: s, edit: edit),
              const SizedBox(height: 12),
              _SettingsCard(
                key: ValueKey('settings-${s.siteId}'),
                customerId: customerId,
                site: s,
                edit: edit,
              ),
              const SizedBox(height: 12),
              if (edit) ...[_ReceiverCard(site: s), const SizedBox(height: 12)],
              OutlinedButton.icon(
                key: const Key('openTank'),
                onPressed: s.missing.isNotEmpty || !s.active
                    ? null
                    : () => Navigator.of(context).push(
                        MaterialPageRoute<void>(
                          builder: (_) => TankDetailScreen(site: s.asSite),
                        ),
                      ),
                icon: const Icon(Icons.water_drop_outlined),
                label: const Text('Open live tank'),
              ),
            ],
          ),
        ),
      },
    );
  }
}

/// Refreshes the customer after a change. Takes the container, read before
/// the await, so it still works when the screen closed meanwhile (a widget's
/// `ref` must not be used after unmount).
void _changed(
  ProviderContainer c,
  String customerId, {
  CustomerSite? site,
  Iterable<String> uids = const [],
}) {
  c.invalidate(customerProvider(customerId));
  c.invalidate(customersProvider);
  c.invalidate(myAccountProvider);
  c.invalidate(sitesProvider);
  // Live readings of the site and its devices (and of a device just replaced
  // or removed) would otherwise show the old data until the next poll.
  if (site != null) {
    c.invalidate(levelProvider(site.siteId));
    for (final uid in {...site.devices.map((d) => d.uid), ...uids}) {
      c.invalidate(deviceProvider(uid));
    }
  }
}

ProviderContainer _container(BuildContext context) =>
    ProviderScope.containerOf(context, listen: false);

String _apiText(ApiError e) => e.fieldErrors.isEmpty
    ? e.message
    : e.fieldErrors.values.expand((v) => v).join(' ');

void _snack(BuildContext context, String text) =>
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));

const _unconfirmedText =
    'Could not confirm the change. The list is refreshed; check it.';

class _CardTitle extends StatelessWidget {
  const _CardTitle(this.icon, this.title, {this.trailing});
  final IconData icon;
  final String title;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) => Row(
    children: [
      IconTile(icon, size: 36),
      const SizedBox(width: 12),
      Expanded(
        child: Text(title, style: Theme.of(context).textTheme.titleMedium),
      ),
      ?trailing,
    ],
  );
}

// ---- Details ------------------------------------------------------------------

class _DetailsCard extends ConsumerWidget {
  const _DetailsCard({
    required this.customerId,
    required this.site,
    required this.edit,
  });
  final String customerId;
  final CustomerSite site;
  final bool edit;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = Theme.of(context).textTheme;
    return AquaCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _CardTitle(
            Icons.place_outlined,
            'Site details',
            trailing: !edit
                ? null
                : TextButton(
                    key: const Key('editSite'),
                    onPressed: () async {
                      final c = _container(context);
                      final ok = await showDialog<bool>(
                        context: context,
                        builder: (_) => _EditSiteDialog(site: site),
                      );
                      if (ok == true) _changed(c, customerId, site: site);
                    },
                    child: const Text('Edit'),
                  ),
          ),
          const SizedBox(height: 8),
          Text(site.name, style: t.bodyLarge),
          Text(
            site.location ?? 'No place set',
            style: t.bodySmall?.copyWith(color: Aqua.onSurfaceVariant),
          ),
          Text(
            site.tank.summary ?? 'No tank details set',
            style: t.bodySmall?.copyWith(color: Aqua.onSurfaceVariant),
          ),
        ],
      ),
    );
  }
}

class _EditSiteDialog extends ConsumerStatefulWidget {
  const _EditSiteDialog({required this.site});
  final CustomerSite site;

  @override
  ConsumerState<_EditSiteDialog> createState() => _EditSiteDialogState();
}

class _EditSiteDialogState extends ConsumerState<_EditSiteDialog> {
  late final _name = TextEditingController(text: widget.site.name);
  late final _place = TextEditingController(text: widget.site.location ?? '');
  late final _tank = TankFields(widget.site.tank);
  final _form = GlobalKey<FormState>();
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _name.dispose();
    _place.dispose();
    _tank.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (_name.text.trim().isEmpty) {
      setState(() => _error = 'Enter the site name.');
      return;
    }
    if (!_form.currentState!.validate()) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await ref
          .read(staffApiProvider)
          .updateSite(
            widget.site.siteId,
            name: _name.text.trim(),
            location: _place.text.trim().isEmpty ? null : _place.text.trim(),
            tank: _tank.value,
          );
      if (mounted) Navigator.pop(context, true);
    } on ApiError catch (e) {
      // No connection or no answer in time: the server may have saved the
      // site, so it is not an error to show. Close and refresh instead.
      if (!mounted) return;
      if (e.offline) {
        _unconfirmed();
        return;
      }
      setState(() => _error = _apiText(e));
    } catch (e, s) {
      // Not an API answer: the server may have saved. Report it, then close
      // and let the screen refresh, so a retry does not save the change twice.
      reportUnexpected(e, s);
      if (mounted) _unconfirmed();
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  /// The save may or may not have reached the server: say so, close, and let
  /// the caller refresh. Never offer to save again from here.
  void _unconfirmed() {
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text(
          'Could not confirm the save. The site list is refreshed; check it before saving again.',
        ),
      ),
    );
    Navigator.pop(context, true);
  }

  @override
  Widget build(BuildContext context) => PopScope(
    // No closing while saving: the result must reach the caller.
    canPop: !_busy,
    child: AlertDialog(
      title: const Text('Edit site'),
      content: Form(
        key: _form,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              TextField(
                key: const Key('siteName'),
                controller: _name,
                decoration: const InputDecoration(
                  labelText: 'Tank or site name',
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                key: const Key('sitePlace'),
                controller: _place,
                decoration: const InputDecoration(
                  labelText: 'Place (optional)',
                ),
              ),
              const SizedBox(height: 12),
              ..._tank.fields(),
              if (_error != null) ...[
                const SizedBox(height: 12),
                NoteBox(_error!, icon: Icons.error_outline, tone: Tone.error),
              ],
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: _busy ? null : () => Navigator.pop(context, false),
          child: const Text('Cancel'),
        ),
        FilledButton(
          key: const Key('dialogSave'),
          onPressed: _busy ? null : _save,
          child: const Text('Save'),
        ),
      ],
    ),
  );
}

// ---- Devices ------------------------------------------------------------------

IconData _clsIcon(String cls) => switch (cls) {
  'TX' => Icons.sensors,
  'GW' => Icons.router_outlined,
  'RX' => Icons.memory,
  'FR' => Icons.settings_input_antenna,
  _ => Icons.devices_other,
};

String _clsName(String cls) => switch (cls) {
  'TX' => 'Transmitter',
  'GW' => 'Gateway',
  'RX' => 'Receiver',
  'FR' => 'Repeater',
  _ => cls,
};

class _DevicesCard extends ConsumerStatefulWidget {
  const _DevicesCard({
    required this.customerId,
    required this.site,
    required this.edit,
  });
  final String customerId;
  final CustomerSite site;
  final bool edit;

  @override
  ConsumerState<_DevicesCard> createState() => _DevicesCardState();
}

class _DevicesCardState extends ConsumerState<_DevicesCard> {
  String? _removing;

  /// Names of the customer's other tanks that use [d], or null.
  String? _sharedWith(SiteDevice d) {
    final others = ref
        .read(customerProvider(widget.customerId))
        .value
        ?.sharedWith(widget.site, d.uid);
    return others == null || others.isEmpty
        ? null
        : others.map((s) => s.name).join(', ');
  }

  Future<void> _replace(SiteDevice d) async {
    final c = _container(context);
    final ok = await showDialog<bool>(
      context: context,
      builder: (_) => _AssignDialog(
        customerId: widget.customerId,
        site: widget.site,
        replacing: d,
        sharedWith: _sharedWith(d),
      ),
    );
    if (ok == true) _mapped(c, replaced: d.uid);
  }

  void _mapped(ProviderContainer c, {String? replaced}) {
    _changed(c, widget.customerId, site: widget.site, uids: [?replaced]);
    if (mounted) _snack(context, 'Device mapped successfully.');
  }

  Future<void> _remove(SiteDevice d) async {
    final shared = _sharedWith(d);
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Remove ${_clsName(d.cls)}?'),
        content: Text(
          '${d.cls}-${d.uid} will be taken off this site. '
          '${shared == null ? 'Its readings stop showing for the customer.' : 'It stays on $shared.'}',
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
    setState(() => _removing = d.uid);
    final c = _container(context);
    try {
      await ref.read(staffApiProvider).removeDevice(widget.site.siteId, d.uid);
      _changed(c, widget.customerId, site: widget.site, uids: [d.uid]);
    } on ApiError catch (e) {
      if (e.offline) {
        // The server may have removed it: refresh, do not keep a stale row.
        _changed(c, widget.customerId, site: widget.site, uids: [d.uid]);
        if (mounted) _snack(context, _unconfirmedText);
      } else if (mounted) {
        _snack(context, _apiText(e));
      }
    } catch (_) {
      // Not an API answer: the removal may have gone through, so refresh.
      _changed(c, widget.customerId, site: widget.site, uids: [d.uid]);
      if (mounted) _snack(context, _unconfirmedText);
    } finally {
      if (mounted) setState(() => _removing = null);
    }
  }

  @override
  Widget build(BuildContext context) {
    final customer = ref.watch(customerProvider(widget.customerId)).value;
    final shareable =
        customer?.shareableFor(widget.site) ?? const <SiteDevice>[];
    final t = Theme.of(context).textTheme;
    final s = widget.site;
    final missing = s.missing;
    return AquaCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const _CardTitle(Icons.developer_board, 'Devices'),
          const SizedBox(height: 8),
          if (missing.isNotEmpty)
            NoteBox(
              widget.edit
                  ? 'Add ${missing.map(_clsName).join(', ')} to finish this '
                        'site.'
                  : 'This site still needs ${missing.map(_clsName).join(', ')}.',
              icon: Icons.info_outline,
              tone: Tone.warning,
            ),
          for (final d in s.devices)
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: IconTile(_clsIcon(d.cls), size: 36),
              title: Text('${d.cls}-${d.uid}', style: Aqua.monoMd),
              subtitle: Text(
                [
                  _clsName(d.cls),
                  if (d.name != null) d.name!,
                  if (_sharedWith(d) case final names?) 'Shared with $names',
                ].join(' · '),
                style: t.bodySmall?.copyWith(color: Aqua.onSurfaceVariant),
              ),
              trailing: !widget.edit
                  ? null
                  : _removing == d.uid
                  ? const SizedBox(
                      width: 20,
                      height: 20,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        IconButton(
                          tooltip: 'Replace ${d.cls}-${d.uid}',
                          icon: const Icon(Icons.swap_horiz),
                          onPressed: _removing == null
                              ? () => _replace(d)
                              : null,
                        ),
                        IconButton(
                          tooltip: 'Remove ${d.cls}-${d.uid}',
                          icon: const Icon(Icons.link_off),
                          onPressed: _removing == null
                              ? () => _remove(d)
                              : null,
                        ),
                      ],
                    ),
            ),
          if (widget.edit) ...[
            const SizedBox(height: 8),
            OutlinedButton.icon(
              key: const Key('assignDevice'),
              onPressed: () async {
                final c = _container(context);
                final ok = await showDialog<bool>(
                  context: context,
                  builder: (_) =>
                      _AssignDialog(customerId: widget.customerId, site: s),
                );
                if (ok == true) _mapped(c);
              },
              icon: const Icon(Icons.add_link),
              label: const Text('Assign device'),
            ),
            if (shareable.isNotEmpty) ...[
              const SizedBox(height: 8),
              OutlinedButton.icon(
                key: const Key('shareDevice'),
                onPressed: () async {
                  final c = _container(context);
                  final ok = await showDialog<bool>(
                    context: context,
                    builder: (_) => _ShareDialog(
                      customer: customer!,
                      site: s,
                      devices: shareable,
                    ),
                  );
                  if (ok == true) {
                    _changed(c, widget.customerId, site: s);
                  }
                },
                icon: const Icon(Icons.share_outlined),
                label: const Text('Use another tank\'s device'),
              ),
            ],
          ],
        ],
      ),
    );
  }
}

/// Picks a Gateway or repeater of the customer's other tanks for this one.
class _ShareDialog extends ConsumerStatefulWidget {
  const _ShareDialog({
    required this.customer,
    required this.site,
    required this.devices,
  });
  final Customer customer;
  final CustomerSite site;
  final List<SiteDevice> devices;

  @override
  ConsumerState<_ShareDialog> createState() => _ShareDialogState();
}

class _ShareDialogState extends ConsumerState<_ShareDialog> {
  bool _busy = false;
  String? _error;

  Future<void> _share(SiteDevice d) async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await ref.read(staffApiProvider).shareDevice(widget.site.siteId, d.uid);
      if (mounted) Navigator.pop(context, true);
    } on ApiError catch (e) {
      if (!mounted) return;
      // No connection: the share may have been saved. Close and refresh.
      if (e.offline) {
        _unconfirmed();
        return;
      }
      setState(() => _error = _apiText(e));
    } catch (e, s) {
      // Not an API answer: the share may have been saved. Report it, then close and refresh.
      reportUnexpected(e, s);
      if (mounted) _unconfirmed();
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  /// The share may or may not have reached the server: say so, close, and let
  /// the caller refresh. Never offer to share again from here.
  void _unconfirmed() {
    ScaffoldMessenger.of(context)
        .showSnackBar(const SnackBar(content: Text(_unconfirmedText)));
    Navigator.pop(context, true);
  }

  @override
  Widget build(BuildContext context) => PopScope(
    // No closing while saving: the result must reach the caller.
    canPop: !_busy,
    child: AlertDialog(
      title: const Text('Use another tank\'s device'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Text(
              'Tanks can share a Gateway or a repeater. Each tank needs its '
              'own Transmitter and Receiver. A Gateway sends readings directly to one Receiver only. The Receiver of a '
              'second tank does not get readings yet. The app still shows its level.',
            ),
            const SizedBox(height: 8),
            for (final d in widget.devices)
              ListTile(
                key: Key('share-${d.uid}'),
                contentPadding: EdgeInsets.zero,
                enabled: !_busy,
                leading: IconTile(_clsIcon(d.cls), size: 36),
                title: Text('${d.cls}-${d.uid}', style: Aqua.monoMd),
                subtitle: Text(
                  [
                    _clsName(d.cls),
                    if (widget.customer.sharedWith(widget.site, d.uid)
                        case final others when others.isNotEmpty)
                      others.map((s) => s.name).join(', '),
                  ].join(' · '),
                ),
                onTap: () => _share(d),
              ),
            if (_error != null) ...[
              const SizedBox(height: 12),
              NoteBox(_error!, icon: Icons.error_outline, tone: Tone.error),
            ],
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: _busy ? null : () => Navigator.pop(context, false),
          child: const Text('Cancel'),
        ),
      ],
    ),
  );
}

class _AssignDialog extends ConsumerStatefulWidget {
  const _AssignDialog({
    required this.customerId,
    required this.site,
    this.replacing,
    this.sharedWith,
  });
  final String customerId;
  final CustomerSite site;

  /// The device the new one takes over from, or null to add a device.
  final SiteDevice? replacing;

  /// Names of the other tanks that use [replacing]: they change too.
  final String? sharedWith;

  @override
  ConsumerState<_AssignDialog> createState() => _AssignDialogState();
}

class _AssignDialogState extends ConsumerState<_AssignDialog> {
  final _serial = TextEditingController();

  /// A replacement has the old device's class; only a repeater has a choice.
  late final _types = {
    for (final e in deviceTypes.entries)
      if (widget.replacing == null ||
          clsForType(e.key) == widget.replacing!.cls)
        e.key: e.value,
  };
  late String _type = widget.replacing == null
      ? _firstMissingType()
      : _types.containsKey(widget.replacing!.type)
      ? widget.replacing!.type!
      : _types.isEmpty
      ? ''
      : _types.keys.first;
  late final _link = ref.read(deviceLinkProvider);
  late final _mapping = DeviceMapping(ref.read(staffApiProvider), _link);
  MappingStep? _step;
  String? _error;
  bool get _busy => _step != null;

  @override
  void dispose() {
    _serial.dispose();
    super.dispose();
  }

  String _firstMissingType() {
    final m = widget.site.missing;
    return switch (m.isEmpty ? '' : m.first) {
      'GW' => 'gateway',
      'RX' => 'receiver',
      _ => 'transmitter',
    };
  }

  /// Asks what happened to the old unit. Returns 'cleared', 'released' or null
  /// (cancelled). 'released' only after a second confirmation.
  Future<String?> _chooseOldUnit() async {
    final cleared = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Old device'),
        content: const Text(
          'Was the old device cleared over Bluetooth? If it is dead or lost and '
          'cannot be cleared, choose Dead or lost.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(c),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(c, false),
            child: const Text('Dead or lost'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(c, true),
            child: const Text('Cleared'),
          ),
        ],
      ),
    );
    if (!mounted || cleared == null) return null;
    if (cleared) return 'cleared';
    final release = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Release the old device?'),
        content: const Text(
          'The server marks it released. Use this only when it cannot be cleared.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(c, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(c, true),
            child: const Text('Release'),
          ),
        ],
      ),
    );
    return release == true ? 'released' : null;
  }

  Future<void> _save() async {
    if (_serial.text.trim().isEmpty) {
      setState(() => _error = 'Enter the serial number printed on the device.');
      return;
    }
    final old = widget.replacing;
    final cls = clsForType(_type);
    // Known here already: do not map a device the site cannot take.
    if (old == null &&
        const {'TX', 'GW', 'RX'}.contains(cls) &&
        widget.site.devices.any((d) => d.cls == cls)) {
      setState(() => _error = 'This site already has a $cls. Remove it first.');
      return;
    }
    // The old unit must be cleared over Bluetooth, or be dead or lost (released).
    final oldUnit = old == null ? null : await _chooseOldUnit();
    if (old != null && oldUnit == null) return;
    final api = ref.read(staffApiProvider);
    final serial = _serial.text.trim();
    final siteId = widget.site.siteId;
    setState(() {
      _step = MappingStep.check;
      _error = null;
    });
    try {
      await _mapping.run(
        serial: serial,
        type: _type,
        onStep: (s) {
          if (mounted) setState(() => _step = s);
        },
        save: (stored) => old == null
            ? api.assignDevice(siteId, serialNumber: stored, deviceType: _type)
            : api.replaceDevice(
                siteId,
                old.uid,
                serialNumber: stored,
                deviceType: _type,
                oldUnit: oldUnit!,
              ),
        isSaved: (stored) async {
          try {
            final c = await api.customer(widget.customerId);
            return c.sites.any(
              (s) => s.siteId == siteId && hasSerial(s, stored),
            );
          } on ApiError {
            return false;
          }
        },
      );
      if (mounted) Navigator.pop(context, true);
    } on MappingException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } on ApiError catch (e) {
      if (mounted) {
        setState(
          () => _error = _mapping.isConfirmed(serial, _type)
              ? 'The device confirmed, but the server has not recorded it: '
                    '${_apiText(e)}'
              : _apiText(e),
        );
      }
    } catch (e, s) {
      // Not a known answer: nothing more is known, so say so and let the
      // user check before trying again.
      reportUnexpected(e, s);
      if (mounted) {
        setState(() => _error = 'Something went wrong. Please try again.');
      }
    } finally {
      if (mounted) setState(() => _step = null);
    }
  }

  Widget _stepRow(MappingStep s, String text) {
    final now = _step!;
    final t = Theme.of(context).textTheme;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        children: [
          Icon(
            s.index < now.index
                ? Icons.check_circle
                : s == now
                ? Icons.arrow_circle_right_outlined
                : Icons.circle_outlined,
            size: 20,
            color: s.index <= now.index ? Aqua.primary : Aqua.outline,
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(text, style: s == now ? t.titleSmall : t.bodyMedium),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) => PopScope(
    // No closing while saving: the result must reach the caller.
    canPop: !_busy,
    child: AlertDialog(
      title: Text(
        widget.replacing == null
            ? 'Assign device'
            : 'Replace ${_clsName(widget.replacing!.cls)}',
      ),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (widget.replacing case final old?) ...[
              Text(
                [
                  'The new device takes the place of ${old.cls}-${old.uid}.',
                  if (widget.sharedWith != null)
                    'It also changes on ${widget.sharedWith}.',
                  if (old.cls == 'TX')
                    'Level history starts again with the new Transmitter.',
                ].join(' '),
              ),
              const SizedBox(height: 12),
            ],
            if (_types.isEmpty) ...[
              const NoteBox(
                'No device types are available to choose from. Try again later.',
                icon: Icons.error_outline,
                tone: Tone.error,
              ),
              const SizedBox(height: 12),
            ] else if (_types.length > 1) ...[
              DropdownButtonFormField<String>(
                key: const Key('assignType'),
                initialValue: _type,
                isExpanded: true,
                decoration: const InputDecoration(labelText: 'Device type'),
                items: [
                  for (final e in _types.entries)
                    DropdownMenuItem(value: e.key, child: Text(e.value)),
                ],
                onChanged: _busy
                    ? null
                    : (v) => setState(() => _type = v ?? _type),
              ),
              const SizedBox(height: 12),
            ],
            TextField(
              key: const Key('assignSerial'),
              controller: _serial,
              enabled: !_busy,
              onChanged: (_) => setState(() {}),
              textCapitalization: TextCapitalization.characters,
              decoration: InputDecoration(
                labelText: widget.replacing == null
                    ? 'Serial number'
                    : 'New serial number',
                helperText: 'As registered by production',
              ),
              onSubmitted: (_) {
                if (!_busy) _save();
              },
            ),
            if (_busy) ...[
              const SizedBox(height: 12),
              _stepRow(
                MappingStep.check,
                'Checking the device with the server',
              ),
              _stepRow(
                MappingStep.device,
                _link.simulated
                    ? 'Sending details to the device (demo, no real Bluetooth)'
                    : 'Sending details to the device. Stay close to it.',
              ),
              _stepRow(MappingStep.save, 'Recording it as mapped'),
            ],
            if (_error != null) ...[
              const SizedBox(height: 12),
              NoteBox(_error!, icon: Icons.error_outline, tone: Tone.error),
            ],
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: _busy ? null : () => Navigator.pop(context, false),
          child: const Text('Cancel'),
        ),
        FilledButton(
          key: const Key('dialogSave'),
          onPressed: _busy || _types.isEmpty ? null : _save,
          child: _busy
              ? const SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : Text(
                  _mapping.isConfirmed(_serial.text.trim(), _type)
                      ? 'Try again'
                      : widget.replacing == null
                      ? 'Assign'
                      : 'Replace',
                ),
        ),
      ],
    ),
  );
}

// ---- Pump & alarm settings ----------------------------------------------------

class _SettingsCard extends ConsumerStatefulWidget {
  const _SettingsCard({
    super.key,
    required this.customerId,
    required this.site,
    required this.edit,
  });
  final String customerId;
  final CustomerSite site;
  final bool edit;

  @override
  ConsumerState<_SettingsCard> createState() => _SettingsCardState();
}

class _SettingsCardState extends ConsumerState<_SettingsCard> {
  late SiteSettings _s = widget.site.settings;
  bool _busy = false;
  String? _error;

  /// The values last saved here. Used when the re-fetch after a save fails,
  /// so the card does not keep offering a save that already went through.
  SiteSettings? _savedAs;

  bool get _dirty => _differs(_savedAs ?? widget.site.settings, _s);

  static bool _differs(SiteSettings a, SiteSettings b) =>
      a.pumpMaxRunMin != b.pumpMaxRunMin ||
      a.lowAlarmPct != b.lowAlarmPct ||
      a.offlineAlertMin != b.offlineAlertMin;

  @override
  void didUpdateWidget(_SettingsCard old) {
    super.didUpdateWidget(old);
    // A re-fetch with new stored settings replaces the local saved mark.
    if (_differs(old.site.settings, widget.site.settings)) _savedAs = null;
    // Compare with the settings this card was showing (the old widget's),
    // not the new ones: untouched values then follow a re-fetch, while the
    // user's unsaved edits are kept.
    if (!_busy && !_differs(old.site.settings, _s)) {
      _s = widget.site.settings;
    }
  }

  Future<void> _save() async {
    final bad = _s.validate();
    if (bad != null) {
      setState(() => _error = bad);
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    final c = _container(context);
    final saving = _s;
    try {
      await ref.read(staffApiProvider).saveSettings(widget.site.siteId, saving);
      _savedAs = saving;
      _changed(c, widget.customerId, site: widget.site);
      if (mounted) _snack(context, 'Settings saved for ${widget.site.name}.');
    } on ApiError catch (e) {
      if (mounted) setState(() => _error = _apiText(e));
    } catch (_) {
      if (mounted) {
        setState(() => _error = 'Something went wrong. Please try again.');
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final sub = t.bodySmall?.copyWith(color: Aqua.onSurfaceVariant);
    return AquaCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const _CardTitle(Icons.tune, 'Pump & alarm settings'),
          const SizedBox(height: 12),
          if (_s.validate() case final bad?
              when widget.edit && bad != _error) ...[
            NoteBox(
              'The saved settings are out of range: $bad '
              'Change them here and save.',
              icon: Icons.warning_amber_rounded,
              tone: Tone.warning,
            ),
            const SizedBox(height: 12),
          ],
          FieldLabel(
            'Pump run limit',
            trailing: Text(
              '${_s.pumpMaxRunMin} min',
              key: const Key('runLimitValue'),
              style: Aqua.monoSm,
            ),
          ),
          Text('The Receiver stops the pump after this long.', style: sub),
          Slider(
            key: const Key('runLimit'),
            // A stored value outside 5–60 (legacy row) must not break the
            // card: the slider shows the nearest end, the note says why.
            value: _s.pumpMaxRunMin.clamp(5, 60).toDouble(),
            min: 5,
            max: 60,
            divisions: 11,
            label: '${_s.pumpMaxRunMin} min',
            onChanged: !widget.edit || _busy
                ? null
                : (v) => setState(
                    () => _s = _s.copyWith(pumpMaxRunMin: v.round()),
                  ),
          ),
          const FieldLabel('Low-water alert'),
          const SizedBox(height: 6),
          SegmentedButton<int>(
            key: const Key('lowAlarm'),
            segments: const [
              ButtonSegment(value: 0, label: Text('Off')),
              ButtonSegment(value: 25, label: Text('25 %')),
              ButtonSegment(value: 50, label: Text('50 %')),
            ],
            selected: {_s.lowAlarmPct},
            onSelectionChanged: !widget.edit || _busy
                ? null
                : (v) => setState(() => _s = _s.copyWith(lowAlarmPct: v.first)),
          ),
          const SizedBox(height: 16),
          FieldLabel(
            'Offline alert after',
            trailing: Text('${_s.offlineAlertMin} min', style: Aqua.monoSm),
          ),
          Slider(
            key: const Key('offlineAfter'),
            value: _s.offlineAlertMin.clamp(10, 120).toDouble(),
            min: 10,
            max: 120,
            divisions: 22,
            label: '${_s.offlineAlertMin} min',
            onChanged: !widget.edit || _busy
                ? null
                : (v) => setState(
                    () => _s = _s.copyWith(offlineAlertMin: v.round()),
                  ),
          ),
          if (_error != null) ...[
            NoteBox(_error!, icon: Icons.error_outline, tone: Tone.error),
            const SizedBox(height: 12),
          ],
          if (widget.edit)
            FilledButton(
              key: const Key('saveSettings'),
              onPressed: _busy || !_dirty ? null : _save,
              child: _busy
                  ? const SizedBox(
                      width: 20,
                      height: 20,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : Text(_dirty ? 'Save settings' : 'Saved'),
            ),
        ],
      ),
    );
  }
}

// ---- Receiver over Bluetooth ------------------------------------------------

class _ReceiverCard extends StatelessWidget {
  const _ReceiverCard({required this.site});
  final CustomerSite site;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final rx = site.byCls('RX');
    return AquaCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const _CardTitle(Icons.bluetooth, 'Receiver pump mode'),
          const SizedBox(height: 8),
          Text(
            rx == null
                ? 'Assign a Receiver to this site first.'
                : 'Stand next to RX-${rx.uid}. Find it in Nearby, then choose '
                      'Receiver settings to set start-hold, stop-until-start '
                      'and the starter pulse. The server signs the change; '
                      'internet is needed.',
            style: t.bodySmall?.copyWith(color: Aqua.onSurfaceVariant),
          ),
          const SizedBox(height: 12),
          OutlinedButton.icon(
            key: const Key('findReceiver'),
            onPressed: rx == null
                ? null
                : () => Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) =>
                          NearbyScreen(standalone: true, siteRxUid: rx.uid),
                    ),
                  ),
            icon: const Icon(Icons.bluetooth_searching),
            label: const Text('Find receiver nearby'),
          ),
        ],
      ),
    );
  }
}

extension on CustomerSite {
  SiteDevice? byCls(String c) => devices.where((d) => d.cls == c).firstOrNull;
}
