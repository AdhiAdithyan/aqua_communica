import 'package:flutter/foundation.dart'
    show defaultTargetPlatform, TargetPlatform;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../ble/config_link.dart';
import '../../ble/device_activation.dart';
import '../../core/api_error.dart';
import '../../ble/device_mapping.dart' show DeviceMismatch, MappingException;
import '../../data/given_devices.dart';
import '../../data/providers.dart';
import '../common/widgets.dart';
import 'device_choice.dart';
import 'give_life_screen.dart';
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
///   its mapping and marks it unregistered. A device that was replaced is only
///   cleared: its serial number belongs to the replacement now. Resetting the
///   replacement clears the replaced devices nearby first.
/// - Replace: writes the details of a faulty device to another, blank device,
///   which takes its place under the same serial number, and tells the server
///   which device that is.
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
  RegisteredDevice? _registered;
  CreatedDevice? get _details => _registered?.identity;

  /// Bluetooth name to look for: the device's own (reset), or the one blank
  /// devices of its type show (replace).
  String _name = '';
  // The blank name of the type: a repeater whose own copy is gone shows it.
  String _blankName = '';
  List<NearbyDevice>? _found;
  NearbyDevice? _device;

  /// Reset: set once the device is cleared. From then on only telling the
  /// server is tried again.
  CreatedDevice? _cleared;

  /// Reset: ended as dead or lost, so nothing was cleared.
  bool _deadDone = false;

  /// A customer's or dealer's unit: released on the server before the reset.
  bool _needsRelease = false;

  /// Reset: a Gateway still holds another number after the first reset (its
  /// own copy was cleared, the FR copy was not; A-6). Reset clears this one next.
  CreatedDevice? _leftover;

  /// The serial number of the last device the server was told to reset.
  String? _doneSerial;
  bool _resetDone = false;

  /// Reset: a replaced device was cleared along with the chosen one.
  bool _oldCleared = false;

  /// Replace: a write to the chosen device was started, so it may already
  /// hold the details although it did not confirm.
  bool _sent = false;

  /// The device the write was started on. While it may hold the details, no
  /// other device can take them: see [_pick].
  NearbyDevice? _sentTo;
  GivenDevice? _given;

  /// Replace: the Bluetooth address of the unit that confirmed the new details
  /// (it may differ from the one written to, after a restart; A-5).
  String? _givenAt;

  /// Replace: what happened to the old unit, `cleared` or `released`.
  String? _oldUnit;

  /// Replace: the server knows which device took over.
  bool _replaceDone = false;

  _Busy? _busy;
  String? _error;

  /// Set when the device must be re-issued: the screen offers Give Life.
  bool _needsReissue = false;

  /// The serial number last looked up; re-issue passes it to Give Life.
  String _checkedSerial = '';

  /// The finished work could not be saved in Completed devices.
  String? _saveProblem;

  bool get _reset => widget.action == DeviceAction.reset;
  bool get _done => _resetDone || _replaceDone;

  /// The device is finished, but the server was not told yet.
  bool get _unreported => !_done && (_cleared != null || _given != null);

  /// Reset: the chosen device was replaced, so it is only cleared.
  bool get _clearOnly =>
      _device != null &&
      _registered != null &&
      replacedHere(
        _registered!,
        _device!.address,
        localNewAddress: _localNewAddress,
      );

  /// Whether a replacement is known: the server's record, or on iPhone this
  /// phone's own record (A-25).
  bool get _hasReplacement => defaultTargetPlatform == TargetPlatform.iOS
      ? _localNewAddress != null
      : _registered?.currentAddress != null;

  /// The address this phone recorded for the new unit (iPhone only, A-25).
  String? _localNewAddress;

  Future<String?> _localAddressOf(String serial) async {
    if (defaultTargetPlatform != TargetPlatform.iOS) return null;
    try {
      return await ref.read(replacedHereStoreProvider).get(serial);
    } catch (_) {
      return null;
    }
  }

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
    // A write that may have landed keeps its guard (see [_pick]) until the
    // replacement is finished: the device it went to may hold the old serial.
    if (_replaceDone) {
      _sent = false;
      _sentTo = null;
    }
    _serial.clear();
    _registered = null;
    _cleared = null;
    _leftover = null;
    _doneSerial = null;
    _found = null;
    _device = null;
    _given = null;
    _givenAt = null;
    _oldUnit = null;
    _saveProblem = null;
    _resetDone = _oldCleared = _replaceDone = _deadDone = false;
    _error = null;
  });

  Future<void> _find() async {
    final serial = _serial.text.trim().toUpperCase();
    if (serial.isEmpty) {
      setState(() => _error = 'Enter the serial number.');
      return;
    }
    // Checked before the server is asked, so a typo does not wait for a 404 (A-17).
    if (!ConfigLink.isSerialNumber(serial)) {
      setState(
        () => _error =
            'A serial number has 16 characters: the year and month (YYYYMM), '
            'the type (TX, RP, GW or RX), then 8 digits. Example: '
            '202612GW00000009.',
      );
      return;
    }
    FocusScope.of(context).unfocus();
    _checkedSerial = serial;
    setState(() {
      _needsReissue = false;
      _needsRelease = false;
    });
    await _step(_Busy.find, () async {
      final repo = ref.read(authRepositoryProvider);
      final registered = await repo.deviceDetails(serial);
      if (!registered.configurable) {
        if (mounted) setState(() => _needsReissue = true);
        throw ApiError(
          registered.configureMessage ??
              'This device must be re-issued before it can be changed.',
        );
      }
      // A unit on a customer's or dealer's account is released first (release-device/).
      final releaseFirst =
          _reset &&
          !registered.canReset &&
          registered.assigned &&
          !registered.tankLinked &&
          registered.canRelease;
      _needsRelease = releaseFirst;
      if (_reset && !registered.canReset && !releaseFirst) {
        throw ApiError(
          registered.assigned
              ? 'This device belongs to a customer or dealer. Ask the server admin '
                    'to remove it from that account, then reset it.'
              : 'This device is linked to a tank. Remove it from the tank first.',
        );
      }
      final details = registered.identity;
      if (details == null) {
        throw const MappingException(
          'The server sent no details for this device. Try again later.',
        );
      }
      var name = details.bluetoothName;
      var blank = '';
      final types = await repo.activationTypes();
      final type = types
          .where((t) => t.deviceType == details.deviceType)
          .firstOrNull;
      if (!_reset) {
        if (type == null) {
          throw const MappingException(
            'The server sent no Bluetooth name for this type of device.',
          );
        }
        name = type.bluetoothName;
      } else {
        blank = type?.bluetoothName ?? '';
      }
      if (!mounted) return;
      setState(() {
        _registered = registered;
        _name = name;
        _blankName = blank;
      });
    });
    if (mounted && _details != null) {
      _localNewAddress = await _localAddressOf(_details!.serialNumber);
      if (mounted) await _scan();
    }
    if (mounted && !_reset && _details != null) {
      await _restoreReplacement(_details!.serialNumber);
    }
  }

  Future<void> _scan() => _step(_Busy.scan, () async {
    setState(() {
      _found = null;
      _device = null;
    });
    final link = ref.read(activationLinkProvider);
    final all = [...await link.scan(_name)];
    // A blank unit advertises only the type's name (SILRX, SILGW, ...), which
    // a scan for the numbered name never matches: scan for it too (A-2).
    if (_reset && _blankName.isNotEmpty) {
      final seen = {for (final d in all) d.address};
      for (final d in await link.scan(_blankName)) {
        if (seen.add(d.address)) all.add(d);
      }
    }
    if (!mounted) return;
    setState(() {
      _found = [
        for (final d in all)
          // SILTX0001 must not offer SILTX00012.
          if (!_reset ||
              d.name == _name ||
              (_blankName.isNotEmpty && d.name == _blankName))
            d,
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

  /// Replaced devices nearby that may still hold the same details.
  List<NearbyDevice> get _oldDevices => [
    for (final d in _found ?? const <NearbyDevice>[])
      if (d.name == _name &&
          replacedHere(
            _registered!,
            d.address,
            localNewAddress: _localNewAddress,
          ))
        d,
  ];

  String _oldDeviceNote() => !_hasReplacement
      ? ''
      : _oldDevices.isNotEmpty
      ? ' The old device it replaced is cleared too.'
      : ' The old device it replaced is not nearby. If it still has its '
            'details, cancel, switch it on and scan again: it cannot be found '
            'by its serial number afterwards.';

  /// Clears [device] and checks that it is blank.
  Future<void> _clear(NearbyDevice device, {CreatedDevice? identity}) async {
    final link = ref.read(activationLinkProvider);
    await link.clearIdentity(device, identity: identity);
    // A Gateway keeps its other number after its own copy is cleared (A-6):
    // that is not the number just cleared, so it does not fail the clear.
    CreatedDevice? left;
    try {
      left = await link.readIdentity(device);
    } on DeviceMismatch {
      return;
    }
    if (left != null &&
        (identity == null || left.serialNumber == identity.serialNumber)) {
      throw const MappingException(
        'The device still holds its data. Try again.',
      );
    }
  }

  /// Clears the replaced devices nearby, before their number is unregistered.
  Future<void> _clearOldDevices(String serial) async {
    final link = ref.read(activationLinkProvider);
    for (final old in _oldDevices) {
      try {
        // Blank already, or it holds another number by now: leave it.
        final held = await link.readIdentity(old);
        if (held?.serialNumber != serial) continue;
        await _clear(old);
        _oldCleared = true;
      } on MappingException catch (e) {
        throw MappingException(
          'The old device could not be cleared, so the new one was not reset. '
          '${e.message} To reset only the new one, switch the old one off and '
          'scan again.',
        );
      }
    }
  }

  Future<void> _runReset() async {
    final details = _leftover ?? _details!, device = _device;
    final leftRound = _leftover != null;
    if (_cleared == null) {
      if (device == null) return;
      final serial = details.serialNumber;
      final yes = _clearOnly
          ? await _ask(
              'Clear the old device?',
              'This device was replaced. All data inside it is cleared. '
                  '$serial stays registered for the device that replaced it. '
                  'This cannot be undone.',
              'Clear',
              'Cancel',
            )
          : await _ask(
              'Reset this device?',
              'All data inside $serial is cleared, and the server removes it '
                  'from its site and marks it unregistered. This cannot be '
                  'undone.'
                  '${_needsRelease ? ' It belongs to a customer or dealer: it is released from them first.' : ''}'
                  '${_oldDeviceNote()}',
              'Reset',
              'Cancel',
            );
      if (!yes || !mounted) return;
    }
    await _step(_Busy.device, () async {
      if (_cleared == null) {
        final link = ref.read(activationLinkProvider);
        CreatedDevice? held;
        // A mismatch names no UID or serial: it is cleared with the server's
        // identity for this serial number, as the reply cannot tell it.
        var mismatch = false;
        try {
          held = await link.readIdentity(device!);
        } on DeviceMismatch {
          mismatch = true;
        }
        // A blank unit (the type's name, no number of its own) has nothing to
        // clear, and the server still lists the serial: only the server is told
        // (A-2). Any other unit with the wrong name is refused.
        final blank =
            !mismatch &&
            held == null &&
            !_clearOnly &&
            _blankName.isNotEmpty &&
            device!.name == _blankName;
        // A leftover round has no name to match: the serial check below does it.
        if (!leftRound && device!.name != _name && !mismatch && !blank) {
          throw MappingException(
            'This device has no number. Pick the device that holds serial number '
            '${details.serialNumber}.',
          );
        }
        // Null: an earlier clear arrived although its answer was lost.
        if (held != null && held.serialNumber != details.serialNumber) {
          throw MappingException(
            'This device has serial number ${held.serialNumber}, not '
            '${details.serialNumber}. Nothing was cleared.',
          );
        }
        if (!_clearOnly) await _clearOldDevices(details.serialNumber);
        if (mismatch || held != null) {
          await _clear(device!, identity: details);
        }
        if (_clearOnly) {
          if (mounted) setState(() => _resetDone = true);
          return;
        }
        _cleared = held ?? details;
        // A kept success report of this number must not be sent later: the
        // server would take the number as in use again.
        try {
          await ref
              .read(pendingReportStoreProvider)
              .remove(_cleared!.serialNumber);
        } catch (_) {}
      }
      if (!mounted) return;
      setState(() => _busy = _Busy.server);
      final repo = ref.read(authRepositoryProvider);
      if (_needsRelease) await repo.releaseDevice(_cleared!, cleared: true);
      await repo.resetDevice(_cleared!);
      await _forgetKeptNumber(details.serialNumber);
      try {
        await ref
            .read(givenDeviceStoreProvider)
            .markEnded(details.serialNumber, GivenEnd.reset);
      } catch (_) {
        _saveProblem =
            'The device is reset, but it could not be marked in Completed '
            'devices on this phone.';
      }
      // A-6: a Gateway may still hold its other number. Read the unit again:
      // a left number is offered for a second Reset; a mismatch cannot name it.
      final link = ref.read(activationLinkProvider);
      CreatedDevice? left;
      var leftMismatch = false;
      String? checkProblem;
      try {
        left = await link.readIdentity(device!);
      } on DeviceMismatch {
        leftMismatch = true;
      } catch (_) {
        // The server has already reset it: a failed check must not undo that.
        checkProblem =
            'The device is reset, but it could not be checked again. Check it '
            'before giving it away.';
      }
      if (!mounted) return;
      if (checkProblem != null) {
        setState(() {
          _leftover = null;
          _doneSerial = details.serialNumber;
          _resetDone = true;
          _saveProblem = checkProblem;
        });
        return;
      }
      // A6: "Reset again" only when the check still finds a number held. A
      // blank check after a Gateway Reset (both copies clear) shows as done.
      if (left != null) {
        setState(() {
          _leftover = left;
          _cleared = null;
          _error =
              'The device still holds serial number ${left!.serialNumber}. '
              'Reset again to clear it.';
        });
        return;
      }
      if (leftMismatch) {
        setState(() {
          _cleared = null;
          _error =
              'The device still holds a number after the reset. Reset again, or '
              'tell the support team if that does not help.';
        });
        return;
      }
      setState(() {
        _leftover = null;
        _doneSerial = details.serialNumber;
        _resetDone = true;
      });
    });
  }

  /// The number is dead on the server: an unfinished Give Life kept on this
  /// phone must not write it into a unit again (A-16).
  Future<void> _forgetKeptNumber(String serial) async {
    try {
      final store = ref.read(pendingCreateStoreProvider);
      if ((await store.get())?.serialNumber == serial) await store.remove();
    } catch (_) {}
  }

  /// Reset for a unit that is dead or lost: nothing is cleared, only the
  /// server is told (A-2).
  Future<void> _runDeadOrLost() async {
    final details = _details!;
    final yes = await _ask(
      'Is the device dead or lost?',
      'Use this only when the device cannot be reached any more. '
          '${details.serialNumber} is ended on the server and can never be '
          'used again. This cannot be undone.',
      'Dead or lost',
      'Cancel',
    );
    if (!yes || !mounted) return;
    await _step(_Busy.server, () async {
      final repo = ref.read(authRepositoryProvider);
      if (_needsRelease) {
        await repo.releaseDevice(details, cleared: false, deadOrLost: true);
      }
      await repo.resetDevice(details, deadOrLost: true);
      await _forgetKeptNumber(details.serialNumber);
      try {
        await ref.read(pendingReportStoreProvider).remove(details.serialNumber);
        await ref
            .read(givenDeviceStoreProvider)
            .markEnded(details.serialNumber, GivenEnd.reset);
      } catch (_) {}
      if (mounted) {
        setState(() {
          _deadDone = true;
          _doneSerial = details.serialNumber;
          _resetDone = true;
        });
      }
    });
  }

  /// Asks what happened to the old unit. Null when the user goes back.
  Future<String?> _askOldUnit(String serial) => showDialog<String>(
    context: context,
    builder: (c) => AlertDialog(
      title: const Text('What happened to the old device?'),
      content: Text(
        'The old device may still hold $serial. Two devices must never hold one '
        'number. Choose Cleared only when the old device confirmed the clear. '
        'If it is dead or lost and will not be used again, choose Dead or lost.',
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(c),
          child: const Text('Cancel'),
        ),
        TextButton(
          key: const Key('oldUnitReleased'),
          onPressed: () => Navigator.pop(c, 'released'),
          child: const Text('Dead or lost'),
        ),
        FilledButton(
          key: const Key('oldUnitCleared'),
          onPressed: () => Navigator.pop(c, 'cleared'),
          child: const Text('Cleared'),
        ),
      ],
    ),
  );

  Future<void> _runReplace() async {
    // Before anything is written: the server refuses this replace (409
    // transmitter_needs_new_number).
    if (_given == null && !(_registered?.canReplace ?? true)) {
      setState(
        () => _error =
            'This transmitter has already sent readings, so another unit cannot '
            'take over its number. Set the new transmitter up with Give Life.',
      );
      return;
    }
    // Asked before the new device is written: the server refuses the replace
    // without it (409 old_unit_not_cleared).
    if (_oldUnit == null && (_registered?.unitHoldsNumber ?? false)) {
      final answer = await _askOldUnit(_details!.serialNumber);
      if (answer == null || !mounted) return;
      _oldUnit = answer;
    }
    await _sendReplace();
  }

  Future<void> _sendReplace() => _step(_Busy.device, () async {
    final device = _device!;
    if (_given == null) await _writeReplacement(_details!, device);
    if (!mounted) return;
    setState(() => _busy = _Busy.server);
    await ref
        .read(authRepositoryProvider)
        .deviceReplaced(
          _given!.identity,
          _givenAt ?? device.address,
          oldUnit: _oldUnit,
        );
    final problem = await _saveReplacement(
      _given!,
      _details!.serialNumber,
      _givenAt ?? device.address,
    );
    if (mounted) {
      setState(() {
        _replaceDone = true;
        _saveProblem = problem;
      });
    }
  });

  /// Chooses [d]. After a write that may have landed on another device, only a
  /// device that holds nothing frees the serial: the old one is read first.
  Future<void> _pick(NearbyDevice d) async {
    final sentTo = _sentTo;
    if (_sent && sentTo != null && sentTo.address != d.address) {
      final CreatedDevice? held;
      try {
        held = await ref.read(activationLinkProvider).readIdentity(sentTo);
      } catch (e) {
        if (mounted) setState(() => _error = deviceErrorText(e));
        return;
      }
      if (!mounted) return;
      if (held case final h?) {
        setState(
          () => _error =
              '${sentTo.name} may still hold ${h.serialNumber}. Send again '
              'to it, or reset it first.',
        );
        return;
      }
      _sent = false;
      _sentTo = null;
    }
    setState(() {
      _device = d;
      _error = null;
    });
  }

  Future<void> _writeReplacement(
    CreatedDevice details,
    NearbyDevice device,
  ) async {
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
      _sentTo = device;
    }
    final (confirmed, at) = await writeAndConfirm(link, device, details);
    final given = GivenDevice(confirmed, DateTime.now());
    if (mounted) {
      setState(() {
        _given = given;
        _givenAt = at.address;
      });
    }
    await _keepReplacement(details.serialNumber, at.address, given);
  }

  /// The write landed: keep it on this phone until the server knows (A-11).
  Future<void> _keepReplacement(
    String oldSerial,
    String address,
    GivenDevice given,
  ) async {
    try {
      await ref
          .read(pendingReplaceStoreProvider)
          .put(oldSerial, PendingReplace(address, given, oldUnit: _oldUnit));
    } catch (_) {}
  }

  /// A replacement from an earlier visit: the same new device is used, and
  /// only the server is told (A-11). The device is checked before any send.
  Future<void> _restoreReplacement(String oldSerial) async {
    final PendingReplace? p;
    try {
      p = await ref.read(pendingReplaceStoreProvider).get(oldSerial);
    } catch (_) {
      return;
    }
    if (p == null || !mounted || _given != null) return;
    final device = NearbyDevice(address: p.address, name: _name, rssi: 0);
    setState(() {
      _given = p!.given;
      _givenAt = p.address;
      _oldUnit = p.oldUnit;
      _device = device;
      _sent = true;
      _sentTo = device;
      _error =
          'The new device was given the number on an earlier visit. Tell the '
          'server again.';
    });
  }

  /// Saves the replacement on this phone once the server knows it, so a
  /// failed report never leaves the phone saying the old device was replaced.
  Future<String?> _saveReplacement(
    GivenDevice given,
    String serial,
    String newAddress,
  ) async {
    if (defaultTargetPlatform == TargetPlatform.iOS) {
      try {
        await ref.read(replacedHereStoreProvider).put(serial, newAddress);
        if (mounted) setState(() => _localNewAddress = newAddress);
      } catch (_) {}
    }
    try {
      await ref.read(pendingReplaceStoreProvider).remove(serial);
    } catch (_) {}
    try {
      final store = ref.read(givenDeviceStoreProvider);
      await store.markEnded(serial, GivenEnd.replaced);
      await store.add(given);
      return null;
    } catch (_) {
      return 'The device is ready, but its details could not be saved on this '
          'phone. Print the label or write them down now.';
    }
  }

  Future<void> _confirmLeave() async {
    if (_busy != null) return;
    final stay = await _ask(
      'Leave without telling the server?',
      _reset
          ? 'The device is cleared, but the server still has '
                '${_details!.serialNumber} as registered. If you leave, this '
                'app cannot finish the reset.'
          : 'The new device is ready, but the server does not know that it '
                'replaced the old one. If you leave, resetting the old device '
                'would unregister ${_details!.serialNumber}.',
      'Stay',
      'Leave',
    );
    if (!stay && mounted) Navigator.pop(context);
  }

  /// After a replacement both devices show the same name.
  String _role(NearbyDevice d) {
    // A blank unit has no number, so it is neither the old nor the new device (A-2).
    if (!_reset || !_hasReplacement || d.name != _name) {
      return '';
    }
    return replacedHere(
          _registered!,
          d.address,
          localNewAddress: _localNewAddress,
        )
        ? ' · Old device'
        : ' · In use';
  }

  List<Widget> _nearby() {
    final found = _found;
    final locked = _working || _unreported || _done;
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
            title: '${d.name} · ${signalText(d.rssi)}${_role(d)}',
            subtitle: '${d.address} · ${d.rssi} dBm',
            selected: d == _device,
            onTap: locked ? null : () => _pick(d),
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
        appBar: AppBar(
          title: Text(
            widget.action.title,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
          ),
        ),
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
                  if (_busy == null && !_unreported && !_done)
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
                    _deadDone
                        ? '${_doneSerial ?? ''} is unregistered. The device '
                              'itself was not cleared: do not use it again.'
                        : _clearOnly
                        ? 'The old device is cleared. ${details!.serialNumber} '
                              'stays registered for the device that replaced '
                              'it.'
                        : '${_doneSerial ?? details!.serialNumber} is cleared and '
                              'unregistered.'
                              '${_oldCleared ? ' The old device is cleared '
                                        'too.' : ''}',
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
                if (_saveProblem != null) ...[
                  const SizedBox(height: 16),
                  NoteBox(
                    _saveProblem!,
                    icon: Icons.error_outline,
                    tone: Tone.error,
                  ),
                ],
                if (_error != null) ...[
                  const SizedBox(height: 16),
                  NoteBox(_error!, icon: Icons.error_outline, tone: Tone.error),
                ],
                if (_needsReissue) ...[
                  const SizedBox(height: 12),
                  OutlinedButton.icon(
                    icon: const Icon(Icons.refresh),
                    label: const Text('Re-issue in Give Life'),
                    onPressed: () => Navigator.of(context).push(
                      MaterialPageRoute<void>(
                        builder: (_) =>
                            GiveLifeScreen(previousSerial: _checkedSerial),
                      ),
                    ),
                  ),
                ],
                if (_reset &&
                    details != null &&
                    !_clearOnly &&
                    !_done &&
                    !_unreported &&
                    _busy == null) ...[
                  const SizedBox(height: 12),
                  TextButton(
                    key: const Key('deadOrLost'),
                    onPressed: _runDeadOrLost,
                    child: const Text('The device is dead or lost'),
                  ),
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
                      _ when !_reset => 'Send details to device',
                      _ => _clearOnly ? 'Clear old device' : 'Reset device',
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
