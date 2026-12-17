import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../ble/device_activation.dart' show CreatedDevice;
import '../../data/given_devices.dart';
import '../../data/label_printer.dart';
import '../common/theme.dart';
import '../common/widgets.dart';
import 'printer_screen.dart';

/// The details of a finished device, as on its printout.
class DeviceDetails extends StatelessWidget {
  const DeviceDetails(this.device, {super.key});
  final GivenDevice device;

  @override
  Widget build(BuildContext context) {
    final rows = _Rows(deviceRows(device));
    final previous = device.previous;
    if (previous == null) return rows;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SectionHeader('Current details'),
        rows,
        const SectionHeader('Previous details'),
        IdentityDetails(previous),
      ],
    );
  }
}

/// The details of an identity that is not, or not yet, a finished device's.
class IdentityDetails extends StatelessWidget {
  const IdentityDetails(this.identity, {super.key});
  final CreatedDevice identity;

  @override
  Widget build(BuildContext context) => _Rows(identityRows(identity));
}

class _Rows extends StatelessWidget {
  const _Rows(this.rows);
  final List<(String, String)> rows;

  @override
  Widget build(BuildContext context) => Column(
    children: [
      for (final (title, value) in rows)
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 4),
          child: Row(
            children: [
              Text(title),
              const SizedBox(width: 12),
              Expanded(
                child: SelectableText(
                  value,
                  textAlign: TextAlign.end,
                  style: Aqua.monoSm,
                ),
              ),
            ],
          ),
        ),
    ],
  );
}

/// Prints the 2-inch label of [device]; asks for the printer the first time.
class PrintLabel extends ConsumerStatefulWidget {
  const PrintLabel(this.device, {super.key});
  final GivenDevice device;

  @override
  ConsumerState<PrintLabel> createState() => _PrintLabelState();
}

class _PrintLabelState extends ConsumerState<PrintLabel> {
  bool _busy = false;
  String? _sentTo, _error;

  Future<void> _print({bool choose = false}) async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _sentTo = _error = null;
    });
    final printer = ref.read(labelPrinterProvider);
    try {
      var p = choose ? null : await printer.chosen;
      if (p == null) {
        if (!mounted) return;
        p = await Navigator.of(context).push<PrinterDevice>(
          MaterialPageRoute<PrinterDevice>(
            builder: (_) => const PrinterScreen(),
          ),
        );
        if (p == null) return;
      }
      await printer.send(p, labelBytes(widget.device));
      if (mounted) setState(() => _sentTo = p!.name);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e is PrinterException
            ? e.message
            : 'The label could not be printed. Please try again.';
      });
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (!ref.watch(labelPrinterProvider).supported) {
      return const NoteBox(
        'Printing works on Android phones only.',
        icon: Icons.print_disabled_outlined,
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (_error != null) ...[
          NoteBox(_error!, icon: Icons.error_outline, tone: Tone.error),
          const SizedBox(height: 8),
        ],
        if (_sentTo != null) ...[
          NoteBox(
            'Sent to $_sentTo.',
            icon: Icons.print_outlined,
            tone: Tone.success,
          ),
          const SizedBox(height: 8),
        ],
        OutlinedButton.icon(
          key: const Key('printLabel'),
          icon: const Icon(Icons.print_outlined),
          label: Text(
            _busy
                ? 'Printing…'
                : _sentTo == null
                ? 'Print label'
                : 'Print again',
          ),
          onPressed: _busy ? null : _print,
        ),
        TextButton(
          onPressed: _busy ? null : () => _print(choose: true),
          child: const Text('Print on another printer'),
        ),
      ],
    );
  }
}
