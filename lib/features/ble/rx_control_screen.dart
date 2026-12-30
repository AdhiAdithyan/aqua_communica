import 'dart:async';

import 'package:flutter_blue_plus/flutter_blue_plus.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../ble/rx_frames.dart';
import '../../ble/rx_link.dart';
import '../../core/result_texts.dart';
import '../../data/providers.dart';
import '../common/widgets.dart';

/// Pump START/STOP next to the Receiver over Bluetooth, with the frame
/// signed by the server. Needs internet; the app holds no key.
class RxControlScreen extends ConsumerStatefulWidget {
  const RxControlScreen({super.key, required this.device, this.siteRxUid});
  final BluetoothDevice device;

  /// The Receiver registered at the site this screen was opened from. Null
  /// when opened from a home tab, which has no site to match against.
  final String? siteRxUid;

  @override
  ConsumerState<RxControlScreen> createState() => _RxControlScreenState();
}

class _RxControlScreenState extends ConsumerState<RxControlScreen> {
  late final RxLink _link = RxLink(widget.device);
  StreamSubscription<void>? _lost;
  RxStatus? _st;
  StreamSubscription<RxStatus>? _sub;
  bool _connecting = true, _busy = false;
  String? _error, _result;
  bool? _ok;

  @override
  void initState() {
    super.initState();
    _connect();
  }

  @override
  void dispose() {
    _lost?.cancel();
    _sub?.cancel();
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
    // Reconnect after a lost link: the old status listener goes too.
    await _sub?.cancel();
    _sub = null;
    try {
      await _link.connect();
      final st = await _link.readStatus();
      // Left the screen meanwhile: dispose already ran, so do not subscribe.
      if (!mounted) {
        // Left the screen while connecting: dispose ran before the link was
        // up, so drop it now.
        await _link.disconnect();
        return;
      }
      if (widget.siteRxUid != null && st.rxUid != widget.siteRxUid) {
        // Not this site's Receiver: no pump command is sent to it.
        await _link.disconnect();
        setState(() {
          _error =
              'This is not the Receiver registered at this site. Connect to '
              "the site's own Receiver.";
        });
        return;
      }
      _sub = _link.statusUpdates.listen((s) {
        if (mounted) setState(() => _st = s);
      }, onError: (_) {});
      setState(() => _st = st);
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

  Future<void> _pump(int cmd) async {
    setState(() {
      _busy = true;
      _result = null;
    });
    try {
      final (res, st) = await _link.pump(ref.read(aquaApiProvider), cmd);
      if (!mounted) return;
      final unsupported = cmd == RxCmd.restart && isRestartUnsupported(res);
      setState(() {
        _st = st;
        _ok = !unsupported && res.result == 0;
        _result = unsupported
            ? 'This Receiver does not support restart. Update its firmware '
                  'to 1.2.1 or later.'
            : receiverResultText(res.result, cmd: cmd);
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _ok = false;
        _result = bleErrorText(e);
      });
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    final st = _st;
    // Restart is for the writer roles (canEditSites); the server refuses others.
    final canRestart =
        ref.watch(currentUserProvider)?.role.canEditSites ?? false;
    return Scaffold(
      appBar: AppBar(
        title: Text(
          widget.device.platformName,
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
        ),
      ),
      body: _connecting
          ? const Center(child: CircularProgressIndicator())
          : _error != null
          ? ErrorView(_error!, onRetry: _connect, retryLabel: 'Reconnect')
          : ListView(
              padding: const EdgeInsets.all(16),
              children: [
                if (st != null)
                  Card(
                    child: Column(
                      children: [
                        ListTile(
                          title: const Text('Receiver'),
                          trailing: Text(
                            st.rxUid == '00000000'
                                ? 'not configured'
                                : st.rxUid,
                          ),
                        ),
                        ListTile(
                          title: const Text('State'),
                          trailing: Text(st.state),
                        ),
                        ListTile(
                          title: const Text('Level'),
                          trailing: Text(
                            st.pumpRunning || st.pumpStopping
                                // The relays show the pump pattern then, not the tank.
                                ? 'Not available while the pump is being switched'
                                : st.level == null
                                ? 'No data'
                                : '${st.level} %',
                            style: TextStyle(
                              color: st.level == null ? Colors.grey : null,
                            ),
                          ),
                        ),
                        if (st.fresh)
                          ListTile(
                            title: const Text('Inflow'),
                            trailing: Text(st.flow ? 'Yes' : 'No'),
                          ),
                        ListTile(
                          title: const Text('Pump'),
                          trailing: Text(
                            st.pumpRunning
                                ? 'RUNNING ${mmss(st.pumpLeftS)}'
                                : st.pumpStopping
                                ? 'STOPPING (stop hold)'
                                : 'IDLE',
                          ),
                        ),
                        ListTile(
                          title: const Text('Transmitter'),
                          trailing: Text(st.txUid),
                        ),
                        ListTile(
                          title: const Text('Data age'),
                          trailing: Text(
                            st.dataAgeS == null
                                ? 'none since start'
                                : '${st.dataAgeS} s',
                          ),
                        ),
                      ],
                    ),
                  ),
                const SizedBox(height: 16),
                Row(
                  children: [
                    Expanded(
                      child: FilledButton.icon(
                        icon: const Icon(Icons.play_arrow),
                        label: const Text('START'),
                        // Not disabled for stop hold or a full tank: the
                        // Receiver's answer is shown instead.
                        onPressed: _busy || st == null || !st.fresh
                            ? null
                            : () => _pump(RxCmd.pumpStart),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: OutlinedButton.icon(
                        icon: const Icon(Icons.stop),
                        label: const Text('STOP'),
                        onPressed: _busy || st == null
                            ? null
                            : () => _pump(RxCmd.pumpStop),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                // Writer roles only (the server answers 403 to others). The
                // Receiver may restart before it answers (firmware 1.2.1+).
                if (canRestart)
                  OutlinedButton.icon(
                    icon: const Icon(Icons.restart_alt),
                    label: const Text('RESTART RECEIVER'),
                    onPressed: _busy || st == null
                        ? null
                        : () => _pump(RxCmd.restart),
                  ),
                const SizedBox(height: 12),
                if (_busy) const LinearProgressIndicator(),
                if (_result != null)
                  ListTile(
                    leading: Icon(
                      _ok == true ? Icons.check_circle : Icons.error,
                      color: _ok == true ? Colors.green : t.colorScheme.error,
                    ),
                    title: Text(_result!),
                  ),
                const SizedBox(height: 8),
                Text(
                  'Bluetooth control needs an internet connection: the server signs each command.',
                  style: t.textTheme.bodySmall,
                ),
              ],
            ),
    );
  }
}
