import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter_blue_plus/flutter_blue_plus.dart';

import '../core/config.dart';
import 'config_frames.dart';
import 'device_activation.dart';
import 'device_mapping.dart' show DeviceMismatch, MappingException;
import 'rx_link.dart' show firstWithin;

/// Smallest MTU that carries the configured reply (about 159 bytes + 3 ATT).
const configReplyMtu = 162;

/// Stops with a message when the agreed packet size [mtu] would cut the reply.
void checkReplyMtu(int mtu) {
  if (mtu < configReplyMtu) {
    throw const MappingException(
      'The phone and the device agreed a packet size too small for the '
      'answer. Stand closer and try again.',
    );
  }
}

/// The Bluetooth wire under [ConfigLink]: one connection to one device, text
/// frames out, whole reply frames in. Tests use a fake one.
abstract class ConfigPort {
  /// Connects to the device at [address] and finds the configuration service.
  Future<void> connect(String address);

  /// Writes one whole frame (ASCII).
  Future<void> send(String frame);

  /// One whole reply per element, as text.
  Stream<String> get replies;

  /// Closes the connection. Best effort.
  Future<void> disconnect();
}

/// The production configuration link (AQUA COMMUNICA, 17-12-2026). The app
/// sends the identity the server gave out; the device stores it or says why
/// not. The UID encryption is done by the server (`enc_uid`).
class ConfigLink implements ActivationLink {
  ConfigLink({
    ConfigPort Function()? newPort,
    this.scanTime = const Duration(seconds: 8),
    this.replyTimeout,
    this.settle = const Duration(seconds: 2),
  }) : _newPort = newPort ?? BluePort.new;

  final ConfigPort Function() _newPort;
  final Duration scanTime;

  /// Overrides the reply time of every device type (tests). Null: the document's
  /// 3 s for TX and Receiver, 6 s for Repeater and Gateway.
  final Duration? replyTimeout;

  /// Pause after `saved` and after `cleared`: the device restarts and shows its
  /// new name, or its cleared state.
  final Duration settle;

  /// Bluetooth addresses whose last set got no clear answer (A-23).
  final _maybeSaved = <String>{};

  /// A-12: the set time of the first try for each serial number, kept until
  /// that set is saved. A retry sends the same time: a Gateway whose second
  /// chip failed only repairs itself with the same time.
  final _setTimes = <String, int>{};

  /// Wait before the one more try after a `busy` reply.
  static const busyWait = Duration(seconds: 1);

  @override
  bool get available => true;

  @override
  bool get simulated => false;

  // ---- scan ---------------------------------------------------------------

  /// Devices whose name starts with [bluetoothName]: blank ones show the type's
  /// name, configured ones their own numbered name.
  @override
  Future<List<NearbyDevice>> scan(String bluetoothName) async {
    if (await FlutterBluePlus.adapterState.first != BluetoothAdapterState.on) {
      throw const MappingException('Turn Bluetooth on, then scan again.');
    }
    final seen = <String, NearbyDevice>{};
    // A-14: a Receiver 1.2.0 advertises AQRX-<uid>. It has no set-up service,
    // so it is refused after the scan, not taken as a device.
    var oldReceiver = false;
    final sub = FlutterBluePlus.onScanResults.listen((list) {
      for (final r in list) {
        final adv = r.advertisementData.advName;
        final name = adv.isNotEmpty ? adv : r.device.platformName;
        if (bluetoothName == 'SILRX' && name.startsWith('AQRX-')) {
          oldReceiver = true;
          continue;
        }
        if (!bleNameMatches(name, bluetoothName)) continue;
        final address = r.device.remoteId.str;
        final old = seen[address];
        if (old == null || r.rssi > old.rssi) {
          seen[address] = NearbyDevice(
            address: address,
            name: name,
            rssi: r.rssi,
          );
        }
      }
    });
    try {
      await FlutterBluePlus.startScan(timeout: scanTime);
      try {
        await firstWithin(
          FlutterBluePlus.isScanning.where((s) => !s),
          scanTime + const Duration(seconds: 5),
        );
      } on TimeoutException {
        // The end of the scan was not reported: stop it, keep what was seen.
        try {
          await FlutterBluePlus.stopScan();
        } catch (_) {}
      }
    } on MappingException {
      rethrow;
    } catch (_) {
      throw const MappingException('The Bluetooth scan failed. Try again.');
    } finally {
      await sub.cancel();
    }
    // Only when nothing else was found: an old Receiver nearby must not stop
    // the set-up of a good one (A-15).
    if (oldReceiver && seen.isEmpty) {
      throw const MappingException(
        'This Receiver has old firmware. Update it first.',
      );
    }
    return seen.values.toList();
  }

