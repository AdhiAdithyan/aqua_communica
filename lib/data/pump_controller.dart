import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:uuid/uuid.dart';

import '../core/api_error.dart';
import '../core/result_texts.dart';
import 'aqua_api.dart';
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
    final api = ref.read(aquaApiProvider);
    // One key per press; dio retries reuse the same RequestOptions.
    final key = const Uuid().v4();
    state = PumpUiState(
      busy: true,
      message: cmd == 'PUMP_START' ? 'Starting…' : 'Stopping…',
    );
    try {
      final id = await _sendWithRetry(api, cmd, key);
      final deadline = DateTime.now().add(maxWait);
      while (DateTime.now().isBefore(deadline)) {
        await Future<void>.delayed(pollEvery);
        if (!ref.mounted) return;
        final CommandStatus st;
        try {
          st = await api.command(id);
        } on ApiError catch (e) {
          // A network blip says nothing about the command: ask again.
          if (e.status != null) rethrow;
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
      if (ref.mounted) state = PumpUiState(ok: false, message: resultText(11));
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

  /// One retry on a network failure, with the SAME idempotency key.
  Future<String> _sendWithRetry(AquaApi api, String cmd, String key) async {
    try {
      return await api.sendCommand(rxUid, cmd, idempotencyKey: key);
    } on ApiError catch (e) {
      if (e.status != null) rethrow;
      return api.sendCommand(rxUid, cmd, idempotencyKey: key);
    }
  }
}

final pumpProvider = NotifierProvider.autoDispose
    .family<PumpController, PumpUiState, String>(PumpController.new);
