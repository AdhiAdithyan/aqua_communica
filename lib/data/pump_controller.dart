import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:uuid/uuid.dart';

import '../core/api_error.dart';
import '../core/result_texts.dart';
import 'models.dart';
import 'providers.dart';

class PumpUiState {
  const PumpUiState({this.busy = false, this.message, this.ok, this.leftS});
  final bool busy;
  final String? message;
  final bool? ok;
  final int? leftS;
}

/// Internet pump control: POST command with an Idempotency-Key, then poll
/// GET /commands/{id} every 2 s until DONE or EXPIRED, at most 70 s.
class PumpController extends Notifier<PumpUiState> {
  PumpController(this.rxUid);
  final String rxUid;

  static const pollEvery = Duration(seconds: 2);
  static const maxWait = Duration(seconds: 70);

  @override
  PumpUiState build() => const PumpUiState();

  Future<void> send(String cmd) async {
    if (state.busy) return;
    // The screen hides the buttons from roles without pump rights; this also
    // stops a call that bypasses the screen (production cannot control pumps).
    final user = ref.read(currentUserProvider);
    if (user == null || !user.role.canControlPumps) {
      state = const PumpUiState(
        ok: false,
        message: 'This account cannot control pumps.',
      );
      return;
    }
    final api = ref.read(aquaApiProvider);
    // One key per press; dio retries reuse the same RequestOptions.
    final key = const Uuid().v4();
    state = PumpUiState(
      busy: true,
      message: cmd == 'PUMP_START' ? 'Starting…' : 'Stopping…',
    );
    try {
      // The deadline covers the POST too: its HTTP retries count toward 70 s.
      final deadline = DateTime.now().add(maxWait);
      // The HTTP client retries a dropped request with the same key.
      final id = await api.sendCommand(rxUid, cmd, idempotencyKey: key);
      while (DateTime.now().isBefore(deadline)) {
        await Future<void>.delayed(pollEvery);
        if (!ref.mounted) return;
        // One poll (with its HTTP retries) must not run past the deadline.
        final left = deadline.difference(DateTime.now());
        if (left <= Duration.zero) break;
        final CommandStatus st;
        try {
          st = await api.command(id).timeout(left);
        } on TimeoutException {
          break;
        } on ApiError catch (e) {
          // The screen may have closed while the request was out.
          if (!ref.mounted) return;
          // The command was accepted; a weak connection or a busy gateway
          // must not report it as failed. Keep asking until the deadline.
          // Only a refusal (401 session, 403 not allowed) ends the poll.
          if (e.status == 401 || e.status == 403) rethrow;
          state = const PumpUiState(
            busy: true,
            message: 'Waiting for the connection…',
          );
          continue;
        }
        if (!ref.mounted) return;
        if (st.state == CommandState.sent) continue;
        final res = st.state == CommandState.expired ? 11 : (st.res ?? 11);
        state = PumpUiState(
          ok: res == 0,
          message: resultText(res),
          leftS: st.leftS,
        );
        return;
      }
      if (!ref.mounted) return;
      state = const PumpUiState(
        ok: false,
        message:
            'No answer in time. Check the pump status before trying again.',
      );
    } catch (e) {
      // Any failure, also an unexpected reply, must end the busy state.
      if (ref.mounted) {
        state = PumpUiState(
          ok: false,
          message: e is ApiError ? e.message : 'Something went wrong: $e',
        );
      }
    } finally {
      if (ref.mounted) ref.invalidate(levelProvider);
    }
  }
}

final pumpProvider = NotifierProvider.autoDispose
    .family<PumpController, PumpUiState, String>(PumpController.new);