  // ---- ActivationLink -----------------------------------------------------

  @override
  Future<CreatedDevice?> readIdentity(NearbyDevice device) =>
      _with(device, (p) async {
        final r = await _exchange(p, device, configCheckFrame, 0);
        return switch (r.status) {
          'not_configured' => null,
          'configured' => _identityOf(r),
          'mismatch' => throw const DeviceMismatch(),
          // A2: on a check, $0,store_failed# means the stored record cannot be read.
          'store_failed' => throw const MappingException(
            'The record of this device cannot be read. Stop here and contact '
            'support. Do not configure it.',
          ),
          'format_error' => throw const MappingException(
            'The device did not understand the check. Likely cause: its '
            'firmware does not match this app. Tell the support team.',
          ),
          _ => throw _unexpected(r),
        };
      });

  /// Writes [identity] (`$1`). Sending the same identity again is safe: when
  /// the device already holds exactly it, that counts as saved.
  @override
  Future<void> writeIdentity(
    NearbyDevice device,
    CreatedDevice identity,
  ) async {
    // A-12: a retry reuses the set time of the first try for this serial.
    final now = DateTime.now().toUtc().millisecondsSinceEpoch ~/ 1000;
    final firstTime = _setTimes[identity.serialNumber];
    final setTime = firstTime ?? now;
    final frame = _setFrame(identity, setTime);
    _setTimes[identity.serialNumber] = setTime;
    // A set that got no clear answer may have been saved. The next try reads
    // the unit first, and does not send the set again if it holds it (A-23).
    final unsure = _maybeSaved.contains(device.address);
    await _with(
      device,
      linkFailed:
          'The link to the device failed. The details may already be saved: '
          'check the device before sending again.',
      (p) async {
        if (unsure) {
          CreatedDevice? now;
          try {
            now = await _held(p, device);
          } on DeviceMismatch {
            // Only one chip of a Gateway stored the first try (power cut):
            // the same set with the same time repairs it (A-12).
            if (firstTime == null) rethrow;
          }
          if (now != null) {
            if (!now.matches(identity)) {
              throw const MappingException(
                'This device already has details. Clear it or use Reset Device.',
              );
            }
            _maybeSaved.remove(device.address);
            return;
          }
        }
        _maybeSaved.add(device.address);
        var r = await _exchange(p, device, frame, 1);
        if (r.status == 'store_failed') {
          // A-12: store_failed, then mismatch to a check: the Gateway's second
          // chip failed. Send the same set again, with the same set time, once.
          final check = await _exchange(p, device, configCheckFrame, 0);
          if (check.status == 'mismatch') {
            r = await _exchange(p, device, frame, 1);
            if (r.status == 'store_failed') {
              throw const MappingException(
                'The device could not store the details again. Use Reset '
                'Device, then send again.',
              );
            }
          }
        }
        switch (r.status) {
          case 'saved':
            if (r.fields.length < 2 ||
                r.fields[0] != identity.uid ||
                r.fields[1] != identity.serialNumber) {
              throw const MappingException(
                'The device confirmed a different number. Nothing is trusted: '
                'check the device before using it.',
              );
            }
          case 'already_configured':
            final held = await _held(p, device);
            // The check said blank, the set says configured: a factory record
            // that clearing does not remove. Sending again only loops.
            // A4: the check reads blank, so Reset Device has nothing it can clear
            // here (its clear is gated on the same check). Stop and report.
            if (held == null) {
              throw const MappingException(
                'The device holds a record the check cannot read. Do not send '
                'the details again. Tell the support team.',
              );
            }
            if (!held.matches(identity)) {
              throw const MappingException(
                'This device already has details. Clear it or use Reset Device.',
              );
            }
          case 'checksum_error':
            throw const MappingException(
              'The device did not accept the details. Send again.',
            );
          case 'format_error':
            throw const MappingException(
              'The device rejected the details. Possible causes: the serial or '
              'Bluetooth name does not belong to the type, the licence range is '
              'reversed, or the proof is wrong. Check the server details; do not '
              'send them unchanged.',
            );
          case 'store_failed':
            // A2: an unreadable record refuses every set with store_failed. A
            // check tells the two apart: it stops with the support text
            // (throws inside _held), a blank record may be sent again, and a
            // readable record that already matches counts as saved.
            final held = await _held(p, device);
            if (held == null) {
              throw const MappingException(
                'The device could not store the details. Send again.',
              );
            }
            if (!held.matches(identity)) {
              throw const MappingException(
                'This device already has details. Clear it or use Reset Device.',
              );
            }
          default:
            throw _unexpected(r);
        }
      },
    );
    _maybeSaved.remove(device.address);
    _setTimes.remove(identity.serialNumber);
    // The device restarts now and shows its new name.
    if (settle > Duration.zero) await Future<void>.delayed(settle);
  }

