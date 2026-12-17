import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../ble/device_activation.dart';
import '../../ble/device_mapping.dart' show MappingException;
import '../../data/given_devices.dart';
import '../../data/providers.dart';
import '../common/widgets.dart';
import 'device_choice.dart';
import 'print_label.dart';

enum DeviceAction {
  reset('Reset Device'),
  replace('Replace device');

  const DeviceAction(this.title);
  final String title;
}

enum _Busy { find, scan, device, server }

/// Production: work on a registered device, found by its serial number.
///
/// - Reset: clears the device over Bluetooth, then the server removes it from
///   its mapping and marks it unregistered.
/// - Replace: writes the details of a faulty device to another, blank device,
///   which takes its place under the same serial number.
class DeviceServiceScreen extends ConsumerStatefulWidget {
  const DeviceServiceScreen(this.action, {super.key});
  final DeviceAction action;

  @override
  ConsumerState<DeviceServiceScreen> createState() =>
      _DeviceServiceScreenState();
}

class _DeviceServiceScreenState extends ConsumerState<DeviceServiceScreen> {
  final _serial = TextEditingController();

  /// What the server has registered under the serial number.
  CreatedDevice? _details;

  /// Bluetooth name to look for: the device's own (reset), or the one blank
  /// devices of its type show (replace).
  String _name = '';
  List<NearbyDevice>? _found;
  NearbyDevice? _device;

  /// Reset: set once the device is cleared. From then on only telling the
  /// server is tried again.
  CreatedDevice? _cleared;
  bool _resetDone = false;

  /// Replace: a write to the chosen device was started, so it may already
  /// hold the details although it did not confirm.
  bool _sent = false;
  GivenDevice? _given;

  _Busy? _busy;
  String? _error;

  bool get _reset => widget.action == DeviceAction.reset;
  bool get _done => _resetDone || _given != null;
  bool get _unreported => _cleared != null && !_resetDone;
  bool get _working => _busy == _Busy.device || _busy == _Busy.server;

  @override
  void dispose() {
    _serial.dispose();
    super.dispose();
  }

  /// Runs one step: shows [busy] meanwhile, and the message when it fails.
  Future<void> _step(_Busy busy, Future<void> Function() run) async {
    if (_busy != null) return;
    setState(() {
      _busy = busy;
      _error = null;
    });
    try {
      await run();
    } catch (e) {
      if (mounted) setState(() => _error = deviceErrorText(e));
    } finally {
      if (mounted) setState(() => _busy = null);
    }
  }

  void _startOver() => setState(() {
    _serial.clear();
    _details = _cleared = null;
    _found = null;
    _device = null;
    _given = null;
    _resetDone = _sent = false;
    _error = null;
  });

  Future<void> _find() async {
    final serial = _serial.text.trim().toUpperCase();
    if (serial.isEmpty) {
      setState(() => _error = 'Enter the serial number.');
      return;
    }
    FocusScope.of(context).unfocus();
    await _step(_Busy.find, () async {
      final repo = ref.read(authRepositoryProvider);
      final details = await repo.deviceDetails(serial);
      var name = details.bluetoothName;
      if (!_reset) {
        final types = await repo.activationTypes();
        final type = types
            .where((t) => t.deviceType == details.deviceType)
            .firstOrNull;
        if (type == null) {
          throw const MappingException(
            'The server sent no Bluetooth name for this type of device.',
          );
        }
        name = type.bluetoothName;
      }
      if (!mounted) return;
      setState(() {
        _details = details;
        _name = name;
      });
    });
    if (mounted && _details != null) await _scan();
  }

  Future<void> _scan() => _step(_Busy.scan, () async {
    setState(() {
      _found = null;
      _device = null;
      _sent = false;
    });
    final all = await ref.read(activationLinkProvider).scan(_name);
    if (!mounted) return;
    setState(() {
      _found = [
        for (final d in all)
          // SILBTTX0001 must not offer SILBTTX00012.
          if (!_reset || d.name == _name) d,
      ]..sort((a, b) => b.rssi.compareTo(a.rssi));
      if (_reset && _found!.length == 1) _device = _found!.single;
    });
  });

