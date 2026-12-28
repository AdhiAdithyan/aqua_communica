import 'package:flutter/foundation.dart' show defaultTargetPlatform, TargetPlatform;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../ble/device_activation.dart';
import '../../ble/device_mapping.dart' show DeviceMismatch, MappingException;
import '../../core/api_error.dart';
import '../../data/given_devices.dart';
import '../../data/providers.dart';
import '../common/widgets.dart';
import 'device_choice.dart';
import 'print_label.dart';

/// Production: gives a device its identity. Choose the type, choose the device
/// found over Bluetooth, then the app reads the device. A blank one gets a new
/// serial number from the server. One that holds details already shows them,
/// and gets new ones only after the user confirms.
class GiveLifeScreen extends ConsumerStatefulWidget {
  const GiveLifeScreen({super.key, this.previousSerial});

  /// Re-issue of a device that cannot be read over Bluetooth: its serial number.
  final String? previousSerial;

  @override
  ConsumerState<GiveLifeScreen> createState() => _GiveLifeScreenState();
}

enum _Busy { types, scan, read, create, write }

class _GiveLifeScreenState extends ConsumerState<GiveLifeScreen> {
  List<ActivationType> _types = const [];

  /// A number made on an earlier visit and not yet written (A-13).
  CreatedDevice? _pendingCreate;
  ActivationType? _type;

  /// Null until a scan has finished.
  List<NearbyDevice>? _found;
  NearbyDevice? _device;

  /// What the chosen device already holds, shown before it is changed.
  CreatedDevice? _previous;

  /// The chosen device was replaced: its number belongs to another device now,
  /// so changing its details would delete the number of that one.
  bool _replaced = false;

  /// Set once the server has used up a number: from then on only writing is
  /// tried again, never creating.
  CreatedDevice? _created;

  /// The serial of the old device this screen re-issues (from Device Service).
  /// Sent only until a device is given: "Next device" starts from nothing (A-1).
  String? _oldSerial;

  /// A create got no clear answer (no connection, timeout, server fault or an
  /// unreadable reply): the server may already have used up a number. The
  /// create is not sent again on this screen; only a definite refusal (4xx)
  /// leaves creating open.
  bool _createUncertain = false;
  int _scanCount = 0;

  /// Set once the device has confirmed.
  GivenDevice? _given;
  _Busy? _busy;
  String? _error;

  /// Shown after a recreate that moved owner and tanks to the new device.
  String? _notice;

  /// The device has its details but the server has not got the success report.
  bool _reportPending = false;

  bool get _unsent => _created != null && _given == null;
  bool get _working => switch (_busy) {
    _Busy.read || _Busy.create || _Busy.write => true,
    _ => false,
  };
  bool get _locked => _created != null || _working;

  /// Whether a failed create may have used up a number on the server.
  static bool _outcomeUnknown(Object e) {
    if (e is! ApiError) return true;
    if (e.offline) return true;
    final s = e.status;
    if (s == null) return true;
    if (s == 408 || s == 429) return true;
    return s >= 500;
  }

  @override
  void initState() {
    super.initState();
    _oldSerial = widget.previousSerial;
    _loadTypes().then((_) => _restoreCreate());
    _resendPending();
  }

  /// Loads the number kept on this phone, so the next write uses it (A-13).
  Future<void> _restoreCreate() async {
    final CreatedDevice? loaded;
    try {
      loaded = await ref.read(pendingCreateStoreProvider).get();
    } catch (_) {
      return;
    }
    if (loaded == null || !mounted || _created != null) return;
    final c = loaded;
    final type = _types.where((t) => t.deviceType == c.deviceType).firstOrNull;
    if (type == null) return;
    setState(() {
      _pendingCreate = c;
      _type = type;
      _notice =
          'Serial number ${c.serialNumber} was made on an earlier visit and is '
          'not on a device yet. Scan again, pick the device and tap Give life: '
          'the number is written, not replaced.';
    });
  }

  Future<void> _keepCreate(CreatedDevice c) async {
    try {
      await ref.read(pendingCreateStoreProvider).put(c);
    } catch (_) {}
  }

  Future<void> _forgetCreate() async {
    try {
      await ref.read(pendingCreateStoreProvider).remove();
    } catch (_) {}
  }

