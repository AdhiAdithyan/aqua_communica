import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import '../ble/device_activation.dart';
import '../core/config.dart';

/// Why a device no longer works under the identity it was given.
enum GivenEnd {
  /// Cleared, or given other details: the serial number is not valid any more.
  reset('Reset'),

  /// Another device took over the serial number.
  replaced('Replaced');

  const GivenEnd(this.label);
  final String label;
}

/// A device that confirmed its identity (Give Life or Replace device).
class GivenDevice {
  const GivenDevice(
    this.identity,
    this.at, {
    this.previous,
    this.end,
    this.endedAt,
  });
  final CreatedDevice identity;

  /// What the device held before, when its details were changed.
  final CreatedDevice? previous;

  /// When the device confirmed.
  final DateTime at;

  /// Null while the device is in use, as far as this phone knows.
  final GivenEnd? end;
  final DateTime? endedAt;

  GivenDevice ended(GivenEnd end, DateTime at) =>
      GivenDevice(identity, this.at, previous: previous, end: end, endedAt: at);

  Map<String, dynamic> toJson() => {
    'identity': identity.toJson(),
    'at': at.toUtc().toIso8601String(),
    if (previous != null) 'previous': previous!.toJson(),
    if (end != null) 'end': end!.name,
    if (endedAt != null) 'endedAt': endedAt!.toUtc().toIso8601String(),
  };

  factory GivenDevice.fromJson(Map j) => GivenDevice(
    CreatedDevice.fromJson(j['identity'] as Map),
    DateTime.parse(j['at'] as String).toLocal(),
    previous: switch (j['previous']) {
      final Map p => CreatedDevice.fromJson(p),
      _ => null,
    },
    end: GivenEnd.values.asNameMap()[j['end']],
    endedAt: DateTime.tryParse('${j['endedAt']}')?.toLocal(),
  );
}

/// Finished devices, kept on this phone only: the server has no list of them
/// yet. In secure storage, because the records hold secret codes.
abstract class GivenDeviceStore {
  Future<void> add(GivenDevice d);

  /// Marks the device in use under [serial] as ended. One that was replaced
  /// before stays so. Only the newest such record is marked; returns false
  /// when there is none.
  Future<bool> markEnded(String serial, GivenEnd end);

  /// Newest first.
  Future<List<GivenDevice>> all();
}

class SecureGivenDeviceStore implements GivenDeviceStore {
  SecureGivenDeviceStore({bool demo = false})
    : _prefix = demo ? 'aqua.demoGiven.' : 'aqua.given.';

  static const _s = FlutterSecureStorage();

  /// One entry per device, so adding one never rewrites the others.
  final String _prefix;

  @override
  Future<void> add(GivenDevice d) => _s.write(
    key: '$_prefix${d.at.microsecondsSinceEpoch}',
    value: jsonEncode(d.toJson()),
  );

  @override
  Future<bool> markEnded(String serial, GivenEnd end) async {
    final now = DateTime.now();
    // all() is newest first: the first match is the newest record in use.
    for (final d in await all()) {
      // The same key: writes over the entry.
      if (d.end == null && d.identity.serialNumber == serial) {
        await add(d.ended(end, now));
        return true;
      }
    }
    return false;
  }

  @override
  Future<List<GivenDevice>> all() async {
    final out = <GivenDevice>[];
    for (final e in (await _s.readAll()).entries) {
      if (!e.key.startsWith(_prefix)) continue;
      // A corrupt or old-schema entry is skipped, not deleted: one bad record
      // must not hide the others or stop markEnded.
      try {
        out.add(GivenDevice.fromJson(jsonDecode(e.value) as Map));
      } catch (_) {}
    }
    return out..sort((a, b) => b.at.compareTo(a.at));
  }
}

class MemoryGivenDeviceStore implements GivenDeviceStore {
  final _all = <GivenDevice>[];
  @override
  Future<void> add(GivenDevice d) async => _all.insert(0, d);
  @override
  Future<bool> markEnded(String serial, GivenEnd end) async {
    // add() inserts at 0: the first match is the newest record in use.
    for (final (i, d) in _all.indexed) {
      if (d.end == null && d.identity.serialNumber == serial) {
        _all[i] = d.ended(end, DateTime.now());
        return true;
      }
    }
    return false;
  }

  @override
  Future<List<GivenDevice>> all() async => [..._all];
}

/// A success report the server did not get. Kept on this phone until sent.
class PendingReport {
  const PendingReport(this.serial, this.deviceType, this.at);
  final String serial;
  final String deviceType;
  final DateTime at;

  Map<String, dynamic> toJson() => {
    'serial': serial,
    'deviceType': deviceType,
    'at': at.toUtc().toIso8601String(),
  };

  factory PendingReport.fromJson(Map j) => PendingReport(
    j['serial'] as String,
    j['deviceType'] as String,
    DateTime.parse(j['at'] as String).toLocal(),
  );
}

/// Unsent success reports, in secure storage, one entry per serial.
class PendingReportStore {
  PendingReportStore({bool demo = false})
    : _prefix = demo ? 'aqua.demoPending.' : 'aqua.pending.';