  /// Clears the device (`$2`). Nothing to clear: returns at once.
  /// After `cleared` the Gateway restarts about 1 s later, so this waits
  /// [settle] before it returns; otherwise the next connect fails with
  /// "Could not reach". No wait when nothing was cleared (no restart).
  @override
  Future<void> clearIdentity(
    NearbyDevice device, {
    CreatedDevice? identity,
  }) async {
    final restarted = await _with(device, (p) async {
      final r = await _exchange(p, device, configCheckFrame, 0);
      final CreatedDevice id;
      switch (r.status) {
        case 'not_configured':
          return false;
        case 'configured':
          id = _identityOf(r);
        // A10: only the Gateway and the repeater FR#2 send `mismatch`; the
        // transmitter and the Receiver never do, so this branch is not used for them.
        case 'mismatch':
          // The reply names no UID or serial: the server's identity is used.
          if (identity == null) throw const DeviceMismatch();
          id = identity;
        case 'store_failed':
          // A2: the record cannot be read; a clear cannot be trusted either.
          throw const MappingException(
            'The record of this device cannot be read. Stop here and contact '
            'support. Do not configure it.',
          );
        default:
          throw _unexpected(r);
      }
      final wasMismatch = r.status == 'mismatch';
      final r2 = await _exchange(
        p,
        device,
        configClearFrame(uid: id.uid, serial: id.serialNumber),
        2,
      );
      switch (r2.status) {
        case 'cleared':
          if (r2.fields.length < 2 ||
              r2.fields[0] != id.uid ||
              r2.fields[1] != id.serialNumber) {
            throw const MappingException(
              'The device confirmed clearing a different number.',
            );
          }
          return true;
        case 'not_configured':
          // It was configured at the check, so an earlier clear went
          // through and its `cleared` reply was lost: the device restarts
          // as after a clear, so the settle wait is needed.
          return true;
        case 'wrong_device':
          // After a mismatch the two copies hold different numbers: the server's
          // number is not the one a clear can reach.
          if (wasMismatch) throw const DeviceMismatch();
          throw const MappingException(
            'The device does not hold the number that was asked to clear.',
          );
        case 'format_error':
          // Sending the same frame again gives the same answer: no retry.
          throw const MappingException(
            'The device rejected the clear. Possible cause: the UID or serial '
            'does not match what the device holds. Check the UID and serial.',
          );
        case 'store_failed':
          throw const MappingException(
            'Could not clear, try again. Nothing was cleared.',
          );
        case 'checksum_error':
          throw const MappingException(
            'The device did not accept the clear. Send again.',
          );
        default:
          throw _unexpected(r2);
      }
    });
    if (restarted && settle > Duration.zero) {
      await Future<void>.delayed(settle);
    }
  }

  // ---- session ------------------------------------------------------------

  /// Connects to [device], runs [body], always disconnects.
  Future<T> _with<T>(
    NearbyDevice device,
    Future<T> Function(ConfigPort p) body, {
    String linkFailed = 'The link to the device failed. Send again.',
  }) async {
    final p = _newPort();
    try {
      await _connect(p, device);
      return await body(p);
    } on MappingException {
      rethrow;
    } catch (_) {
      throw MappingException(linkFailed);
    } finally {
      try {
        await p.disconnect();
      } catch (_) {}
    }
  }

  /// Twice, as the other Bluetooth links of the app do.
  Future<void> _connect(ConfigPort p, NearbyDevice device) async {
    for (var i = 0; ; i++) {
      try {
        await p.connect(device.address);
        return;
      } on MappingException {
        rethrow; // a clear reason from the link itself: no second try
      } catch (_) {
        if (i >= 1) throw MappingException(_unreachable(device.name));
        // Drop the half-made link first: a retry on it can fail again
        // (Android GATT 133).
        try {
          await p.disconnect();
        } catch (_) {}
        await Future<void>.delayed(const Duration(seconds: 1));
      }
    }
  }