  Future<void> _loadTypes() async {
    setState(() {
      _busy = _Busy.types;
      _error = null;
    });
    try {
      final types = await ref.read(authRepositoryProvider).activationTypes();
      if (mounted) setState(() => _types = types);
    } catch (e) {
      if (mounted) setState(() => _error = deviceErrorText(e));
    } finally {
      if (mounted) setState(() => _busy = null);
    }
  }

  /// The identity the device holds. A mismatch is refused here with the
  /// Reset Device instruction: Give Life cannot clear it.
  Future<CreatedDevice?> _readOrMismatch(
    ActivationLink link,
    NearbyDevice device,
  ) async {
    try {
      return await link.readIdentity(device);
    } on DeviceMismatch {
      // A-7: a Gateway can hold two numbers; Reset clears one of them.
      throw const MappingException(
        'The device holds two different numbers. Reset clears one of them. If '
        'the second remains, Reset again. Tell the support team if that does '
        'not help.',
      );
    }
  }

  Future<void> _scan(ActivationType type) async {
    // Each scan has a number: a result of an earlier scan (the same type
    // chosen again meanwhile) must not overwrite the newer one.
    final scan = ++_scanCount;
    setState(() {
      _type = type;
      _found = null;
      _device = null;
      _previous = null;
      _replaced = false;
      _created = null;
      _given = null;
      _busy = _Busy.scan;
      _error = null;
    });
    List<NearbyDevice>? found;
    String? error;
    try {
      found = await ref.read(activationLinkProvider).scan(type.bluetoothName);
      found = [...found]..sort((a, b) => b.rssi.compareTo(a.rssi));
    } catch (e) {
      error = deviceErrorText(e);
    }
    // Another type was chosen meanwhile, or a newer scan started: that one
    // reports.
    if (!mounted || _type != type || scan != _scanCount) return;
    setState(() {
      _found = found;
      _error = error;
      _busy = null;
    });
  }

