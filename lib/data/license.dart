import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart'
    show defaultTargetPlatform, kReleaseMode, TargetPlatform;
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:sil_license/sil_license.dart';

import '../core/config.dart';
import 'providers.dart';

/// Softland license of the staff app (the customer app has none). Same flow
/// as the SIL WhatsApp app: a Softland Customer ID is validated once for this
/// phone, then the stored expiry date is checked on every start, return to
/// the app and new day. The license server is asked again only when that date
/// has passed, or when the user asks for it.
const appLicenseConfig = SilLicenseConfig(
  projectName: AppConfig.licenseProject,
  appVersion: AppConfig.appVersion,
  isLive: AppConfig.licenseLive,
  storageKeyPrefix: 'aqua_staff',
  // The QA server is an IP address, so its HTTPS certificate never matches and
  // HTTP is the only way to reach it: HTTP fallback stays for QA only. LIVE is
  // HTTPS only, so the license answer cannot be read or changed on the network.
  // No password or token is ever sent there, and the address it returns is
  // not used. Release builds never fall back, not even for QA.
  allowHttpFallback: !AppConfig.licenseLive && !kReleaseMode,
  httpFallbackOnCertificateError: !AppConfig.licenseLive && !kReleaseMode,
  connectTimeout: Duration(seconds: 12),
  receiveTimeout: Duration(seconds: 12),
);

const _deviceChannel = MethodChannel('in.co.softland.aquacommunica/device');

/// The phone identifier sent to the license server (DeviceIdentifier1), as
/// shown at the bottom of the staff app.
final licenseDeviceIdProvider = FutureProvider<String>((ref) async {
  final id = await DeviceIdService(
    config: appLicenseConfig,
    deviceChannel: _deviceChannel,
  ).resolve();
  return id.identifier1;
});

/// Talks to the license server.
abstract class LicenseGateway {
  Future<LicenseValidationResult> validate(int customerId);
  Future<CustomerRegistrationResult> register(CustomerRegistrationForm form);
}

class SoftlandLicenseGateway implements LicenseGateway {
  final _repo = LicenseRepository(config: appLicenseConfig);

  // No SharedPreferences: an Android backup would copy a cached device id to
  // the user's next phone, and both would count as one device.
  final _ids = DeviceIdService(
    config: appLicenseConfig,
    deviceChannel: _deviceChannel,
  );

  @override
  Future<LicenseValidationResult> validate(int customerId) async =>
      _repo.validateMobileLicense(
        customerId: customerId,
        device: await _ids.resolve(),
      );

  @override
  Future<CustomerRegistrationResult> register(
    CustomerRegistrationForm form,
  ) async => _repo.registerCustomer(form: form, device: await _ids.resolve());
}

/// Demo: every Customer ID is valid for a year, except 404 (not found) and
/// 999 (expired).
class FakeLicenseGateway implements LicenseGateway {
  @override
  Future<LicenseValidationResult> validate(int customerId) async {
    await Future<void>.delayed(const Duration(milliseconds: 300));
    final now = DateTime.now();
    return switch (customerId) {
      404 => const LicenseValidationResult(
        valid: false,
        authStatus: 'reject',
        message: 'Customer ID not found.',
      ),
      999 => const LicenseValidationResult(
        valid: false,
        authStatus: 'approve',
        deviceStatus: 7,
        message: 'License expired',
      ),
      _ => LicenseValidationResult(
        valid: true,
        authStatus: 'approve',
        deviceStatus: 1,
        customerName: 'Demo company',
        licenseActiveTo: DateTime(
          now.year + 1,
          now.month,
          now.day,
        ).toIso8601String(),
      ),
    };
  }

  @override
  Future<CustomerRegistrationResult> register(
    CustomerRegistrationForm form,
  ) async {
    await Future<void>.delayed(const Duration(milliseconds: 300));
    return const CustomerRegistrationResult(success: true, customerId: 1001);
  }
}

/// What the app remembers between starts.
abstract class LicenseStore {
  Future<LicenseInfo?> get license;

  /// The last Customer ID used. Kept without a license too: a newly
  /// registered company waits for approval before its ID is valid.
  Future<int?> get customerId;
  Future<void> save(LicenseInfo info);
  Future<void> saveCustomerId(int id);
  Future<void> clearLicense();
}

class SecureLicenseStore implements LicenseStore {
  /// The demo keeps its license apart, so it never unlocks a live build.
  SecureLicenseStore({bool demo = false})
    : _kLicense = demo ? 'aqua.demoLicense' : 'aqua.license',
      _kId = demo ? 'aqua.demoLicenseId' : 'aqua.licenseId';

  final String _kLicense, _kId;
  static const _s = FlutterSecureStorage();

  @override
  Future<LicenseInfo?> get license async {
    final raw = await _s.read(key: _kLicense);
    return raw == null
        ? null
        : LicenseInfo.fromJson(jsonDecode(raw) as Map<String, dynamic>);
  }

  @override
  Future<int?> get customerId async =>
      int.tryParse(await _s.read(key: _kId) ?? '');

