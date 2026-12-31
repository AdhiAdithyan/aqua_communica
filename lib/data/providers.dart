import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import '../ble/config_link.dart';
import '../ble/device_activation.dart';
import '../ble/device_mapping.dart';
import '../core/api_client.dart';
import '../core/api_error.dart';
import '../core/config.dart';
import '../core/token_store.dart';
import 'aqua_api.dart';
import 'auth_repository.dart';
import 'customers.dart';
import 'fake_aqua_api.dart';
import 'models.dart';

/// The build's flavor; tests override it.
final flavorProvider = Provider<AppFlavor>((ref) => AppConfig.flavor);

final tokenStoreProvider = Provider<TokenStore>((ref) => SecureTokenStore());

final dioProvider = Provider<Dio>(
  (ref) => buildDio(
    tokens: ref.watch(tokenStoreProvider),
    onSessionExpired: () => ref.read(authProvider.notifier).expired(),
  ),
);

final authRepositoryProvider = Provider<AuthRepository>(
  (ref) => AppConfig.useFakeAuth
      ? FakeAuthRepository(store: const FlutterSecureStorage())
      : HttpAuthRepository(
          ref.watch(dioProvider),
          ref.watch(tokenStoreProvider),
        ),
);

/// One line switches from the fake to the real data API.
/// One demo staff data set, shared by both fake APIs: a site set up in the
/// customers tab then has a live tank and takes pump commands.
final _fakeStaffProvider = Provider<FakeStaffApi>(
  (ref) => FakeStaffApi(
    registration: () {
      final repo = ref.read(authRepositoryProvider);
      return repo is FakeAuthRepository
          ? repo.registrationOf(ref.read(currentUserProvider)?.email)
          : null;
    },
    onNewOwner: (owner) async {
      final repo = ref.read(authRepositoryProvider);
      if (repo is FakeAuthRepository) await repo.registerCustomer(owner);
    },
  ),
);

final aquaApiProvider = Provider<AquaApi>(
  (ref) => AppConfig.useFakeData
      ? FakeAquaApi(
          staff: ref.watch(_fakeStaffProvider),
          customerView: () =>
              ref.read(currentUserProvider)?.role.isCustomer ?? false,
        )
      : HttpAquaApi(ref.watch(dioProvider)),
);

/// Staff customer set-up (pending on the server, like the data API).
final staffApiProvider = Provider<StaffApi>(
  (ref) => AppConfig.useFakeData
      ? ref.watch(_fakeStaffProvider)
      : HttpStaffApi(ref.watch(dioProvider)),
);

/// Bluetooth side of device mapping. Only a dummy exists so far, and it must
/// never confirm a device to the real server. Needs the demo login too (as
/// [activationLinkProvider]): with real login, the dummy would confirm to the
/// live server.
final deviceLinkProvider = Provider<DeviceLink>(
  (ref) => AppConfig.useFakeData && AppConfig.useFakeAuth
      ? const DummyDeviceLink()
      : AppConfig.bleConfig
      ? SiteDeviceLink(ref.watch(activationLinkProvider))
      : const UnavailableDeviceLink(),
);

/// Bluetooth side of "Give Life To Device"; same rule. Needs the demo login
/// too: the real server would hand out a real number for a device that does
/// not exist.
final activationLinkProvider = Provider<ActivationLink>(
  (ref) => AppConfig.useFakeData && AppConfig.useFakeAuth
      ? DummyActivationLink()
      : AppConfig.bleConfig
      ? ConfigLink()
      : const UnavailableActivationLink(),
);

// ---- Auth ------------------------------------------------------------------

sealed class AuthState {
  const AuthState();
}

class AuthLoading extends AuthState {
  const AuthLoading();
}

class SignedOut extends AuthState {
  const SignedOut([this.notice]);
  final String? notice;
}

class SignedIn extends AuthState {
  const SignedIn(this.user);
  final AppUser user;
}