  Future<void> _create() async {
    final type = _type, device = _device;
    if (_busy != null || type == null || device == null) return;
    if (_createUncertain) return;
    final pending = _pendingCreate;
    if (_created == null && pending != null) {
      if (pending.deviceType != type.deviceType) {
        setState(
          () => _error =
              'Serial number ${pending.serialNumber} from an earlier visit is '
              'not on a device yet. Give it life first, with its own type.',
        );
        return;
      }
      setState(() {
        _created = pending;
        _pendingCreate = null;
      });
    }
    final link = ref.read(activationLinkProvider);
    if (_previous != null && _created == null && !await _confirmChange()) {
      return;
    }
    if (!mounted) return;
    setState(() {
      _busy = _created == null ? _Busy.read : _Busy.write;
      _error = null;
      _notice = null;
    });
    try {
      // A device holding a reset number is cleared, then gets a new number (A-14).
      var resetHeld = false;
      if (_created == null) {
        final held = await _readOrMismatch(link, device);
        if (!mounted) return;
        // Not the details the user has seen and confirmed: show them first.
        final seen = _previous;
        // A blank device after an earlier clear (the create then failed): keep
        // the details read before it, so the server still deletes that number.
        setState(() => _previous = held ?? seen);
        if (held != null) {
          final (replaced, refusal, reset) = await _heldState(held, device);
          if (!mounted) return;
          setState(() => _replaced = replaced);
          if (!replaced && refusal != null) {
            // The server would refuse the new number: clear nothing.
            setState(() => _error = refusal);
            return;
          }
          resetHeld = reset;
          if (reset) {
            setState(
              () => _notice =
                  'This number was reset. Give the device a new number with '
                  'Give Life.',
            );
          }
          if (!reset && (replaced || seen == null || !held.matches(seen))) {
            if (!replaced && seen != null && mounted) {
              setState(
                () => _notice =
                    'The device holds different details than the ones you '
                    'confirmed (serial ${held.serialNumber}). Check them below, '
                    'then confirm again.',
              );
            }
            return;
          }
        }
        setState(() => _busy = _Busy.create);
      }
      // Change details: a device that holds details refuses a new set, so it
      // is cleared first; only then is the new number asked from the server.
      var cleared = false;
      if (_created == null && (_previous != null || resetHeld)) {
        await link.clearIdentity(device);
        if (!mounted) return;
        cleared = true;
      }
      final CreatedDevice created;
      if (_created != null) {
        created = _created!;
      } else {
        try {
          created = await ref
              .read(authRepositoryProvider)
              .createDevice(
                type.deviceType,
                previous: _previous,
                previousSerial: _previous == null ? _oldSerial : null,
              );
          // Kept before the write: a closed app leaves the number for next time.
          await _keepCreate(created);
        } catch (e) {
          if (_outcomeUnknown(e)) {
            // Never send this create again from this screen: a second call
            // would make a second number.
            if (mounted) setState(() => _createUncertain = true);
          } else if (cleared && _previous != null && mounted) {
            // Refused: no number was made, but the device is already blank
            // while the server still lists its old serial. Try again is safe.
            setState(
              () => _notice =
                  'The device was cleared, but no new number was made. Its old '
                  'serial is still registered. Change details again to retry.',
            );
          }
          rethrow;
        }
      }
      if (!mounted) return;
      setState(() {
        _created = created;
        _busy = _Busy.write;
      });
      final GivenDevice given;
      try {
        given = GivenDevice(
          await writeAndReadBack(link, device, created),
          DateTime.now(),
          previous: _previous,
        );
      } catch (e) {
        // The device confirmed the write: it holds this number. Never report
        // it unused; the next try writes it again.
        final removed =
            e is! WrittenNotVerified &&
            await _removeUnusedNumber(link, device, created);
        if (removed) await _forgetCreate();
        if (removed && mounted) {
          // A re-issue (replaces set) keeps the old device: the server has not
          // moved its owner and tanks yet, so the next try must hand over again.
          final handOver = created.replaces != null;
          setState(() {
            _created = null;
            if (!handOver) _previous = null;
            _notice = handOver
                ? 'Serial ${created.serialNumber} was not used and is removed '
                      'from the server. Give Life again moves the owner and '
                      'tanks to a new number.'
                : 'Serial ${created.serialNumber} was not used and is removed '
                      'from the server. Give Life again creates a new number.';
          });
        }
        rethrow;
      }
      // The device has its number now: nothing is left to write (A-13).
      await _forgetCreate();
      // A failed save must not offer to send it again.
      String? problem;
      try {
        final store = ref.read(givenDeviceStoreProvider);
        if (given.previous case final old?) {
          await store.markEnded(old.serialNumber, GivenEnd.reset);
        }
        await store.add(given);
      } catch (_) {
        problem =
            'The device is ready, but its details could not be saved on this '
            'phone. Print the label or write them down now.';
      }
      if (mounted) {
        setState(() {
          _given = given;
          _error = problem;
          // The old device is re-issued: its serial is not sent again (A-1).
          _oldSerial = null;
        });
      }
      // The move notice waits for the report: the server moves owner and tanks
      // only when it accepts the report.
      if (mounted) await _sendReport();
    } catch (e) {
      if (!mounted) return;
      setState(
        () => _error = _createUncertain
            ? 'The server may already have made a number for this device, so '
                  'this screen will not create another. Check the unused numbers '
                  'with the server admin before starting again.'
            : deviceErrorText(e),
      );
    } finally {
      if (mounted) setState(() => _busy = null);
    }
  }

  /// Keeps an unsent report on this phone; it is sent the next time this
  /// screen opens. A storage failure changes nothing on screen.
  Future<void> _keepPending(String serial, String deviceType) async {
    try {
      await ref
          .read(pendingReportStoreProvider)
          .add(PendingReport(serial, deviceType, DateTime.now()));
    } catch (_) {}
  }

  Future<void> _forgetPending(String serial) async {
    try {
      await ref.read(pendingReportStoreProvider).remove(serial);
    } catch (_) {}
  }

  /// Sends the reports kept on this phone. One that still fails stays.
  Future<void> _resendPending() async {
    final email = ref.read(currentUserProvider)?.email;
    if (email == null) return;
    final List<PendingReport> list;
    try {
      list = await ref.read(pendingReportStoreProvider).all();
    } catch (_) {
      return;
    }
    for (final p in list) {
      if (!mounted) return;
      try {
        await ref
            .read(authRepositoryProvider)
            .reportRegistration(
              serialNumber: p.serial,
              deviceType: p.deviceType,
              success: true,
              email: email,
            );
        await _forgetPending(p.serial);
      } catch (_) {}
    }
  }

