import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../data/label_printer.dart';
import '../common/theme.dart';
import '../common/widgets.dart';

/// Finds, pairs and chooses the 2-inch printer. Pops with the chosen one.
class PrinterScreen extends ConsumerStatefulWidget {
  const PrinterScreen({super.key});

  @override
  ConsumerState<PrinterScreen> createState() => _PrinterScreenState();
}

class _PrinterScreenState extends ConsumerState<PrinterScreen> {
  List<PrinterDevice> _paired = const [];
  final _found = <String, PrinterDevice>{};
  PrinterDevice? _chosen, _pairing;
  StreamSubscription<PrinterDevice>? _search;
  bool _searching = false, _refused = false;
  String? _error;

  LabelPrinter get _printer => ref.read(labelPrinterProvider);

  @override
  void initState() {
    super.initState();
    _start();
  }

  @override
  void dispose() {
    _search?.cancel();
    super.dispose();
  }

  void _fail(Object e) {
    if (!mounted) return;
    setState(() {
      _searching = false;
      _error = e is PrinterException
          ? e.message
          : 'Could not search for printers. Please try again.';
      _refused = e is PrinterException && e.refused;
    });
  }

  Future<void> _start() async {
    setState(() {
      _searching = true;
      _refused = false;
      _error = null;
      _found.clear();
    });
    try {
      unawaited(_search?.cancel());
      await _printer.prepare();
      final paired = await _printer.paired();
      final chosen = await _printer.chosen;
      if (!mounted) return;
      setState(() {
        _paired = paired;
        _chosen = chosen;
      });
      _search = _printer.search().listen(
        (p) => setState(() => _found[p.address] = p),
        onError: _fail,
        onDone: () {
          if (mounted) setState(() => _searching = false);
        },
      );
    } catch (e) {
      _fail(e);
    }
  }

  Future<void> _choose(PrinterDevice p, {required bool paired}) async {
    if (_pairing != null) return;
    setState(() {
      _pairing = p;
      _searching = false;
      _refused = false;
      _error = null;
    });
    try {
      // Searching and connecting at the same time makes both fail.
      unawaited(_search?.cancel());
      if (!paired) await _printer.pair(p);
      await _printer.choose(p);
      if (mounted) Navigator.pop(context, p);
    } catch (e) {
      _fail(e);
      if (mounted) setState(() => _pairing = null);
    }
  }

  Widget _row(PrinterDevice p, {required bool paired}) {
    final busy = _pairing?.address == p.address;
    final chosen = paired && _chosen?.address == p.address;
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: AquaCard(
        key: Key('printer-${p.address}'),
        onTap: _pairing == null ? () => _choose(p, paired: paired) : null,
        child: Row(
          children: [
            Icon(
              p.looksLikePrinter ? Icons.print_outlined : Icons.bluetooth,
              color: Aqua.primary,
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(p.name, style: Theme.of(context).textTheme.titleSmall),
                  Text(
                    p.address,
                    style: Aqua.monoSm.copyWith(color: Aqua.onSurfaceVariant),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            Text(
              busy && !paired
                  ? 'Pairing…'
                  : chosen
                  ? 'In use'
                  : paired
                  ? 'Use'
                  : 'Pair',
              style: Theme.of(context).textTheme.labelLarge
                  ?.copyWith(color: Aqua.primary),
            ),
          ],
        ),
      ),
    );
  }

  /// Likely printers first, then by name.
  static int _order(PrinterDevice a, PrinterDevice b) =>
      a.looksLikePrinter == b.looksLikePrinter
      ? a.name.compareTo(b.name)
      : a.looksLikePrinter
      ? -1
      : 1;

  @override
  Widget build(BuildContext context) {
    final known = {for (final p in _paired) p.address};
    final paired = [..._paired]..sort(_order);
    final found =
        _found.values.where((p) => !known.contains(p.address)).toList()
          ..sort(_order);
    return PopScope(
      canPop: _pairing == null,
      child: Scaffold(
        appBar: AppBar(title: const Text('Printer')),
        body: SafeArea(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
            children: [
              const NoteBox(
                'Switch on the 2-inch printer and keep it near the phone. If '
                'the phone asks for a PIN, it is in the printer\'s manual '
                '(often 0000 or 1234).',
                icon: Icons.info_outline,
              ),
              if (_error != null) ...[
                const SizedBox(height: 12),
                NoteBox(_error!, icon: Icons.error_outline, tone: Tone.error),
                if (_refused) const OpenSettingsButton(),
              ],
              const SizedBox(height: 12),
              if (paired.isNotEmpty) ...[
                const SectionHeader('Paired'),
                for (final p in paired) _row(p, paired: true),
              ],
              const SectionHeader('Found nearby'),
              for (final p in found) _row(p, paired: false),
              if (_searching)
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: 12),
                  child: Row(
                    children: [
                      SizedBox(
                        width: 20,
                        height: 20,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      ),
                      SizedBox(width: 12),
                      Text('Searching…'),
                    ],
                  ),
                )
              else ...[
                if (found.isEmpty && _error == null && _pairing == null)
                  const Text('No other printer found.'),
                const SizedBox(height: 8),
                OutlinedButton.icon(
                  key: const Key('searchPrinters'),
                  icon: const Icon(Icons.bluetooth_searching),
                  label: const Text('Search again'),
                  onPressed: _pairing == null ? _start : null,
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
