import 'dart:async';

import 'package:flutter_blue_plus/flutter_blue_plus.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../ble/tx_scanner.dart';
import '../../data/providers.dart';
import '../common/theme.dart';
import '../common/widgets.dart';
import '../customers/receiver_config_screen.dart';
import '../customers/receiver_wifi_screen.dart';
import 'rx_control_screen.dart';

/// Scans for transmitter adverts (0x2ED0 Origin24, legacy 0x01D9) and
/// AQRX- and AQUA-RX receivers.
class NearbyScreen extends ConsumerStatefulWidget {
  const NearbyScreen({super.key, this.standalone = false, this.siteRxUid});

  /// Pushed from a site (back arrow, no brand mark) rather than a home tab.
  final bool standalone;

  /// The site's registered Receiver uid, passed on to the config screen.
  final String? siteRxUid;

  @override
  ConsumerState<NearbyScreen> createState() => _NearbyScreenState();
}

class _NearbyScreenState extends ConsumerState<NearbyScreen> {
  final _found = <String, NearbyDevice>{};
  StreamSubscription<List<ScanResult>>? _sub;
  StreamSubscription<bool>? _scanSub;
  bool _scanning = false;
  String? _error;
  bool _refused = false;

  @override
  void initState() {
    super.initState();
    _scanSub = FlutterBluePlus.isScanning.listen((s) {
      if (mounted) setState(() => _scanning = s);
    });
  }

  @override
  void dispose() {
    _sub?.cancel();
    _scanSub?.cancel();
    FlutterBluePlus.stopScan();
    super.dispose();
  }