class AuthNotifier extends Notifier<AuthState> {
  @override
  AuthState build() {
    _restore();
    return const AuthLoading();
  }

  AuthRepository get _repo => ref.read(authRepositoryProvider);

  Future<void> _restore() async {
    final AppUser? u;
    try {
      u = await _repo.restore();
    } catch (_) {
      // Unreadable secure storage (e.g. a backup restored on a new phone):
      // sign in again instead of staying on the splash screen.
      state = const SignedOut();
      return;
    }
    if (u == null) {
      state = const SignedOut();
    } else if (!ref.read(flavorProvider).allows(u.role)) {
      // A session saved by the other app (same install, new flavor).
      await _repo.logout();
      state = SignedOut(_wrongAppMessage(u.role));
    } else {
      state = SignedIn(u);
    }
  }

  /// Email + password. Returns true when the server emailed an OTP
  /// (customers) instead of signing in (staff).
  Future<bool> login(
    String email,
    String? password, {
    bool force = false,
  }) async {
    final user = await _repo.login(
      email: email,
      password: password,
      force: force,
    );
    if (user == null) {
      // An OTP was emailed. When the server already told us the role, turn
      // away an account for the other app now, not after the code is typed.
      final role = _repo.pendingRole;
      if (role != null && !ref.read(flavorProvider).allows(role)) {
        throw ApiError(_wrongAppMessage(role), status: 403, code: 'wrong_app');
      }
      return true;
    }
    await _accept(user);
    return false;
  }

  Future<void> verifyOtp(String email, String otp) async {
    await _accept(await _repo.verifyOtp(email: email, otp: otp));
  }

  /// Why [role] cannot use this app. Points to the other app only when that
  /// app takes the role; otherwise (superadmin, a role the app does not
  /// know) says the account cannot use either app.
  String _wrongAppMessage(UserRole role) {
    final flavor = ref.read(flavorProvider);
    final other = flavor == AppFlavor.customer
        ? AppFlavor.staff
        : AppFlavor.customer;
    if (!other.allows(role)) {
      return 'This account cannot sign in to the AQUA apps. '
          'Please contact AQUA support.';
    }
    return flavor == AppFlavor.customer
        ? 'This account is for AQUA staff. Please use the AQUA Staff app.'
        : 'This is a customer account. Please use the AQUA COMMUNICA app.';
  }

  /// Signs in [user] if this app's flavor allows the role.
  Future<void> _accept(AppUser user) async {
    final flavor = ref.read(flavorProvider);
    if (!flavor.allows(user.role)) {
      await _repo.logout();
      throw ApiError(
        _wrongAppMessage(user.role),
        status: 403,
        code: 'wrong_app',
      );
    }
    state = SignedIn(user);
  }

  Future<void> logout() async {
    await _repo.logout();
    state = const SignedOut();
  }

  void expired() {
    if (state is SignedIn) {
      state = const SignedOut('Your session has ended. Please log in again.');
    }
  }
}

final authProvider = NotifierProvider<AuthNotifier, AuthState>(
  AuthNotifier.new,
);

final currentUserProvider = Provider<AppUser?>((ref) {
  final s = ref.watch(authProvider);
  return s is SignedIn ? s.user : null;
});

// ---- Data ------------------------------------------------------------------

/// Re-fetches every 30 s while a listener (a visible screen) exists.
/// Provider retry policy: none (see main.dart).
Duration? noRetry(int retryCount, Object error) => null;

/// Fetches now, then [AppConfig.pollInterval] after each answer. A slow
/// connection never stacks requests. A failed fetch is an error event:
/// screens keep the last value and say it may be out of date.
Stream<T> _poll<T>(Ref ref, Future<T> Function() fetch) {
  final c = StreamController<T>();
  var alive = true;
  Timer? next;
  Future<void> run() async {
    try {
      final v = await fetch();
      if (alive) c.add(v);
    } catch (e, s) {
      if (alive) c.addError(e, s);
    }
    if (alive) next = Timer(AppConfig.pollInterval, run);
  }

  run();
  ref.onDispose(() {
    alive = false;
    next?.cancel();
    c.close();
  });
  return c.stream;
}

