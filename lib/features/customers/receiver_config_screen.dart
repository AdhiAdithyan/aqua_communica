import 'dart:async';

import 'package:flutter_blue_plus/flutter_blue_plus.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../ble/rx_config.dart';
import '../../ble/rx_frames.dart';
import '../../ble/rx_link.dart';
import '../../ble/rx_profile.dart';
import '../../core/result_texts.dart';
import '../../data/providers.dart';
import '../common/theme.dart';
import '../common/widgets.dart';

/// True when the connected Receiver [connected] is the one registered at the
/// site ([siteRxUid]). Only asked when a site was given; a site with no
/// Receiver (null) matches nothing.
bool isSiteReceiver(String? siteRxUid, String? connected) =>
    siteRxUid != null && connected == siteRxUid;

/// Staff and the account holder: set the Receiver's pump mode over Bluetooth
/// (AQRC CONFIG 0x03).
/// The server signs the frame; the app holds no key.
class ReceiverConfigScreen extends ConsumerStatefulWidget {
  const ReceiverConfigScreen({super.key, required this.device, this.siteRxUid});
  final BluetoothDevice device;

  /// The Receiver registered at the site this screen was opened from. Null
  /// when opened from a home tab, which has no site to match against.
  final String? siteRxUid;

  @override
  ConsumerState<ReceiverConfigScreen> createState() =>
      _ReceiverConfigScreenState();
}

class _ReceiverConfigScreenState extends ConsumerState<ReceiverConfigScreen> {
  late final RxLink _link = RxLink(widget.device);
  StreamSubscription<void>? _lost;
  String? _rxUid, _error, _result;
  bool _connecting = true, _busy = false;
  bool? _ok;
  RxConfig _c = const RxConfig();

  /// True once [_c] holds the receiver's own settings, not defaults.
  bool _fromReceiver = false;

  /// The Receiver's run limit (minutes) from its profile; null when not read.
  int? _runLimit;
  String? _limitResult;
  bool? _limitOk;

  /// A run limit was stored and waits for a restart to become active.
  bool _restartPending = false;

  /// The Receiver restarted: the link is gone, reconnect to read it again.
  bool _needReconnect = false;

  @override
  void initState() {
    super.initState();
    _connect();
  }

  @override
  void dispose() {
    _lost?.cancel();
    _link.disconnect();
    super.dispose();
  }

  Future<void> _connect() async {
    setState(() {
      _connecting = true;
      _error = null;
    });
    await _lost?.cancel();
    _lost = null;
    try {
      await _link.connect();
      final st = await _link.readStatus();
      if (!mounted) {
        // Left the screen while connecting: dispose ran before the link was
        // up, so drop it now.
        await _link.disconnect();
        return;
      }
      if (widget.siteRxUid != null &&
          !isSiteReceiver(widget.siteRxUid, st.rxUid)) {
        // Not this site's Receiver: do not read or change its settings.
        await _link.disconnect();
        setState(() {
          _error =
              'This is not the Receiver registered at this site. Connect to '
              "the site's own Receiver.";
        });
        return;
      }
      RxConfig? current;
      int? limit;
      try {
        final p = await _link.readProfileBytes();
        current = p == null ? null : RxConfig.fromProfile(p);
        limit = p == null ? null : runLimitFromProfile(p);
      } catch (_) {
        current = null; // shown as defaults, with a warning
        limit = null;
      }
      if (!mounted) {
        await _link.disconnect();
        return;
      }
      setState(() {
        _rxUid = st.rxUid;
        if (current != null) _c = current;
        _fromReceiver = current != null;
        _runLimit = limit;
      });
      _lost = _link.lost.listen((_) {
        if (mounted && _error == null) setState(() => _error = bleLostText);
      });
    } catch (e) {
      if (!mounted) {
        // Left while connecting: dispose ran before the link was up, so
        // make sure it is closed (a no-op when it never connected).
        await _link.disconnect();
        return;
      }
      setState(() => _error = bleConnectError(e));
    } finally {
      if (mounted) setState(() => _connecting = false);
    }
  }