  static const _s = FlutterSecureStorage();
  final String _prefix;

  Future<void> add(PendingReport p) =>
      _s.write(key: '$_prefix${p.serial}', value: jsonEncode(p.toJson()));

  Future<void> remove(String serial) => _s.delete(key: '$_prefix$serial');

  Future<List<PendingReport>> all() async {
    final out = <PendingReport>[];
    for (final e in (await _s.readAll()).entries) {
      if (!e.key.startsWith(_prefix)) continue;
      try {
        out.add(PendingReport.fromJson(jsonDecode(e.value) as Map));
      } catch (_) {}
    }
    return out;
  }
}

/// A replacement written to the new device but not yet told to the server
/// (A-11). One entry per old serial number, so Replace can finish it later.
class PendingReplace {
  const PendingReplace(this.address, this.given, {this.oldUnit});

  /// Bluetooth address of the new device that holds the identity.
  final String address;
  final GivenDevice given;

  /// What the user said about the old unit: `cleared` or `released`. Null in a
  /// record of an older app version.
  final String? oldUnit;
}

abstract class PendingReplaceStore {
  Future<void> put(String oldSerial, PendingReplace p);
  Future<PendingReplace?> get(String oldSerial);
  Future<void> remove(String oldSerial);
}

/// In secure storage, because the records hold secret codes.
class SecurePendingReplaceStore implements PendingReplaceStore {
  SecurePendingReplaceStore({bool demo = false})
    : _prefix = demo ? 'aqua.demoPendingReplace.' : 'aqua.pendingReplace.';

  static const _s = FlutterSecureStorage();
  final String _prefix;

  @override
  Future<void> put(String oldSerial, PendingReplace p) => _s.write(
    key: '$_prefix$oldSerial',
    value: jsonEncode({
      'address': p.address,
      'given': p.given.toJson(),
      'old_unit': ?p.oldUnit,
    }),
  );

  @override
  Future<PendingReplace?> get(String oldSerial) async {
    final raw = await _s.read(key: '$_prefix$oldSerial');
    if (raw == null) return null;
    final j = jsonDecode(raw) as Map;
    return PendingReplace(
      j['address'] as String,
      GivenDevice.fromJson(j['given'] as Map),
      oldUnit: j['old_unit'] as String?,
    );
  }

  @override
  Future<void> remove(String oldSerial) =>
      _s.delete(key: '$_prefix$oldSerial');
}

class MemoryPendingReplaceStore implements PendingReplaceStore {
  final _all = <String, PendingReplace>{};

  @override
  Future<void> put(String oldSerial, PendingReplace p) async =>
      _all[oldSerial] = p;

  @override
  Future<PendingReplace?> get(String oldSerial) async => _all[oldSerial];

  @override
  Future<void> remove(String oldSerial) async => _all.remove(oldSerial);
}

final pendingReplaceStoreProvider = Provider<PendingReplaceStore>(
  (ref) => SecurePendingReplaceStore(demo: AppConfig.useFakeAuth),
);

/// The number the server made but no device has confirmed yet (A-13). One
/// entry: a second create waits until this one is written or removed.
class PendingCreateStore {
  PendingCreateStore({bool demo = false})
    : _key = demo ? 'aqua.demoPendingCreate' : 'aqua.pendingCreate';

  static const _s = FlutterSecureStorage();
  final String _key;

  Future<void> put(CreatedDevice c) =>
      _s.write(key: _key, value: jsonEncode(c.toJson()));

  Future<CreatedDevice?> get() async {
    final raw = await _s.read(key: _key);
    if (raw == null) return null;
    return CreatedDevice.fromJson(jsonDecode(raw) as Map);
  }

  Future<void> remove() => _s.delete(key: _key);
}

final pendingCreateStoreProvider = Provider<PendingCreateStore>(
  (ref) => PendingCreateStore(demo: AppConfig.useFakeAuth),
);

/// The Bluetooth address of the unit that took over a serial number, as this
/// phone saw it when it replaced the device (A-25). Used on iPhone, where the
/// server's address (from another phone) cannot be compared with this one.
class ReplacedHereStore {
  ReplacedHereStore({bool demo = false})
    : _prefix = demo ? 'aqua.demoReplacedAt.' : 'aqua.replacedAt.';

  static const _s = FlutterSecureStorage();
  final String _prefix;

  Future<void> put(String serial, String address) =>
      _s.write(key: '$_prefix$serial', value: address);

  Future<String?> get(String serial) => _s.read(key: '$_prefix$serial');
}

final replacedHereStoreProvider = Provider<ReplacedHereStore>(
  (ref) => ReplacedHereStore(demo: AppConfig.useFakeAuth),
);

final pendingReportStoreProvider = Provider<PendingReportStore>(
  (ref) => PendingReportStore(demo: AppConfig.useFakeAuth),
);

final givenDeviceStoreProvider = Provider<GivenDeviceStore>(
  (ref) => SecureGivenDeviceStore(demo: AppConfig.useFakeAuth),
);

final givenDevicesProvider = FutureProvider.autoDispose<List<GivenDevice>>(
  (ref) => ref.watch(givenDeviceStoreProvider).all(),
);
