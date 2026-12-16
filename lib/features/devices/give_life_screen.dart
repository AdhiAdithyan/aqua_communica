import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../ble/device_activation.dart';
import '../../ble/device_mapping.dart' show MappingException;
import '../../core/api_error.dart';
import '../../data/given_devices.dart';
import '../../data/providers.dart';
import '../common/theme.dart';
import '../common/widgets.dart';
import 'print_label.dart';

/// Production: gives a blank device its identity. Choose the type, choose the
/// device found over Bluetooth, then the server creates the serial number and
/// the app writes it to the device.
class GiveLifeScreen extends ConsumerStatefulWidget {
  const GiveLifeScreen({super.key});

  @override
  ConsumerState<GiveLifeScreen> createState() => _GiveLifeScreenState();
}

enum _Busy { types, scan, create, write }

class _GiveLifeScreenState extends ConsumerState<GiveLifeScreen> {
  List<ActivationType> _types = const [];
  ActivationType? _type;

  /// Null until a scan has finished.
  List<BlankDevice>? _found;
  BlankDevice? _device;

  /// Set once the server has used up a number: from then on only writing is
  /// tried again, never creating.
  CreatedDevice? _created;

  /// Set once the device has confirmed.
  GivenDevice? _given;
  _Busy? _busy;
  String? _error;

  bool get _unsent => _created != null && _given == null;
  bool get _locked =>
      _created != null || _busy == _Busy.create || _busy == _Busy.write;

  @override
  void initState() {
    super.initState();
    _loadTypes();
  }

  static String _text(Object e) => switch (e) {
    ApiError(:final fieldErrors, :final message) =>
      fieldErrors.isEmpty
          ? message
          : fieldErrors.values.expand((m) => m).join(' '),
    MappingException(:final message) => message,
    _ => 'Something went wrong. Please try again.',
  };

  Future<void> _loadTypes() async {
    setState(() {
      _busy = _Busy.types;
      _error = null;
    });
    try {
      final types = await ref.read(authRepositoryProvider).activationTypes();
      if (mounted) setState(() => _types = types);
    } catch (e) {
      if (mounted) setState(() => _error = _text(e));
    } finally {
      if (mounted) setState(() => _busy = null);
    }
  }

  Future<void> _scan(ActivationType type) async {
    setState(() {
      _type = type;
      _found = null;
      _device = null;
      _created = null;
      _given = null;
      _busy = _Busy.scan;
      _error = null;
    });
    List<BlankDevice>? found;
    String? error;
    try {
      found = await ref.read(activationLinkProvider).scan(type.bluetoothName);
      found = [...found]..sort((a, b) => b.rssi.compareTo(a.rssi));
    } catch (e) {
      error = _text(e);
    }
    // Another type was chosen meanwhile: its own scan reports.
    if (!mounted || _type != type) return;
    setState(() {
      _found = found;
      _error = error;
      _busy = null;
    });
  }

  Future<void> _create() async {
    final type = _type, device = _device;
    if (_busy != null || type == null || device == null) return;
    setState(() {
      _busy = _Busy.create;
      _error = null;
    });
    try {
      final created =
          _created ??
          await ref.read(authRepositoryProvider).createDevice(type.deviceType);
      if (!mounted) return;
      setState(() {
        _created = created;
        _busy = _Busy.write;
      });
      await ref.read(activationLinkProvider).writeIdentity(device, created);
      final given = GivenDevice(created, DateTime.now());
      // The device has its number now: a failed save must not offer to send
      // it again.
      String? problem;
      try {
        await ref.read(givenDeviceStoreProvider).add(given);
      } catch (_) {
        problem =
            'The device is ready, but its details could not be saved on this '
            'phone. Print the label or write them down now.';
      }
      if (mounted) {
        setState(() {
          _given = given;
          _error = problem;
        });
      }
    } catch (e) {
      if (!mounted) return;
      setState(
        () => _error = e is ApiError && e.offline
            ? '${e.message} The server may still have created a number; '
                  'trying again creates another one.'
            : _text(e),
      );
    } finally {
      if (mounted) setState(() => _busy = null);
    }
  }