  static String _unreachable(String name) {
    // A configured transmitter sleeps: connectable only after SW1 is held.
    final configuredTx = RegExp(r'^SILTX\d').hasMatch(name);
    return 'Could not reach $name. Stand close to it and try again.'
        '${configuredTx ? ' Connect within 2 minutes of switching it on, or '
                  'hold its switch SW1 for 3 s.' : ''}';
  }

  /// One command and its reply. Lost (no reply in time) and damaged replies
  /// are asked again once with the same frame.
  Future<ConfigReply> _exchange(
    ConfigPort p,
    NearbyDevice device,
    String frame,
    int cmd,
  ) async {
    final timeout = replyTimeout ?? timeoutFor(device.name);
    for (var attempt = 0; ; attempt++) {
      final answer = firstWithin(
        p.replies.where((t) => t.startsWith('\$$cmd,')),
        timeout,
      );
      try {
        await p.send(frame);
      } catch (_) {
        // A failed write (the Gateway's queue is full, for one) gets one more
        // try after a short wait, as a busy reply does; then the error stands.
        answer.ignore();
        if (attempt == 0) {
          await Future<void>.delayed(busyWait);
          continue;
        }
        rethrow;
      }
      final String text;
      try {
        text = await answer;
      } on TimeoutException {
        if (attempt == 0) continue;
        // A configured repeater answers only for 3 minutes after power-on
        // (FR2_PC_CONFIG_WINDOW_MS); a blank one always answers.
        throw MappingException(
          RegExp(r'^SILRP').hasMatch(device.name)
              ? 'The repeater answers configuration only for 3 minutes after it is '
                    'switched on. Switch it off and on, then try again within 3 minutes.'
              : 'No answer from the device. Send again.',
        );
      }
      final ConfigReply reply;
      try {
        reply = ConfigReply.parse(text);
      } on FormatException {
        if (attempt == 0) continue;
        throw const MappingException(
          'The device sent an answer that is not understood.',
        );
      }
      // Our reply's checksum is wrong, or the device says it got a damaged
      // frame: ask once more. A second damaged answer is reported.
      if (!reply.checksumOk) {
        if (attempt == 0) continue;
        throw const MappingException(
          'The answer of the device is damaged. Send again.',
        );
      }
      if (reply.status == 'checksum_error' && attempt == 0) continue;
      // Busy: the device is occupied. Wait, then ask once more.
      if (reply.status == 'busy') {
        if (attempt == 0) {
          await Future<void>.delayed(busyWait);
          continue;
        }
        throw const MappingException(
          'The device is busy. Wait a moment and try again.',
        );
      }
      return reply;
    }
  }

  /// Read-back inside an open connection, for `already_configured`.
  /// A5: only `not_configured` means blank. Busy, store_failed and format_error
  /// are reported, so the set is not sent again on a guess.
  Future<CreatedDevice?> _held(ConfigPort p, NearbyDevice device) async {
    final r = await _exchange(p, device, configCheckFrame, 0);
    return switch (r.status) {
      'configured' => _identityOf(r),
      'not_configured' => null,
      'store_failed' => throw const MappingException(
        'The record of this device cannot be read. Stop here and contact '
        'support. Do not configure it.',
      ),
      'format_error' => throw const MappingException(
        'The device did not understand the check. Tell the support team.',
      ),
      // A-12: a Gateway or repeater holding another number is not "answered
      // mismatch": the user is told to clear it.
      'mismatch' => throw const DeviceMismatch(),
      _ => throw _unexpected(r),
    };
  }

  static Duration timeoutFor(String name) {
    final code = RegExp(r'^SIL(TX|RP|GW|RX)').firstMatch(name)?.group(1);
    return code == 'RP' || code == 'GW'
        ? const Duration(seconds: 6)
        : const Duration(seconds: 3);
  }

  static MappingException _unexpected(ConfigReply r) => MappingException(
    'The device answered ${r.status}. Send again; tell the server team if it '
    'repeats.',
  );

  // ---- frames and identities ----------------------------------------------

  static final _serial = RegExp(r'^\d{4}(0[1-9]|1[0-2])(TX|RP|GW|RX)\d{8}$');

  /// The serial number format: YYYYMM, the type code, 8 digits (A-17).
  static bool isSerialNumber(String s) => _serial.hasMatch(s);
  static final _name = RegExp(r'^SIL(TX|RP|GW|RX)\d{4}$');
  static final _hex8 = RegExp(r'^[0-9A-F]{8}$');
  static final _hex64 = RegExp(r'^[0-9A-F]{64}$');
  static bool _uniform(String s, String c) => s.split('').every((x) => x == c);
  static final _hex24 = RegExp(r'^[0-9A-F]{24}$');

  static const _typeCode = {
    'transmitter': 'TX',
    'repeater': 'RP',
    'repeater_l1': 'RP',
    'repeater_l2': 'RP',
    'gateway': 'GW',
    'receiver': 'RX',
  };
  static const _uidDigit = {'TX': '1', 'RP': '2', 'GW': '4', 'RX': '5'};

  /// Checks [identity] against the document's field rules, then builds `$1`.
  /// Nothing is sent when a field is wrong.
  String _setFrame(CreatedDevice identity, int setTime) {
    final code = _typeCode[identity.deviceType];
    final encUid = identity.encUid;
    final proof = identity.proof;
    final problem = switch (true) {
      _ when code == null => 'The device type is not one the device accepts.',
      _ when encUid == null =>
        'The server sent no enc_uid for this device. Tell the server team.',
      _ when !_serial.hasMatch(identity.serialNumber) =>
        'The serial number ${identity.serialNumber} is not in the format of '
            'the device (16 characters, e.g. 202611TX00000002).',
      _ when !_name.hasMatch(identity.bluetoothName) =>
        'The Bluetooth name ${identity.bluetoothName} is not in the format of '
            'the device (SIL, type, 4 digits).',
      _ when !_hex8.hasMatch(identity.uid) =>
        'The UID ${identity.uid} is not 8 hex digits.',
      _ when identity.uid[0] != _uidDigit[code] =>
        'The UID ${identity.uid} does not belong to this device type.',
      _
          when identity.serialNumber.substring(6, 8) != code ||
              identity.bluetoothName.substring(3, 5) != code =>
        'The serial number or name does not belong to this device type. '
            'Check the server details.',
      _ when !_hex64.hasMatch(identity.secretCode) =>
        'The secret is not 64 hex digits.',
      // A1: an all-zero or all-F secret is guessable; nothing is sent.
      _
          when _uniform(identity.secretCode, '0') ||
              _uniform(identity.secretCode, 'F') =>
        'The secret is not valid. Generate a new one.',
      _ when !_hex8.hasMatch(encUid) => 'The enc_uid is not 8 hex digits.',
      // The proof is made from the seconds: no date is worked out instead (A-19).
      _ when identity.licStart == null || identity.licEnd == null =>
        'The server sent no licence start or end for this device. Tell the '
            'server team before trying again.',
      _ when identity.licenceCheck != 0 && identity.licenceCheck != 1 =>
        'The licence flag must be 0 or 1.',
      _ when proof == null || !_hex24.hasMatch(proof) =>
        'The server sent no proof for this device, or it is not 24 hex '
            'digits. Tell the server team before trying again.',
      _ => null,
    };
    if (problem != null) throw MappingException(problem);
    final (start, end) = _licenceSeconds(identity);
    return configSetFrame(
      ConfigSet(
        encUid: encUid!,
        serial: identity.serialNumber,
        name: identity.bluetoothName,
        secret: identity.secretCode,
        licStart: start,
        licEnd: end,
        flag: identity.licenceCheck,
        setTime: setTime,
        proof: proof,
      ),
    );
  }

  /// The licence start and end in UTC seconds, exactly as the server sent
  /// them: the proof is made from those seconds (A-19). A value outside the
  /// device's 32-bit range, or an end before the start, is refused before
  /// anything is sent (A-4).
  static (int, int) _licenceSeconds(CreatedDevice identity) {
    final start = identity.licStart!, end = identity.licEnd!;
    if (end < start) {
      throw const MappingException(
        'The validity end is before its start. Tell the server team before '
        'trying again.',
      );
    }
    for (final v in [start, end]) {
      if (v < 0 || v > 4294967295) {
        throw const MappingException(
          'A validity date is outside the range the device accepts. Tell the '
          'server team before trying again.',
        );
      }
    }
    return (start, end);
  }

  /// The identity of a `configured` reply: uid, serial, name, secret, licence
  /// start and end, flag, set time.
  static CreatedDevice _identityOf(ConfigReply r) {
    if (r.fields.length < 8) {
      throw const MappingException('The device sent an incomplete answer.');
    }
    final f = r.fields;
    final serial = f[1];
    final type = _deviceTypeOf(serial);
    if (type == null) {
      throw const MappingException(
        'The device holds a serial number of an unknown type.',
      );
    }
    final start = int.tryParse(f[4]), end = int.tryParse(f[5]);
    final flag = int.tryParse(f[6]);
    bool inRange(int? v) => v != null && v >= 0 && v <= 4294967295;
    if (!inRange(start) || !inRange(end) || flag == null) {
      throw const MappingException(
        'The device sent a validity date or flag that is not a number.',
      );
    }
    return CreatedDevice(
      id: 0,
      deviceType: type,
      serialNumber: serial,
      uid: f[0],
      secretCode: f[3],
      bluetoothName: f[2],
      validFrom: utcSecondsToIndiaDate(start!),
      validTo: utcSecondsToIndiaDate(end!),
      // The seconds are what the device holds and what the proof covers (A-20).
      licStart: start,
      licEnd: end,
      licenceCheck: flag,
    );
  }

  static String? _deviceTypeOf(String serial) {
    if (serial.length != 16) return null;
    return switch (serial.substring(6, 8)) {
      'TX' => 'transmitter',
      'RP' => 'repeater',
      'GW' => 'gateway',
      'RX' => 'receiver',
      _ => null,
    };
  }
}

