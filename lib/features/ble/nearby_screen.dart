import 'dart:async';

import 'package:flutter_blue_plus/flutter_blue_plus.dart';
import 'package:material_ui/material_ui.dart';

import '../../ble/tx_scanner.dart';
import 'rx_control_screen.dart';

/// Scans for transmitter adverts (0x2ED0 Origin24, legacy 0x01D9) and
/// AQRX- receivers.
class NearbyScreen extends StatefulWidget {
  const NearbyScreen({super.key});

  @override
  State<NearbyScreen> createState() => _NearbyScreenState();
}

class _NearbyScreenState extends State<NearbyScreen> {
  final _found = <String, NearbyDevice>{};
  StreamSubscription<List<ScanResult>>? _sub;
  StreamSubscription<bool>? _scanSub;
  bool _scanning = false;
  String? _error;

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
      _found.clear();
    });
    try {
      if (!await FlutterBluePlus.isSupported) {
        setState(() => _error = 'Bluetooth is not available on this device.');
        return;
      }
      if (FlutterBluePlus.adapterStateNow != BluetoothAdapterState.on) {
        await FlutterBluePlus.adapterState
            .where((s) => s == BluetoothAdapterState.on)
            .first
            .timeout(const Duration(seconds: 3), onTimeout: () => throw 'Turn Bluetooth on and try again.');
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
      if (mounted) setState(() => _error = '$e');
    }
  }

  @override
  Widget build(BuildContext context) {
    final list = _found.values.toList()..sort((a, b) => b.result.rssi.compareTo(a.result.rssi));
    return Scaffold(
      appBar: AppBar(title: const Text('Nearby devices')),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _scanning ? FlutterBluePlus.stopScan : _scan,
        icon: Icon(_scanning ? Icons.stop : Icons.bluetooth_searching),
        label: Text(_scanning ? 'Stop' : 'Scan'),
      ),
      body: Column(children: [
        if (_scanning) const LinearProgressIndicator(),
        if (_error != null)
          Padding(
            padding: const EdgeInsets.all(16),
            child: Text(_error!, style: TextStyle(color: Theme.of(context).colorScheme.error)),
          ),
        Expanded(
          child: list.isEmpty
              ? const Center(
                  child: Padding(
                    padding: EdgeInsets.all(32),
                    child: Text('Stand near the tank or receiver and tap Scan.', textAlign: TextAlign.center),
                  ),
                )
              : ListView.builder(
                  padding: const EdgeInsets.only(bottom: 88),
                  itemCount: list.length,
                  itemBuilder: (_, i) => _tile(list[i]),
                ),
        ),
      ]),
    );
  }

  Widget _tile(NearbyDevice d) {
    if (d.isReceiver) {
      return ListTile(
        leading: const Icon(Icons.router),
        title: Text(d.name),
        subtitle: Text('Receiver · ${d.result.rssi} dBm'),
        trailing: const Icon(Icons.chevron_right),
        onTap: () {
          FlutterBluePlus.stopScan();
          Navigator.of(context).push(
              MaterialPageRoute<void>(builder: (_) => RxControlScreen(device: d.result.device)));
        },
      );
    }
    final r = d.record;
    if (r != null) {
      final level = r.patFault ? 'Sensor fault – check probes' : '${r.lvl} %';
      final batt = r.battV != null ? '${r.battV!.toStringAsFixed(2)} V' : (r.batt != null ? '${r.batt} %' : '—');
      return ListTile(
        leading: const Icon(Icons.sensors),
        title: Text('TX ${r.tx}'),
        subtitle: Text([
          'Level $level',
          'Inflow ${r.flow ? 'yes' : 'no'}',
          'Battery $batt',
          if (r.route.isNotEmpty) 'Route ${r.route}',
          '${d.result.rssi} dBm',
        ].join(' · ')),
      );
    }
    return ListTile(
      leading: const Icon(Icons.sensors_off),
      title: Text(d.name),
      subtitle: Text(d.legacy
          ? 'Older transmitter (0x01D9) – use the previous app to read it'
          : 'Unreadable advert: ${d.error}'),
    );
  }
}
