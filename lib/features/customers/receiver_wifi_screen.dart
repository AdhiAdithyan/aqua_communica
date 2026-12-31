import 'dart:async';

import 'package:flutter_blue_plus/flutter_blue_plus.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../ble/rx_frames.dart';
import '../../ble/rx_link.dart';
import '../../ble/wifi_setup.dart';
import '../../data/providers.dart';
import '../common/theme.dart';
import '../common/widgets.dart';
import 'receiver_config_screen.dart' show isSiteReceiver;

/// Staff and the account holder: set the Receiver's Wi-Fi over Bluetooth
/// (AQRW frame, command 0x11). The server signs the frame; the app holds no
/// key. The Gateway is the other end, so its address is needed too.
class ReceiverWifiScreen extends ConsumerStatefulWidget {
  const ReceiverWifiScreen({super.key, required this.device, this.siteRxUid});
  final BluetoothDevice device;

  /// The Receiver registered at the site this screen was opened from. Null
  /// when opened from a home tab, which has no site to match against.
  final String? siteRxUid;

  @override
  ConsumerState<ReceiverWifiScreen> createState() => _ReceiverWifiScreenState();
}

class _ReceiverWifiScreenState extends ConsumerState<ReceiverWifiScreen> {
  late final RxLink _link = RxLink(widget.device);
  final _form = GlobalKey<FormState>();
  final _ssid = TextEditingController();
  final _password = TextEditingController();
  final _ip = TextEditingController();
  final _mask = TextEditingController(text: '255.255.255.0');
  final _router = TextEditingController();
  final _peerIp = TextEditingController();
  final _port = TextEditingController(text: '5005');

  StreamSubscription<void>? _lost;
  String? _rxUid, _error, _result;
  bool _connecting = true, _busy = false, _hidePassword = true;
  bool? _ok;

  @override
  void initState() {
    super.initState();
    _connect();
  }

