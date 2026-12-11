import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/api_client.dart';
import '../core/config.dart';
import '../core/token_store.dart';
import 'aqua_api.dart';
import 'auth_repository.dart';
import 'fake_aqua_api.dart';
import 'models.dart';

final tokenStoreProvider = Provider<TokenStore>((ref) => SecureTokenStore());

final dioProvider = Provider<Dio>((ref) => buildDio(
      tokens: ref.watch(tokenStoreProvider),
      onSessionExpired: () => ref.read(authProvider.notifier).expired(),
    ));

final authRepositoryProvider = Provider<AuthRepository>((ref) => AppConfig.useFakeAuth
    ? FakeAuthRepository()
    : HttpAuthRepository(ref.watch(dioProvider), ref.watch(tokenStoreProvider)));

/// One line switches from the fake to the real data API.
final aquaApiProvider = Provider<AquaApi>(
    (ref) => AppConfig.useFakeData ? FakeAquaApi() : HttpAquaApi(ref.watch(dioProvider)));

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
    final u = await _repo.restore();
    state = u == null ? const SignedOut() : SignedIn(u);
  }

  Future<void> login(String email, String password, {bool force = false}) =>
      _repo.login(email: email, password: password, force: force);

  Future<void> verifyOtp(String email, String otp) async {
    state = SignedIn(await _repo.verifyOtp(email: email, otp: otp));
  }

  Future<void> logout() async {
    await _repo.logout();
    state = const SignedOut();
  }

  void expired() {
    if (state is SignedIn) state = const SignedOut('Your session has ended. Please log in again.');
  }
}

final authProvider = NotifierProvider<AuthNotifier, AuthState>(AuthNotifier.new);

final currentUserProvider = Provider<AppUser?>((ref) {
  final s = ref.watch(authProvider);
  return s is SignedIn ? s.user : null;
});

// ---- Data ------------------------------------------------------------------

/// Re-fetches every 30 s while a listener (a visible screen) exists.
Stream<T> _poll<T>(Ref ref, Future<T> Function() fetch) {
  final c = StreamController<T>();
  Future<void> run() async {
    try {
      c.add(await fetch());
    } catch (e, s) {
      c.addError(e, s);
    }
  }

  run();
  final t = Timer.periodic(AppConfig.pollInterval, (_) => run());
  ref.onDispose(() {
    t.cancel();
    c.close();
  });
  return c.stream;
}

final sitesProvider = FutureProvider.autoDispose<List<Site>>((ref) => ref.watch(aquaApiProvider).sites());

final levelProvider = StreamProvider.autoDispose.family<TankLevel, String>(
    (ref, siteId) => _poll(ref, () => ref.watch(aquaApiProvider).level(siteId)));

final deviceProvider = FutureProvider.autoDispose.family<DeviceInfo, String>(
    (ref, uid) => ref.watch(aquaApiProvider).device(uid));

final alertsProvider = StreamProvider.autoDispose<List<AquaAlert>>((ref) => _poll(ref, () async {
      final list = await ref.watch(aquaApiProvider).alerts();
      // Active first, then newest first.
      list.sort((a, b) {
        if (a.active != b.active) return a.active ? -1 : 1;
        return b.raisedAt.compareTo(a.raisedAt);
      });
      return list;
    }));

typedef HistoryKey = ({String tx, bool week});

final historyProvider = FutureProvider.autoDispose.family<List<LevelPoint>, HistoryKey>((ref, k) {
  final to = DateTime.now();
  final from = to.subtract(k.week ? const Duration(days: 7) : const Duration(hours: 24));
  return ref.watch(aquaApiProvider).levels(k.tx, from, to, k.week ? '1h' : '5m');
});