  Future<bool> _ask(String title, String text, String yes, String no) async =>
      await showDialog<bool>(
        context: context,
        builder: (c) => AlertDialog(
          title: Text(title),
          content: Text(text),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(c, false),
              child: Text(no),
            ),
            FilledButton(
              key: const Key('confirm'),
              onPressed: () => Navigator.pop(c, true),
              child: Text(yes),
            ),
          ],
        ),
      ) ??
      false;

  Future<void> _runReset() async {
    final details = _details!, device = _device;
    if (_cleared == null) {
      if (device == null) return;
      final yes = await _ask(
        'Reset this device?',
        'All data inside ${details.serialNumber} is cleared, and the server '
            'removes it from its site and marks it unregistered. This cannot '
            'be undone.',
        'Reset',
        'Cancel',
      );
      if (!yes || !mounted) return;
    }
    await _step(_Busy.device, () async {
      if (_cleared == null) {
        final link = ref.read(activationLinkProvider);
        final held = await link.readIdentity(device!);
        // Null: an earlier clear arrived although its answer was lost.
        if (held != null) {
          if (held.serialNumber != details.serialNumber) {
            throw MappingException(
              'This device has serial number ${held.serialNumber}, not '
              '${details.serialNumber}. Nothing was cleared.',
            );
          }
          await link.clearIdentity(device);
          if (await link.readIdentity(device) != null) {
            throw const MappingException(
              'The device still holds its data. Try again.',
            );
          }
        }
        _cleared = held ?? details;
      }
      if (!mounted) return;
      setState(() => _busy = _Busy.server);
      await ref.read(authRepositoryProvider).resetDevice(_cleared!);
      if (mounted) setState(() => _resetDone = true);
    });
  }

  Future<void> _runReplace() => _step(_Busy.device, () async {
    final details = _details!, device = _device!;
    final link = ref.read(activationLinkProvider);
    if (!_sent) {
      final held = await link.readIdentity(device);
      if (held != null) {
        throw MappingException(
          'This device already has serial number ${held.serialNumber}. Choose '
          'a blank device, or reset this one first.',
        );
      }
      _sent = true;
    }
    final given = GivenDevice(
      await writeAndReadBack(link, device, details),
      DateTime.now(),
    );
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
  });

  Future<void> _confirmLeave() async {
    if (_busy != null) return;
    final stay = await _ask(
      'Leave without telling the server?',
      'The device is cleared, but the server still has '
          '${_details!.serialNumber} as registered. If you leave, this app '
          'cannot finish the reset.',
      'Stay',
      'Leave',
    );
    if (!stay && mounted) Navigator.pop(context);
  }

  List<Widget> _nearby() {
    final found = _found;
    final locked = _working || _cleared != null || _done;
    return [
      SectionHeader(_reset ? '2. Nearby device' : '2. Blank device'),
      if (_busy == _Busy.scan) const Center(child: CircularProgressIndicator()),
      if (found != null && found.isEmpty)
        NoteBox(
          'No device named $_name found. Switch it on, stand close to it and '
          'scan again.',
          icon: Icons.bluetooth_searching,
        ),
      for (final d in found ?? const <NearbyDevice>[])
        if (!locked || d == _device)
          DeviceChoice(
            key: Key('device-${d.address}'),
            title: '${d.name} · ${signalText(d.rssi)}',
            subtitle: '${d.address} · ${d.rssi} dBm',
            selected: d == _device,
            onTap: locked
                ? null
                : () => setState(() {
                    if (d != _device) _sent = false;
                    _device = d;
                    _error = null;
                  }),
          ),
      if (!locked && _busy == null)
        Align(
          alignment: Alignment.centerRight,
          child: TextButton(onPressed: _scan, child: const Text('Scan again')),
        ),
    ];
  }

  @override
  Widget build(BuildContext context) {
    final link = ref.watch(activationLinkProvider);
    final details = _details;
    return PopScope(
      canPop: !_working && !_unreported,
      onPopInvokedWithResult: (popped, _) {
        if (!popped) _confirmLeave();
      },
      child: Scaffold(
        appBar: AppBar(title: Text(widget.action.title)),
        body: SafeArea(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (link.simulated) ...[
                  const NoteBox(
                    'Demo: the devices, the serial numbers and the Bluetooth '
                    'connection are simulated. Use the serial number of a '
                    'device given life since the app was opened.',
                    icon: Icons.science_outlined,
                    tone: Tone.warning,
                  ),
                  const SizedBox(height: 16),
                ],
                if (!link.available) ...[
                  const NoteBox(
                    'Connecting to a device over Bluetooth is not available '
                    'in this version of the app yet.',
                    icon: Icons.bluetooth_disabled,
                    tone: Tone.warning,
                  ),
                  const SizedBox(height: 16),
                ],
                SectionHeader(
                  _reset ? '1. Device to reset' : '1. Device to replace',
                ),
                if (details == null) ...[
                  TextField(
                    key: const Key('serialNumber'),
                    controller: _serial,
                    enabled: link.available && _busy == null,
                    autocorrect: false,
                    textCapitalization: TextCapitalization.characters,
                    decoration: const InputDecoration(
                      labelText: 'Serial number',
                    ),
                    onSubmitted: (_) => _find(),
                  ),
                ] else ...[
                  AquaCard(child: IdentityDetails(details)),
                  if (_busy == null && _cleared == null && !_done)
                    Align(
                      alignment: Alignment.centerRight,
                      child: TextButton(
                        onPressed: _startOver,
                        child: const Text('Change serial number'),
                      ),
                    ),
                  ..._nearby(),
                ],
                if (_resetDone) ...[
                  const SizedBox(height: 16),
                  NoteBox(
                    '${details!.serialNumber} is cleared and unregistered.',
                    icon: Icons.check_circle_outline,
                    tone: Tone.success,
                  ),
                ],
                if (_given case final given?) ...[
                  const SectionHeader('3. Details on the new device'),
                  AquaCard(child: DeviceDetails(given)),
                  const SizedBox(height: 16),
                  PrintLabel(given),
                ],
                if (_error != null) ...[
                  const SizedBox(height: 16),
                  NoteBox(_error!, icon: Icons.error_outline, tone: Tone.error),
                ],
                const SizedBox(height: 16),
                if (_done)
                  FilledButton(
                    onPressed: _startOver,
                    child: const Text('Next device'),
                  )
                else if (details == null)
                  FilledButton(
                    key: const Key('findDevice'),
                    onPressed: link.available && _busy == null ? _find : null,
                    child: Text(
                      _busy == _Busy.find
                          ? 'Asking the server…'
                          : 'Find device',
                    ),
                  )
                else
                  FilledButton(
                    key: const Key('runAction'),
                    onPressed: _busy != null || _device == null
                        ? null
                        : _reset
                        ? _runReset
                        : _runReplace,
                    child: Text(switch (_busy) {
                      _Busy.device =>
                        _reset
                            ? 'Clearing the device…'
                            : 'Sending to the device…',
                      _Busy.server => 'Telling the server…',
                      _ when _unreported => 'Tell the server again',
                      _ when _sent => 'Send again',
                      _ => _reset ? 'Reset device' : 'Send details to device',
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