/// The real Bluetooth wire, through flutter_blue_plus.
/// One connection only: [ConfigLink] makes a new port for each use, so the
/// reply controller is closed for good in [disconnect].
class BluePort implements ConfigPort {
  BluePort();

  BluetoothDevice? _device;
  BluetoothCharacteristic? _write;
  StreamSubscription<List<int>>? _sub;
  // One reply stream per connection: disconnect closes it, and a retry after
  // a failed connect gets a new one.
  StreamController<String>? _replies;

  @override
  Stream<String> get replies => _replies!.stream;

  @override
  Future<void> connect(String address) async {
    await _replies?.close();
    _replies = StreamController<String>.broadcast();
    final d = BluetoothDevice.fromId(address);
    _device = d;
    await d.connect(
      license: AppConfig.bleLicense,
      mtu: null,
      timeout: const Duration(seconds: 20),
    );
    if (defaultTargetPlatform == TargetPlatform.android) {
      // Long writes also work at the default size, but the reply needs
      // [configReplyMtu]: a smaller agreed size would cut it.
      // A refused request is often a busy link: ask once more.
      for (var i = 0; i < 2 && d.mtuNow < configReplyMtu; i++) {
        try {
          await d.requestMtu(247);
        } catch (_) {}
      }
      // Still small: the packet size, not the distance, is the cause.
      if (d.mtuNow < configReplyMtu) {
        throw const MappingException(
          'The phone and the device could not agree a large enough packet '
          'size. Turn Bluetooth off and on, then try again.',
        );
      }
    }
    final services = await d.discoverServices();
    // A MappingException, not a StateError: _connect would try again and then
    // report "Could not reach" instead of the real cause.
    const missing = MappingException(
      'This device has no configuration service. Check that it is the right '
      'device and try again.',
    );
    final s = services.firstWhere(
      (x) => x.uuid == Guid(configServiceUuid),
      orElse: () => throw missing,
    );
    final w = s.characteristics.firstWhere(
      (x) => x.uuid == Guid(configWriteUuid),
      orElse: () => throw missing,
    );
    final r = s.characteristics.firstWhere(
      (x) => x.uuid == Guid(configReplyUuid),
      orElse: () => throw missing,
    );
    _write = w;
    // Listen before notify is on, so no reply is missed.
    _sub = r.onValueReceived.listen(
      (v) => _replies?.add(String.fromCharCodes(v).trim()),
    );
    await r.setNotifyValue(true);
  }

  @override
  Future<void> send(String frame) => _write!.write(
    ascii.encode(frame),
    withoutResponse: false,
    allowLongWrite: true,
  );

  @override
  Future<void> disconnect() async {
    await _sub?.cancel();
    _sub = null;
    await _replies?.close();
    _replies = null;
    try {
      await _device?.disconnect();
    } catch (_) {}
  }
}