  @override
  Future<void> save(LicenseInfo info) async {
    await saveCustomerId(info.customerId);
    await _s.write(key: _kLicense, value: jsonEncode(info.toJson()));
  }

  @override
  Future<void> saveCustomerId(int id) => _s.write(key: _kId, value: '$id');

  @override
  Future<void> clearLicense() => _s.delete(key: _kLicense);
}

class MemoryLicenseStore implements LicenseStore {
  MemoryLicenseStore([this._info]);
  LicenseInfo? _info;
  int? _id;

  @override
  Future<LicenseInfo?> get license async => _info;
  @override
  Future<int?> get customerId async => _id ?? _info?.customerId;
  @override
  Future<void> save(LicenseInfo info) async => _info = info;
  @override
  Future<void> saveCustomerId(int id) async => _id = id;
  @override
  Future<void> clearLicense() async {
    _id ??= _info?.customerId;
    _info = null;
  }
}

final licenseGatewayProvider = Provider<LicenseGateway>(
  (ref) =>
      AppConfig.useFakeAuth ? FakeLicenseGateway() : SoftlandLicenseGateway(),
);

final licenseStoreProvider = Provider<LicenseStore>(
  (ref) => SecureLicenseStore(demo: AppConfig.useFakeAuth),
);

final licenseClockProvider = Provider<DateTime Function()>(
  (ref) => DateTime.now,
);

/// Whether the phone sets its date, time and time zone itself. A clock set by
/// hand could keep an expired license alive. iOS does not tell; assume yes.
final autoTimeProvider = Provider<Future<bool> Function()>(
  (ref) => () async {
    for (var attempt = 0; attempt < 2; attempt++) {
      try {
        final on = await _deviceChannel
            .invokeMethod<bool>('isAutoTimeEnabled')
            .timeout(const Duration(seconds: 2));
        return on ?? true;
      } on MissingPluginException {
        return true; // not available here (iOS)
      } on TimeoutException {
        continue; // no answer in time: unknown, so ask once more
      } catch (_) {
        return defaultTargetPlatform == TargetPlatform.iOS;
      }
    }
    return true; // still no answer: unknown, so not blocked
  },
);

/// Whether [autoTimeProvider] can really tell (false on iOS, where it cannot).
/// Without that check the server decides the license on every start.
final autoTimeCheckedProvider = Provider<bool>(
  (ref) => defaultTargetPlatform != TargetPlatform.iOS,
);

/// `2026-09-30 00:00:00` or `2026-09-30`, as a calendar day. Null when
/// missing or unreadable.
DateTime? parseLicenseDate(String? raw) {
  // The date as written: a time zone offset must not move the day.
  final m = _licenseDate.firstMatch((raw ?? '').trim());
  if (m == null) return null;
  final y = int.parse(m[1]!), mo = int.parse(m[2]!), da = int.parse(m[3]!);
  final d = DateTime(y, mo, da);
  return d.month == mo && d.day == da ? d : null;
}

final _licenseDate = RegExp(r'^(\d{4})-(\d{2})-(\d{2})(?:[T ].*)?$');

/// Days left; 0 on the last valid day, negative when expired.
int licenseDaysLeft(DateTime now, DateTime expiry) =>
    // In UTC: every day has 24 hours there.
    DateTime.utc(
      expiry.year,
      expiry.month,
      expiry.day,
    ).difference(DateTime.utc(now.year, now.month, now.day)).inDays;

const licenseWarningDays = 10;

sealed class LicenseState {
  const LicenseState();
}

class LicenseLoading extends LicenseState {
  const LicenseLoading();
}

/// Customer app.
class LicenseNotNeeded extends LicenseState {
  const LicenseNotNeeded();
}

class LicenseValid extends LicenseState {
  const LicenseValid(this.info, this.expiry, this.daysLeft);
  final LicenseInfo info;
  final DateTime expiry;
  final int daysLeft;
}

/// The app stays closed until a license is validated.
class LicenseRequired extends LicenseState {
  const LicenseRequired({this.customerId, this.message});
  final int? customerId;

  /// Why; null on the very first start.
  final String? message;
}

class LicenseNotifier extends Notifier<LicenseState> {
  Timer? _midnight;
  Future<void>? _checking;

  @override
  LicenseState build() {
    ref.onDispose(() => _midnight?.cancel());
    if (ref.watch(flavorProvider) == AppFlavor.customer) {
      return const LicenseNotNeeded();
    }
    Future.microtask(check);
    return const LicenseLoading();
  }

  LicenseStore get _store => ref.read(licenseStoreProvider);
  LicenseGateway get _gateway => ref.read(licenseGatewayProvider);

  void _set(LicenseState s) {
    if (ref.mounted) state = s;
  }

  /// Checks the stored license for today (start, return to the app, new day).
  Future<void> check() {
    if (ref.read(flavorProvider) == AppFlavor.customer) return Future.value();
    return _checking ??= _check().whenComplete(() => _checking = null);
  }