  /// Sends the success report for the device on the screen. A lost answer
  /// leaves it pending: the button sends it again.
  Future<void> _sendReport() async {
    final given = _given, type = _type;
    final email = ref.read(currentUserProvider)?.email;
    if (given == null || type == null) return;
    if (email == null) {
      // No signed-in email: the report cannot be sent now, so it stays pending
      // on this phone and the button offers it again.
      _keepPending(given.identity.serialNumber, type.deviceType);
      if (mounted) {
        setState(() {
          _reportPending = true;
          _error =
              'The device is ready, but the report could not be sent: no '
              'signed-in email. Send it again below.';
        });
      }
      return;
    }
    // Kept on the phone before the send: a closed app or a lost answer leaves
    // the report for the next visit (A-12).
    await _keepPending(given.identity.serialNumber, type.deviceType);
    try {
      final reply = await ref
          .read(authRepositoryProvider)
          .reportRegistration(
            serialNumber: given.identity.serialNumber,
            deviceType: type.deviceType,
            success: true,
            email: email,
          );
      await _forgetPending(given.identity.serialNumber);
      // A repeat: the first answer moved owner and tanks but was lost, and the
      // server does not repeat `replaces`. The number is then in [_created].
      final old = reply.replaces ?? (reply.repeat ? _created?.replaces : null);
      if (mounted) {
        setState(() {
          _reportPending = false;
          if (reply.reset) {
            // A-10: the report is dropped, not kept for another try.
            _notice =
                'Serial ${given.identity.serialNumber} was reset on the server, '
                'so the report is not needed. It is dropped from this phone.';
          } else if (old != null) {
            _notice =
                'Serial $old was replaced by ${given.identity.serialNumber}. '
                'Owner and tanks moved to the new device.';
          }
        });
      }
    } catch (_) {
      _keepPending(given.identity.serialNumber, type.deviceType);
      if (mounted) {
        setState(() {
          _reportPending = true;
          _error =
              'The device is ready, but the server did not get the report. '
              'Send it again below.';
        });
      }
    }
  }

  /// After a failed write: when the device holds nothing, the number was never
  /// used. Reports fail so the server removes it. Returns true when removed.
  Future<bool> _removeUnusedNumber(
    ActivationLink link,
    NearbyDevice device,
    CreatedDevice created,
  ) async {
    final email = ref.read(currentUserProvider)?.email;
    if (email == null) return false;
    try {
      if (await link.readIdentity(device) != null) return false;
      await ref
          .read(authRepositoryProvider)
          .reportRegistration(
            serialNumber: created.serialNumber,
            deviceType: created.deviceType,
            success: false,
            email: email,
          );
      return true;
    } catch (_) {
      return false;
    }
  }

  /// Asks the server about the number [held] by [device]: whether another
  /// device took it over, and whether the server allows a new number for it.
  /// Fails when the server cannot say: then nothing is changed.
  Future<(bool replaced, String? refusal, bool reset)> _heldState(
    CreatedDevice held,
    NearbyDevice device,
  ) async {
    try {
      final registered = await ref
          .read(authRepositoryProvider)
          .deviceDetails(held.serialNumber);
      return (
        replacedHere(
          registered,
          device.address,
          localNewAddress: await _localAddressOf(held.serialNumber),
        ),
        registered.recreateRefusal,
        false,
      );
    } on ApiError catch (e) {
      // A reset number is dead: the device is cleared and gets a new number.
      if (e.code == 'device_reset') return (false, null, true);
      // Any other 404 means not registered: no other device uses the number.
      if (e.status == 404) return (false, null, false);
      rethrow;
    }
  }

  /// The address this phone recorded for the new unit (iPhone only, A-25).
  Future<String?> _localAddressOf(String serial) async {
    if (defaultTargetPlatform != TargetPlatform.iOS) return null;
    try {
      return await ref.read(replacedHereStoreProvider).get(serial);
    } catch (_) {
      return null;
    }
  }