  Future<void> _confirmLeave() async {
    if (_busy != null) return;
    final leave = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Leave without sending?'),
        content: Text(
          'Serial number ${_created!.serialNumber} is created but not on the '
          'device. If you leave, this app cannot send it any more.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(c, true),
            child: const Text('Leave'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(c, false),
            child: const Text('Stay'),
          ),
        ],
      ),
    );
    if (leave == true && mounted) Navigator.pop(context);
  }

  static String _signal(int rssi) => rssi >= -60
      ? 'Strong signal'
      : rssi >= -75
      ? 'Medium signal'
      : 'Weak signal';

  Widget _choice({
    required Key key,
    required String title,
    required String subtitle,
    required bool selected,
    required VoidCallback? onTap,
  }) => Padding(
    padding: const EdgeInsets.only(bottom: 8),
    child: Semantics(
      selected: selected,
      child: AquaCard(
        key: key,
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        onTap: onTap,
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title, style: Theme.of(context).textTheme.titleSmall),
                  Text(
                    subtitle,
                    style: Aqua.monoSm.copyWith(color: Aqua.onSurfaceVariant),
                  ),
                ],
              ),
            ),
            Icon(
              selected ? Icons.check_circle : Icons.circle_outlined,
              color: selected ? Aqua.primary : Aqua.outlineVariant,
            ),
          ],
        ),
      ),
    ),
  );

  Widget _details(CreatedDevice d) {
    final given = _given;
    return AquaCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Align(
            alignment: Alignment.centerLeft,
            child: StatusPill(
              given != null
                  ? 'On the device'
                  : _busy == _Busy.write
                  ? 'Sending to the device…'
                  : 'Not on the device yet',
              tone: given != null ? Tone.success : Tone.warning,
            ),
          ),
          const SizedBox(height: 8),
          if (given != null)
            DeviceDetails(given)
          else
            Text('Serial number ${d.serialNumber}'),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final type = _type, found = _found, created = _created;
    final creating = _busy == _Busy.create || _busy == _Busy.write;
    return PopScope(
      canPop: !creating && !_unsent,
      onPopInvokedWithResult: (popped, _) {
        if (!popped) _confirmLeave();
      },
      child: Scaffold(
        appBar: AppBar(title: const Text('Give Life To Device')),
        body: SafeArea(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (ref.watch(activationLinkProvider).simulated) ...[
                  const NoteBox(
                    'Demo: the devices, the serial numbers and the Bluetooth '
                    'connection are simulated.',
                    icon: Icons.science_outlined,
                    tone: Tone.warning,
                  ),
                  const SizedBox(height: 16),
                ],
                const SectionHeader('1. Device type'),
                if (_busy == _Busy.types)
                  const Center(child: CircularProgressIndicator()),
                // After a choice only the chosen one stays, to keep the
                // devices in view.
                for (final x in _types)
                  if (type == null || x == type)
                    _choice(
                      key: Key('type-${x.deviceType}'),
                      title: x.label,
                      subtitle: x.bluetoothName,
                      selected: x == type,
                      onTap: _locked || x == type ? null : () => _scan(x),
                    ),
                if (type != null && !_locked)
                  Align(
                    alignment: Alignment.centerRight,
                    child: TextButton(
                      onPressed: () => setState(() {
                        _type = null;
                        _found = null;
                        _device = null;
                        _busy = null;
                        _error = null;
                      }),
                      child: const Text('Change type'),
                    ),
                  ),
                if (type != null) ...[
                  const SectionHeader('2. Nearby devices'),
                  // The scan cannot tell these types apart, and a wrong
                  // choice uses up a number.
                  if (_types.any(
                    (x) => x != type && x.bluetoothName == type.bluetoothName,
                  ))
                    Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: NoteBox(
                        'Other device types also use the name '
                        '${type.bluetoothName}. Check that the device really '
                        'is a ${type.label}.',
                        icon: Icons.info_outline,
                        tone: Tone.warning,
                      ),
                    ),
                  if (_busy == _Busy.scan)
                    const Center(child: CircularProgressIndicator()),
                  if (found != null && found.isEmpty)
                    NoteBox(
                      'No device named ${type.bluetoothName} found. Switch it '
                      'on, stand close to it and scan again.',
                      icon: Icons.bluetooth_searching,
                    ),
                  for (final d in found ?? const <BlankDevice>[])
                    if (!_locked || d == _device)
                      _choice(
                        key: Key('device-${d.address}'),
                        title: '${d.name} · ${_signal(d.rssi)}',
                        subtitle: '${d.address} · ${d.rssi} dBm',
                        selected: d == _device,
                        onTap: _locked
                            ? null
                            : () => setState(() => _device = d),
                      ),
                  if (!_locked && _busy == null)
                    Align(
                      alignment: Alignment.centerRight,
                      child: TextButton(
                        onPressed: () => _scan(type),
                        child: const Text('Scan again'),
                      ),
                    ),
                ],
                if (created != null) ...[
                  const SectionHeader('3. New device'),
                  _details(created),
                ],
                if (_error != null) ...[
                  const SizedBox(height: 16),
                  NoteBox(_error!, icon: Icons.error_outline, tone: Tone.error),
                ],
                if (_given case final given?) ...[
                  const SizedBox(height: 16),
                  // A label goes with every finished device.
                  PrintLabel(
                    given,
                    key: ValueKey(given.identity.serialNumber),
                    auto: true,
                  ),
                ],
                const SizedBox(height: 16),
                if (_types.isEmpty && _busy == null)
                  OutlinedButton(
                    onPressed: _loadTypes,
                    child: const Text('Try again'),
                  )
                else if (_given != null)
                  FilledButton(
                    onPressed: () => _scan(type!),
                    child: const Text('Next device'),
                  )
                else if (type != null)
                  FilledButton(
                    key: const Key('createDevice'),
                    onPressed: _device == null || _busy != null
                        ? null
                        : _create,
                    child: Text(switch (_busy) {
                      _Busy.create => 'Creating…',
                      _Busy.write => 'Sending to the device…',
                      _ => _unsent ? 'Send again' : 'Create new device',
                    }),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