final sitesProvider = FutureProvider.autoDispose<List<Site>>(
  (ref) => ref.watch(aquaApiProvider).sites(),
);

final levelProvider = StreamProvider.autoDispose.family<TankLevel, String>(
  (ref, siteId) {
    // Read here, during build: the poll timer runs after build, where watch
    // is not allowed.
    final api = ref.watch(aquaApiProvider);
    return _poll(ref, () => api.level(siteId));
  },
  // The poll itself tries again; a provider retry would restart it.
  retry: noRetry,
);

final deviceProvider = FutureProvider.autoDispose.family<DeviceInfo, String>(
  (ref, uid) => ref.watch(aquaApiProvider).device(uid),
);

final alertsProvider = StreamProvider.autoDispose<List<AquaAlert>>((ref) {
  // Read here, during build: the poll timer runs after build, where watch
  // is not allowed.
  final api = ref.watch(aquaApiProvider);
  return _poll(ref, () async {
    final list = await api.alerts();
    // Active first, then newest first.
    list.sort((a, b) {
      if (a.active != b.active) return a.active ? -1 : 1;
      return b.raisedAt.compareTo(a.raisedAt);
    });
    return list;
  });
}, retry: noRetry);

/// siteId to the label shown on an alert row: the tank or site name, and for
/// dealers and executives also the customer, since they see many customers.
final siteLabelsProvider = FutureProvider.autoDispose<Map<String, String>>((
  ref,
) async {
  final role = ref.watch(currentUserProvider)?.role;
  if (role != null && role.canManageCustomers) {
    final list = await ref.watch(customersProvider.future);
    return {
      for (final c in list)
        for (final s in c.sites) s.siteId: '${s.name} · ${c.name}',
    };
  }
  final sites = await ref.watch(sitesProvider.future);
  return {for (final s in sites) s.siteId: s.name};
});

/// Range of the level history. Buckets: 5 min for a day, 1 h for a week or a
/// month (the documented `bucket` values).
enum HistoryPeriod {
  day(Duration(hours: 24), '5m'),
  week(Duration(days: 7), '1h'),
  month(Duration(days: 30), '1h');

  const HistoryPeriod(this.span, this.bucket);
  final Duration span;
  final String bucket;
}

typedef HistoryKey = ({String tx, HistoryPeriod period});

/// The server answers at most 8 days of history a call (`MAX_RANGE`), so a
/// longer period is asked for in pieces and joined.
const historyMaxCall = Duration(days: 7);

final historyProvider = FutureProvider.autoDispose
    .family<List<LevelPoint>, HistoryKey>((ref, k) async {
      final api = ref.watch(aquaApiProvider);
      final end = DateTime.now();
      final start = end.subtract(k.period.span);
      final points = <LevelPoint>[];
      for (var from = start; from.isBefore(end);) {
        final to = from.add(historyMaxCall).isAfter(end)
            ? end
            : from.add(historyMaxCall);
        points.addAll(await api.levels(k.tx, from, to, k.period.bucket));
        from = to;
      }
      // The split calls share their edge time: keep one point per time.
      final byTime = {for (final p in points) p.t: p};
      return byTime.values.toList()..sort((a, b) => a.t.compareTo(b.t));
    });

// ---- Staff: allocated customers -----------------------------------------------

final customersProvider = FutureProvider.autoDispose<List<Customer>>(
  (ref) => ref.watch(staffApiProvider).customers(),
);

final customerProvider = FutureProvider.autoDispose.family<Customer, String>(
  (ref, id) => ref.watch(staffApiProvider).customer(id),
);

/// A customer's own account, for the Home tab.
final myAccountProvider = FutureProvider.autoDispose<Customer>(
  (ref) => ref.watch(staffApiProvider).myAccount(),
);
