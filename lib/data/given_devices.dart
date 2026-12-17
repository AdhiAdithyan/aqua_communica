import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import '../ble/device_activation.dart';
import '../core/config.dart';

/// A device that confirmed its identity (Give Life or Replace device).
class GivenDevice {
  const GivenDevice(this.identity, this.at, {this.previous});
  final CreatedDevice identity;

  /// What the device held before, when its details were changed.
  final CreatedDevice? previous;

  /// When the device confirmed.
  final DateTime at;

  Map<String, dynamic> toJson() => {
    'identity': identity.toJson(),
    'at': at.toUtc().toIso8601String(),
    if (previous != null) 'previous': previous!.toJson(),
  };

  factory GivenDevice.fromJson(Map j) => GivenDevice(
    CreatedDevice.fromJson(j['identity'] as Map),
    DateTime.parse(j['at'] as String).toLocal(),
    previous: switch (j['previous']) {
      final Map p => CreatedDevice.fromJson(p),
      _ => null,
    },
  );
}

/// Finished devices, kept on this phone only: the server has no list of them
/// yet. In secure storage, because the records hold secret codes.
abstract class GivenDeviceStore {
  Future<void> add(GivenDevice d);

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
  Future<List<GivenDevice>> all() async => [
    for (final e in (await _s.readAll()).entries)
      if (e.key.startsWith(_prefix))
        GivenDevice.fromJson(jsonDecode(e.value) as Map),
  ]..sort((a, b) => b.at.compareTo(a.at));
}

class MemoryGivenDeviceStore implements GivenDeviceStore {
  final _all = <GivenDevice>[];
  @override
  Future<void> add(GivenDevice d) async => _all.insert(0, d);
  @override
  Future<List<GivenDevice>> all() async => [..._all];
}

final givenDeviceStoreProvider = Provider<GivenDeviceStore>(
  (ref) => SecureGivenDeviceStore(demo: AppConfig.useFakeAuth),
);

final givenDevicesProvider = FutureProvider.autoDispose<List<GivenDevice>>(
  (ref) => ref.watch(givenDeviceStoreProvider).all(),
);