  Future<bool> _confirmChange() async =>
      await showDialog<bool>(
        context: context,
        builder: (c) => AlertDialog(
          title: const Text('Reset the current details?'),
          content: Text(
            'Serial number ${_previous!.serialNumber} is deleted from the '
            'server and the device gets a new one. This cannot be undone. '
            'If the device still has an old factory record, it refuses the new '
            'number, and the old serial is lost. Check the device first.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(c, false),
              child: const Text('Keep'),
            ),
            FilledButton(
              key: const Key('confirmChange'),
              onPressed: () => Navigator.pop(c, true),
              child: const Text('Reset and create new'),
            ),
          ],
        ),
      ) ??
      false;

  Future<void> _confirmLeave() async {
    if (_busy != null) return;
    final leave = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Leave without sending?'),
        content: Text(
          _reportPending
              ? 'The device is ready, but its success report is not sent. It is kept on '
                    'this phone and sent the next time you open Give Life. Until then the '
                    'server does not move the customer and tanks to this device.'
              : 'Serial number ${_created!.serialNumber} is created, but the '
                    'device has not confirmed it. If you leave, this app cannot send it any more.',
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
    return PopScope(
      canPop: !_working && !_unsent && !_reportPending,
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
                    DeviceChoice(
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
                        _previous = null;
                        _replaced = false;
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
                  for (final d in found ?? const <NearbyDevice>[])
                    if (!_locked || d == _device)
                      DeviceChoice(
                        key: Key('device-${d.address}'),
                        title: '${d.name} · ${signalText(d.rssi)}',
                        subtitle: '${d.address} · ${d.rssi} dBm',
                        selected: d == _device,
                        onTap: _locked
                            ? null
                            : () => setState(() {
                                _device = d;
                                _previous = null;
                                _replaced = false;
                                _error = null;
                              }),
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
                if ((_previous, created) case (final held?, null)) ...[
                  const SectionHeader('3. Details on the device'),
                  if (_replaced)
                    NoteBox(
                      'This device was replaced. Serial number '
                      '${held.serialNumber} belongs to another device now, so '
                      'the details cannot be changed here. Clear this device '
                      'with Reset Device first, then give it life.',
                      icon: Icons.block,
                      tone: Tone.error,
                    )
                  else
                    const NoteBox(
                      'This device already has details. Check them. Change '
                      'them only if the device must get a new serial number.',
                      icon: Icons.info_outline,
                      tone: Tone.warning,
                    ),
                  const SizedBox(height: 8),
                  AquaCard(child: IdentityDetails(held)),
                ],
                if (created != null) ...[
                  const SectionHeader('3. New device'),
                  _details(created),
                ],
                if (_error != null) ...[
                  const SizedBox(height: 16),
                  NoteBox(_error!, icon: Icons.error_outline, tone: Tone.error),
                ],
                if (_notice != null) ...[
                  const SizedBox(height: 16),
                  NoteBox(
                    _notice!,
                    icon: Icons.info_outline,
                    tone: Tone.warning,
                  ),
                ],
                if (_given case final given?) ...[
                  const SizedBox(height: 16),
                  PrintLabel(given, key: ValueKey(given.identity.serialNumber)),
                ],
                const SizedBox(height: 16),
                if (_types.isEmpty && _busy == null)
                  OutlinedButton(
                    onPressed: _loadTypes,
                    child: const Text('Try again'),
                  )
                else if (_reportPending)
                  FilledButton(
                    key: const Key('sendReport'),
                    onPressed: _busy != null ? null : _sendReport,
                    child: const Text('Send report again'),
                  )
                else if (_given != null)
                  FilledButton(
                    onPressed: () => _scan(type!),
                    child: const Text('Next device'),
                  )
                else if (type != null)
                  FilledButton(
                    key: const Key('createDevice'),
                    onPressed:
                        _device == null ||
                            _busy != null ||
                            _replaced ||
                            _createUncertain
                        ? null
                        : _create,
                    child: Text(switch (_busy) {
                      _Busy.read => 'Reading the device…',
                      _Busy.create => 'Creating…',
                      _Busy.write => 'Sending to the device…',
                      _ when _createUncertain => 'Create not allowed',
                      _ when _unsent => 'Send again',
                      _ when _previous != null => 'Change details',
                      _ => 'Create new device',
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