  Future<void> _check() async {
    final LicenseInfo? info;
    final int? id;
    try {
      info = await _store.license;
      id = await _store.customerId;
    } catch (_) {
      // Unreadable secure storage: validate again.
      _set(const LicenseRequired());
      return;
    }
    if (!ref.mounted) return;
    if (info == null) {
      // Keep a message that is already on screen.
      if (state is! LicenseRequired) _set(LicenseRequired(customerId: id));
      return;
    }
    if (!ref.read(autoTimeCheckedProvider)) {
      // No automatic-date check on this phone: a clock set back would keep an
      // expired license alive, so the server decides on every start.
      final r = await _ask(info.customerId);
      if (!ref.mounted) return;
      if (r.valid) {
        await _accept(info.customerId, r);
        return;
      }
      _midnight?.cancel();
      _set(
        LicenseRequired(
          customerId: info.customerId,
          message:
              r.message ??
              'The license could not be checked. Please try again.',
        ),
      );
      return;
    }
    final expiry = parseLicenseDate(info.licenseActiveTo);
    final now = ref.read(licenseClockProvider)();
    if (expiry == null || licenseDaysLeft(now, expiry) < 0) {
      // Perhaps renewed since.
      final r = await _ask(info.customerId);
      if (!ref.mounted) return;
      if (r.valid) {
        await _accept(info.customerId, r);
        return;
      }
    }
    await _evaluate(info);
  }

  /// Validates [customerId] for this phone. Returns the problem, or null when
  /// the app is unlocked.
  Future<String?> activate(int customerId) async {
    await _checking;
    final r = await _ask(customerId);
    if (!ref.mounted) return null;
    if (!r.valid) return r.message ?? 'The license could not be validated.';
    await _accept(customerId, r);
    if (!ref.mounted) return null;
    final s = state;
    return s is LicenseRequired ? s.message : null;
  }

  /// Asks the server about the license in use. Returns the problem when there
  /// was no clear answer (no connection): the license then stays as it is.
  Future<String?> refresh() async {
    final s = state;
    if (s is! LicenseValid) return null;
    final id = s.info.customerId;
    final r = await _ask(id);
    if (!ref.mounted) return null;
    if (r.valid) {
      await _accept(id, r);
      return null;
    }
    final message = r.message ?? 'The license could not be checked.';
    if (!_refused(r)) return message;
    try {
      await _store.clearLicense();
    } catch (_) {
      // The stored license stays, but the app is closed now and the server is
      // asked again on the next start.
    }
    _midnight?.cancel();
    _set(LicenseRequired(customerId: id, message: message));
    return null;
  }

  /// Registers a company. The new Customer ID is kept, so it can be validated
  /// after Softland approves it, even after a restart.
  Future<CustomerRegistrationResult> register(
    CustomerRegistrationForm form,
  ) async {
    final CustomerRegistrationResult r;
    try {
      r = await _gateway.register(form);
    } catch (_) {
      return const CustomerRegistrationResult(
        success: false,
        message: 'The registration failed. Please try again.',
      );
    }
    final id = r.customerId;
    if (r.success && id != null) await _store.saveCustomerId(id);
    return r;
  }

  Future<LicenseValidationResult> _ask(int id) async {
    try {
      return await _gateway.validate(id);
    } catch (_) {
      return const LicenseValidationResult(
        valid: false,
        message: 'The license could not be checked. Please try again.',
      );
    }
  }

  /// True when the license server itself said no, not the connection.
  static bool _refused(LicenseValidationResult r) {
    final auth = (r.authStatus ?? '').toLowerCase();
    return (auth.isNotEmpty && auth != 'approve') ||
        r.deviceRegResponse?['status'] == 'Block' ||
        (r.deviceStatus ?? 0) != 0;
  }

  Future<void> _accept(int id, LicenseValidationResult r) async {
    final info = LicenseInfo.fromValidationResult(customerId: id, result: r);
    try {
      await _store.save(info);
    } catch (_) {
      // Unsaved license: do not unlock on it, and say why.
      _midnight?.cancel();
      _set(
        LicenseRequired(
          customerId: id,
          message: 'The license could not be saved on this phone. Try again.',
        ),
      );
      return;
    }
    if (ref.mounted) await _evaluate(info);
  }

  Future<void> _evaluate(LicenseInfo info) async {
    _midnight?.cancel();
    void block(String message) =>
        _set(LicenseRequired(customerId: info.customerId, message: message));

    if (!await ref.read(autoTimeProvider)()) {
      block(
        'Turn on automatic date, time and time zone in the phone settings. '
        'The license cannot be checked with a clock set by hand.',
      );
      return;
    }
    if (!ref.mounted) return;
    final expiry = parseLicenseDate(info.licenseActiveTo);
    if (expiry == null) {
      block('The license has no readable expiry date. Contact Softland.');
      return;
    }
    final now = ref.read(licenseClockProvider)();
    final days = licenseDaysLeft(now, expiry);
    if (days < 0) {
      block('The license has expired. Renew it with Softland, then validate.');
      return;
    }
    _set(LicenseValid(info, expiry, days));
    _midnight = Timer(
      DateTime(now.year, now.month, now.day + 1, 0, 0, 1).difference(now),
      check,
    );
  }
}

final licenseProvider = NotifierProvider<LicenseNotifier, LicenseState>(
  LicenseNotifier.new,
);