  Future<void> _scan() async {
    setState(() {
      _error = null;
      _refused = false;
      _found.clear();
    });
    try {
      if (!await FlutterBluePlus.isSupported) {
        setState(() => _error = 'Bluetooth is not available on this device.');
        return;
      }
      // iPhone: the user refused Bluetooth.
      if (FlutterBluePlus.adapterStateNow ==
          BluetoothAdapterState.unauthorized) {
        throw 'Bluetooth permission refused';
      }
      if (FlutterBluePlus.adapterStateNow != BluetoothAdapterState.on) {
        await FlutterBluePlus.adapterState
            .where((s) => s == BluetoothAdapterState.on)
            .first
            .timeout(
              const Duration(seconds: 3),
              onTimeout: () => throw 'Turn Bluetooth on and try again.',
            );
      }
      _sub?.cancel();
      _sub = FlutterBluePlus.onScanResults.listen((rs) {
        var changed = false;
        for (final r in rs) {
          final d = classify(r);
          if (d != null) {
            _found[d.id] = d;
            changed = true;
          }
        }
        if (changed && mounted) setState(() {});
      });
      await FlutterBluePlus.startScan(
        timeout: const Duration(seconds: 20),
        continuousUpdates: true,
        androidUsesFineLocation: false,
      );
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = scanErrorText(e);
        _refused = isPermissionError(e);
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final list = _found.values.toList()
      ..sort((a, b) => b.result.rssi.compareTo(a.result.rssi));
    return Scaffold(
      appBar: AppBar(
        title: AquaTitle(
          'Nearby devices',
          subtitle: 'Bluetooth · transmitters and receivers',
          mark: !widget.standalone,
        ),
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _scanning ? FlutterBluePlus.stopScan : _scan,
        icon: Icon(_scanning ? Icons.stop_rounded : Icons.bluetooth_searching),
        label: Text(_scanning ? 'Stop' : 'Scan'),
      ),
      body: Column(
        children: [
          if (_scanning) const LinearProgressIndicator(minHeight: 3),
          if (_error != null)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
              child: NoteBox(
                _error!,
                icon: Icons.bluetooth_disabled,
                tone: Tone.error,
              ),
            ),
          if (_refused) const OpenSettingsButton(),
          Expanded(
            child: list.isEmpty
                ? Center(
                    child: Padding(
                      padding: const EdgeInsets.all(32),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const IconTile(Icons.bluetooth_searching, size: 64),
                          const SizedBox(height: 16),
                          Text(
                            _scanning ? 'Looking for AQUA devices…' : 'Stand near the tank or receiver and tap Scan.',
                            textAlign: TextAlign.center,
                            style: t.bodyMedium?.copyWith(
                              color: Aqua.onSurfaceVariant,
                            ),
                          ),
                        ],
                      ),
                    ),
                  )
                : ListView(
                    padding: const EdgeInsets.fromLTRB(16, 12, 16, 96),
                    children: [
                      SectionHeader(
                        'Found',
                        trailing:
                            '${list.length} ${list.length == 1 ? 'device' : 'devices'}',
                      ),
                      Card(
                        clipBehavior: Clip.antiAlias,
                        child: Column(
                          children: [
                            for (final (i, d) in list.indexed) ...[
                              if (i > 0) const Divider(),
                              _tile(d),
                            ],
                          ],
                        ),
                      ),
                    ],
                  ),
          ),
        ],
      ),
    );
  }

  Widget _signal(int rssi) => Text(
    '$rssi dBm',
    style: Aqua.monoSm.copyWith(color: Aqua.onSurfaceVariant),
  );

  Widget _tile(NearbyDevice d) {
    final t = Theme.of(context).textTheme;
    final sub = t.bodySmall?.copyWith(color: Aqua.onSurfaceVariant);
    if (d.isReceiver) {
      // Production sees Receivers but may not control pumps.
      final control =
          ref.read(currentUserProvider)?.role.canControlPumps ?? false;
      return ListTile(
        leading: const IconTile(Icons.memory),
        title: Text(d.name, style: t.titleMedium),
        subtitle: Text('Receiver · ${d.result.rssi} dBm', style: sub),
        trailing: control
            ? const Icon(Icons.chevron_right, color: Aqua.outline)
            : null,
        onTap: !control
            ? null
            : () async {
                FlutterBluePlus.stopScan();
                final device = d.result.device;
                // Staff and the account holder may also set the Receiver's pump
                // mode; family members only control the pump.
                final staff =
                    ref.read(currentUserProvider)?.role.canEditSites ?? false;
                final choice = staff
                    ? await showModalBottomSheet<String>(
                        context: context,
                        builder: (ctx) => SafeArea(
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              ListTile(
                                leading: const Icon(Icons.power_settings_new),
                                title: const Text('Pump control'),
                                subtitle: const Text('Start or stop the pump'),
                                onTap: () => Navigator.pop(ctx, 'control'),
                              ),
                              ListTile(
                                leading: const Icon(Icons.tune),
                                title: const Text('Receiver settings'),
                                subtitle: const Text(
                                  'Start-hold, stop-until-start, starter pulse',
                                ),
                                onTap: () => Navigator.pop(ctx, 'settings'),
                              ),
                              ListTile(
                                leading: const Icon(Icons.wifi),
                                title: const Text('Receiver Wi-Fi'),
                                subtitle: const Text(
                                  'Network name, password and addresses',
                                ),
                                onTap: () => Navigator.pop(ctx, 'wifi'),
                              ),
                            ],
                          ),
                        ),
                      )
                    : 'control';
                if (choice == null || !mounted) return;
                Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) => choice == 'settings'
                        ? ReceiverConfigScreen(
                            device: device,
                            siteRxUid: widget.siteRxUid,
                          )
                        : choice == 'wifi'
                        ? ReceiverWifiScreen(
                            device: device,
                            siteRxUid: widget.siteRxUid,
                          )
                        : RxControlScreen(
                            device: device,
                            siteRxUid: widget.siteRxUid,
                          ),
                  ),
                );
              },
      );
    }
    final r = d.record;
    if (r != null) {
      final level = r.patFault ? 'Sensor fault – check probes' : '${r.lvl} %';
      final batt = r.battV != null
          ? '${r.battV!.toStringAsFixed(2)} V'
          : (r.batt != null ? '${r.batt} %' : '—');
      return ListTile(
        leading: const IconTile(Icons.sensors),
        title: Text(
          'TX ${r.tx}',
          style: Aqua.monoMd.copyWith(fontWeight: FontWeight.w600),
        ),
        subtitle: Text(
          [
            'Level $level',
            'Inflow ${r.flow ? 'yes' : 'no'}',
            'Battery $batt',
            if (r.route.isNotEmpty) 'Route ${r.route}',
          ].join(' · '),
          style: sub,
        ),
        trailing: _signal(d.result.rssi),
      );
    }
    return ListTile(
      leading: const IconTile(Icons.sensors_off, color: Aqua.outline),
      title: Text(d.name, style: t.titleMedium),
      subtitle: Text(
        d.legacy
            ? 'Older transmitter (0x01D9) – use the previous app to read it'
            : 'Unreadable advert: ${d.error}',
        style: sub,
      ),
      trailing: _signal(d.result.rssi),
    );
  }
}