  @override
  void dispose() {
    _lost?.cancel();
    _link.disconnect();
    for (final c in [_ssid, _password, _ip, _mask, _router, _peerIp, _port]) {
      c.dispose();
    }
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
        await _link.disconnect();
        return;
      }
      if (widget.siteRxUid != null &&
          !isSiteReceiver(widget.siteRxUid, st.rxUid)) {
        // Not this site's Receiver: do not change its Wi-Fi.
        await _link.disconnect();
        setState(() {
          _error =
              'This is not the Receiver registered at this site. Connect to '
              "the site's own Receiver.";
        });
        return;
      }
      setState(() => _rxUid = st.rxUid);
      _lost = _link.lost.listen((_) {
        if (mounted && _error == null) setState(() => _error = bleLostText);
      });
    } catch (e) {
      if (!mounted) {
        await _link.disconnect();
        return;
      }
      setState(() => _error = bleConnectError(e));
    } finally {
      if (mounted) setState(() => _connecting = false);
    }
  }

  WifiSettings _settings() => WifiSettings(
    ssid: _ssid.text,
    password: _password.text,
    ip: _ip.text.trim(),
    mask: _mask.text.trim(),
    router: _router.text.trim(),
    peerIp: _peerIp.text.trim(),
    port: int.tryParse(_port.text.trim()) ?? 0,
  );

  Future<void> _send() async {
    if (!(_form.currentState?.validate() ?? false)) return;
    final s = _settings();
    final problem = s.problem;
    if (problem != null) {
      setState(() {
        _ok = false;
        _result = problem;
      });
      return;
    }
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Send Wi-Fi settings?'),
        content: Text(
          'RX-$_rxUid will use the network "${s.ssid}" at ${s.ip}, with the '
          'Gateway at ${s.peerIp}. Check the addresses first: a wrong address '
          'can take the Receiver off the network.',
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
      final (res, peer) = await runWifiSetup(
        _link,
        ref.read(aquaApiProvider),
        s,
      );
      if (!mounted) return;
      setState(() {
        _ok = res.result == 0;
        _result = res.result == 0
            ? '${wifiResultText(0)} Gateway: $peer.'
            : wifiResultText(res.result);
        // The password is not kept once it is sent.
        if (res.result == 0) _password.clear();
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _ok = false;
        _result = e is FrameException ? e.toString() : bleErrorText(e);
      });
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  String? _required(String? v) =>
      (v == null || v.trim().isEmpty) ? 'Enter a value.' : null;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final sub = t.bodySmall?.copyWith(color: Aqua.onSurfaceVariant);
    return PopScope(
      // No leaving while the settings are sent: the result must reach the screen.
      canPop: !_busy,
      child: Scaffold(
        appBar: AppBar(
          title: AquaTitle(
            'Receiver Wi-Fi',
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
            : Form(
                key: _form,
                child: ListView(
                  padding: const EdgeInsets.all(16),
                  children: [
                    AquaCard(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Text('Wi-Fi', style: t.titleMedium),
                          const SizedBox(height: 4),
                          Text(
                            'Enter the site\'s network. The Gateway is the '
                            'other end: give its address and the same port. '
                            'The password is sent once and not stored.',
                            style: sub,
                          ),
                          const SizedBox(height: 16),
                          TextFormField(
                            key: const Key('wifiSsid'),
                            controller: _ssid,
                            decoration: const InputDecoration(
                              labelText: 'Network name',
                            ),
                            validator: _required,
                            enabled: !_busy,
                          ),
                          const SizedBox(height: 12),
                          TextFormField(
                            key: const Key('wifiPassword'),
                            controller: _password,
                            obscureText: _hidePassword,
                            decoration: InputDecoration(
                              labelText: 'Password',
                              helperText: '8 to 63 plain characters',
                              suffixIcon: IconButton(
                                tooltip: _hidePassword
                                    ? 'Show password'
                                    : 'Hide password',
                                icon: Icon(
                                  _hidePassword
                                      ? Icons.visibility
                                      : Icons.visibility_off,
                                ),
                                onPressed: () => setState(
                                  () => _hidePassword = !_hidePassword,
                                ),
                              ),
                            ),
                            validator: _required,
                            enabled: !_busy,
                          ),
                          const SizedBox(height: 12),
                          TextFormField(
                            key: const Key('wifiIp'),
                            controller: _ip,
                            keyboardType: TextInputType.number,
                            decoration: const InputDecoration(
                              labelText: 'Receiver address',
                              hintText: '192.168.1.60',
                            ),
                            validator: _required,
                            enabled: !_busy,
                          ),
                          const SizedBox(height: 12),
                          TextFormField(
                            key: const Key('wifiMask'),
                            controller: _mask,
                            keyboardType: TextInputType.number,
                            decoration: const InputDecoration(
                              labelText: 'Subnet mask',
                            ),
                            validator: _required,
                            enabled: !_busy,
                          ),
                          const SizedBox(height: 12),
                          TextFormField(
                            key: const Key('wifiRouter'),
                            controller: _router,
                            keyboardType: TextInputType.number,
                            decoration: const InputDecoration(
                              labelText: 'Router address',
                              hintText: '192.168.1.1',
                            ),
                            validator: _required,
                            enabled: !_busy,
                          ),
                          const SizedBox(height: 12),
                          TextFormField(
                            key: const Key('wifiPeerIp'),
                            controller: _peerIp,
                            keyboardType: TextInputType.number,
                            decoration: const InputDecoration(
                              labelText: 'Gateway address',
                              hintText: '192.168.1.61',
                            ),
                            validator: _required,
                            enabled: !_busy,
                          ),
                          const SizedBox(height: 12),
                          TextFormField(
                            key: const Key('wifiPort'),
                            controller: _port,
                            keyboardType: TextInputType.number,
                            decoration: const InputDecoration(
                              labelText: 'Port',
                              helperText:
                                  'The same on the Gateway, 1024 to 65535',
                            ),
                            validator: _required,
                            enabled: !_busy,
                          ),
                          const SizedBox(height: 16),
                          FilledButton(
                            key: const Key('sendWifi'),
                            onPressed: _busy ? null : _send,
                            child: const Text('Send Wi-Fi settings'),
                          ),
                          if (_result != null) ...[
                            const SizedBox(height: 12),
                            Text(
                              _result!,
                              key: const Key('wifiResult'),
                              style: t.bodyMedium?.copyWith(
                                color: _ok == null
                                    ? Aqua.onSurfaceVariant
                                    : _ok!
                                    ? Aqua.success
                                    : Aqua.error,
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                  ],
                ),
              ),
      ),
    );
  }
}