  Future<void> _send() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Send to receiver?'),
        content: Text(
          'RX-$_rxUid: start-hold ${_c.startHold ? 'on' : 'off'}, '
          'stop-until-start ${_c.stopUntilStart ? 'on' : 'off'}, '
          'pulse ${_c.pulseS} s.'
          '${_fromReceiver ? '\n\nThe values come from the receiver\'s stored profile and can be older than the last save.' : '\n\nThe receiver\'s current settings could '
                    'not be read: these are defaults, not the receiver\'s.'}',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Send'),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    setState(() {
      _busy = true;
      _result = 'Sending…';
      _ok = null;
    });
    try {
      final (res, back) = await runRxConfig(
        _link,
        ref.read(aquaApiProvider),
        _c,
      );
      if (!mounted) return;
      setState(() {
        if (res.result == 0 && back != null) {
          // The receiver's read-back is now its real setting.
          _c = back;
          _fromReceiver = true;
        }
        _ok = res.result == 0;
        _result = res.result == 0 && back != null
            ? 'Saved on the receiver: pulse ${back.pulseS} s.'
            : receiverResultText(res.result, settings: true);
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _ok = false;
        _result = e is RxConfigMismatch ? e.toString() : bleErrorText(e);
      });
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  /// Writes the site's saved run limit to the Receiver (profile, AQRP).
  Future<void> _sendRunLimit() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Write run limit to receiver?'),
        content: const Text(
          'The site\'s saved pump run limit is stored on the receiver. It '
          'becomes active after the receiver restarts. The pump keeps the old '
          'limit until then. The pump mode and starter pulse shown on this screen '
          'are written with it.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Write'),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    setState(() {
      _busy = true;
      _limitResult = 'Sending…';
      _limitOk = null;
    });
    try {
      final res = await runRxProfile(
        _link,
        ref.read(aquaApiProvider),
        pump: _c,
      );
      if (!mounted) return;
      setState(() {
        if (res.result == 0) {
          _restartPending = true;
          _limitOk = true;
          _limitResult =
              'Stored on the receiver. It takes effect after a restart: '
              'restart it now, or power-cycle the receiver. The pump keeps '
              'the old limit until then.';
        } else {
          _limitOk = false;
          _limitResult = receiverResultText(res.result, settings: true);
        }
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _limitOk = false;
        _limitResult = bleErrorText(e);
      });
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  /// Restarts the Receiver so the stored run limit becomes active.
  Future<void> _restartReceiver() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Restart receiver now?'),
        content: const Text(
          'The receiver restarts about a second after it answers. The '
          'Bluetooth link drops; reconnect afterwards.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Restart'),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    // The restart drops the link on purpose: do not report it as a loss.
    await _lost?.cancel();
    _lost = null;
    setState(() {
      _busy = true;
      _limitResult = 'Restarting…';
      _limitOk = null;
    });
    try {
      final res = await restartRxReceiver(_link, ref.read(aquaApiProvider));
      if (!mounted) return;
      setState(() {
        if (res.result == 0) {
          _restartPending = false;
          _needReconnect = true;
          _limitOk = true;
          _limitResult =
              'Restarting the receiver. Wait a few seconds, then reconnect '
              'to read the active limit.';
        } else {
          _limitOk = false;
          _limitResult = receiverResultText(res.result, cmd: RxCmd.restart);
        }
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _limitOk = false;
        _limitResult = bleErrorText(e);
      });
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final sub = t.bodySmall?.copyWith(color: Aqua.onSurfaceVariant);
    return PopScope(
      // No leaving while a change is sent: the result must reach the screen.
      canPop: !_busy,
      child: Scaffold(
        appBar: AppBar(
          title: AquaTitle(
            'Receiver settings',
            subtitle: _rxUid == null
                ? widget.device.platformName
                : _rxUid == '00000000'
                ? '${widget.device.platformName} - not configured'
                : 'RX-$_rxUid',
            mark: false,
          ),
        ),
        body: _connecting
            ? const Center(child: CircularProgressIndicator())
            : _error != null
            ? ErrorView(_error!, onRetry: _connect, retryLabel: 'Reconnect')
            : ListView(
                padding: const EdgeInsets.all(16),
                children: [
                  AquaCard(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Text('Pump mode', style: t.titleMedium),
                        const SizedBox(height: 4),
                        Text(
                          'Match the customer\'s starter panel. '
                          'The receiver reads the values back after saving.',
                          style: sub,
                        ),
                        if (!_fromReceiver) ...[
                          const SizedBox(height: 12),
                          const NoteBox(
                            'Could not read the receiver\'s current settings. '
                            'The values below are defaults, not the '
                            'receiver\'s: check each one before sending.',
                            icon: Icons.warning_amber_rounded,
                            tone: Tone.warning,
                          ),
                        ],
                        if (_fromReceiver) ...[
                          const SizedBox(height: 12),
                          const NoteBox(
                            'These values come from the receiver\'s stored '
                            'profile. It can show older settings than the last '
                            'save.',
                            icon: Icons.info_outline,
                          ),
                        ],
                        SwitchListTile(
                          contentPadding: EdgeInsets.zero,
                          title: const Text('Start-hold'),
                          subtitle: const Text(
                            'Keep the start contact closed while the pump runs',
                          ),
                          value: _c.startHold,
                          onChanged: _busy
                              ? null
                              : (v) => setState(
                                  () => _c = RxConfig(
                                    startHold: v,
                                    stopUntilStart: _c.stopUntilStart,
                                    pulseS: _c.pulseS,
                                  ),
                                ),
                        ),
                        SwitchListTile(
                          contentPadding: EdgeInsets.zero,
                          title: const Text('Stop-until-start'),
                          subtitle: const Text(
                            'Keep the stop contact closed until the next start',
                          ),
                          value: _c.stopUntilStart,
                          onChanged: _busy
                              ? null
                              : (v) => setState(
                                  () => _c = RxConfig(
                                    startHold: _c.startHold,
                                    stopUntilStart: v,
                                    pulseS: _c.pulseS,
                                  ),
                                ),
                        ),
                        const SizedBox(height: 8),
                        FieldLabel(
                          'Starter pulse',
                          trailing: Text('${_c.pulseS} s', style: Aqua.monoSm),
                        ),
                        Slider(
                          value: _c.pulseS.toDouble(),
                          min: 1,
                          max: 10,
                          divisions: 9,
                          label: '${_c.pulseS} s',
                          onChanged: _busy
                              ? null
                              : (v) => setState(
                                  () => _c = RxConfig(
                                    startHold: _c.startHold,
                                    stopUntilStart: _c.stopUntilStart,
                                    pulseS: v.round(),
                                  ),
                                ),
                        ),
                        const SizedBox(height: 8),
                        FilledButton.icon(
                          onPressed: _busy ? null : _send,
                          icon: const Icon(Icons.bluetooth),
                          label: const Text('Send to receiver'),
                        ),
                        if (_result != null) ...[
                          const SizedBox(height: 12),
                          NoteBox(
                            _result!,
                            icon: _ok == null
                                ? Icons.sync
                                : _ok!
                                ? Icons.check_circle_outline
                                : Icons.error_outline,
                            tone: _ok == null
                                ? Tone.neutral
                                : _ok!
                                ? Tone.success
                                : Tone.error,
                          ),
                        ],
                      ],
                    ),
                  ),
                  if (widget.siteRxUid != null && _rxUid != null) ...[
                    const SizedBox(height: 12),
                    AquaCard(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Text('Pump run limit', style: t.titleMedium),
                          const SizedBox(height: 4),
                          Text(
                            'Writes the site\'s saved limit to the receiver. '
                            'Save the limit in the site settings first.',
                            style: sub,
                          ),
                          const SizedBox(height: 8),
                          Text(
                            'On the receiver: '
                            '${_runLimit == null ? 'not read' : '$_runLimit min'}',
                            key: const Key('receiverRunLimit'),
                            style: t.bodyMedium,
                          ),
                          const SizedBox(height: 8),
                          FilledButton.icon(
                            key: const Key('writeRunLimit'),
                            onPressed: _busy || _needReconnect
                                ? null
                                : _sendRunLimit,
                            icon: const Icon(Icons.bluetooth),
                            label: const Text('Write site limit to receiver'),
                          ),
                          if (_restartPending) ...[
                            const SizedBox(height: 8),
                            OutlinedButton.icon(
                              key: const Key('restartReceiver'),
                              onPressed: _busy ? null : _restartReceiver,
                              icon: const Icon(Icons.restart_alt),
                              label: const Text('Restart receiver now'),
                            ),
                          ],
                          if (_needReconnect) ...[
                            const SizedBox(height: 8),
                            OutlinedButton.icon(
                              key: const Key('reconnectReceiver'),
                              onPressed: _busy
                                  ? null
                                  : () {
                                      setState(() => _needReconnect = false);
                                      _connect();
                                    },
                              icon: const Icon(Icons.bluetooth_searching),
                              label: const Text('Reconnect'),
                            ),
                          ],
                          if (_limitResult != null) ...[
                            const SizedBox(height: 12),
                            NoteBox(
                              _limitResult!,
                              icon: _limitOk == null
                                  ? Icons.sync
                                  : _limitOk!
                                  ? Icons.check_circle_outline
                                  : Icons.error_outline,
                              tone: _limitOk == null
                                  ? Tone.neutral
                                  : _limitOk!
                                  ? Tone.success
                                  : Tone.error,
                            ),
                          ],
                        ],
                      ),
                    ),
                  ],
                  const SizedBox(height: 12),
                  const NoteBox(
                    'Stay next to the receiver until the result shows. '
                    'Internet is needed: the server signs every change.',
                    icon: Icons.info_outline,
                  ),
                ],
              ),
      ),
    );
  }
}
