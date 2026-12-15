import 'package:file_picker/file_picker.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/api_error.dart';
import '../../data/auth_repository.dart';
import '../../data/device_import.dart';
import '../../data/providers.dart';
import '../common/theme.dart';
import '../common/widgets.dart';

enum _Status { sending, done, failed }

/// Production: register many devices from a CSV or Excel sheet.
/// Rows are checked first, then sent one by one to
/// POST /AQUACOMMUNICA/apk-1/register-device/.
class ImportDevicesScreen extends ConsumerStatefulWidget {
  const ImportDevicesScreen({super.key, this.initial, this.fileName});

  /// Pre-parsed rows (tests); otherwise the user picks a file.
  final ImportResult? initial;
  final String? fileName;

  @override
  ConsumerState<ImportDevicesScreen> createState() =>
      _ImportDevicesScreenState();
}

class _ImportDevicesScreenState extends ConsumerState<ImportDevicesScreen> {
  ImportResult? _parsed;
  String? _fileName;
  final _status = <int, _Status>{};
  final _result = <int, String>{};
  bool _running = false;

  @override
  void initState() {
    super.initState();
    _parsed = widget.initial;
    _fileName = widget.fileName;
  }

  Future<void> _pick() async {
    final f = await FilePicker.pickFile(
      dialogTitle: 'Choose a device sheet',
      type: FileType.custom,
      allowedExtensions: const ['csv', 'xlsx'],
    );
    if (f == null) return;
    final bytes = await f.readAsBytes();
    if (!mounted) return;
    setState(() {
      _fileName = f.name;
      _parsed = parseDeviceFile(f.name, bytes);
      _status.clear();
      _result.clear();
    });
  }

  Future<void> _registerAll() async {
    final rows = _parsed!.rows
        .where((r) => r.valid && _status[r.line] != _Status.done)
        .toList();
    setState(() => _running = true);
    final repo = ref.read(authRepositoryProvider);
    final session = ref.read(authProvider);
    try {
      for (final r in rows) {
        // Stop when the screen is gone or the session changed (logout or
        // expiry: every further row would fail with 401).
        if (!mounted || !identical(ref.read(authProvider), session)) return;
        setState(() => _status[r.line] = _Status.sending);
        try {
          final d = await repo.registerDevice(
            uuid: r.uuid,
            uid32: r.deviceUid,
            serialNumber: r.serialNumber,
            secretCode: r.secretCode,
            deviceType: r.deviceType,
          );
          _status[r.line] = _Status.done;
          _result[r.line] = 'Registered · id ${d.id}';
        } on ApiError catch (e) {
          if (e.status == 401) {
            // Session ended: leave this row to send again after sign-in.
            _status.remove(r.line);
            return;
          }
          _status[r.line] = _Status.failed;
          _result[r.line] = e.fieldErrors.isEmpty
              ? e.message
              : e.fieldErrors.values.expand((v) => v).join(' ');
        } catch (e) {
          // An unexpected reply (bad body shape, network glitch) fails this
          // row only; the rest are still sent.
          _status[r.line] = _Status.failed;
          _result[r.line] = errorText(e);
        }
        if (mounted) setState(() {});
      }
    } finally {
      if (mounted) setState(() => _running = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final parsed = _parsed;
    final rows = parsed?.rows ?? const <ImportRow>[];
    final valid = rows.where((r) => r.valid).length;
    final done = _status.values.where((s) => s == _Status.done).length;
    final failed = _status.values.where((s) => s == _Status.failed).length;
    final toSend = rows
        .where((r) => r.valid && _status[r.line] != _Status.done)
        .length;

    return Scaffold(
      appBar: AppBar(
        title: const AquaTitle(
          'Import devices',
          subtitle: 'CSV or Excel sheet',
          mark: false,
        ),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
        children: [
          AquaCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text('Sheet format', style: t.titleMedium),
                const SizedBox(height: 6),
                Text(
                  'First row: ${importColumns.join(', ')}. device_uid is '
                  'the 8 hex digit UID the device uses on the air. '
                  'device_type can be transmitter, receiver, gateway, repeater_l1, repeater_l2, '
                  'pump_controller, or TX, RX, GW, FR1, FR2.',
                  style: t.bodySmall?.copyWith(color: Aqua.onSurfaceVariant),
                ),
                const SizedBox(height: 12),
                OutlinedButton.icon(
                  key: const Key('importPick'),
                  onPressed: _running ? null : _pick,
                  icon: const Icon(Icons.upload_file),
                  label: Text(
                    _fileName == null
                        ? 'Choose .csv or .xlsx file'
                        : 'Choose another file',
                  ),
                ),
                if (_fileName != null) ...[
                  const SizedBox(height: 8),
                  Text(
                    _fileName!,
                    style: Aqua.monoSm.copyWith(color: Aqua.onSurfaceVariant),
                  ),
                ],
              ],
            ),
          ),
          if (parsed?.error != null) ...[
            const SizedBox(height: 12),
            NoteBox(
              parsed!.error!,
              icon: Icons.error_outline,
              tone: Tone.error,
            ),
          ],
          if (rows.isNotEmpty) ...[
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              runSpacing: 6,
              children: [
                StatusPill('${rows.length} rows', tone: Tone.neutral),
                StatusPill('$valid ready', tone: Tone.primary),
                if (rows.length > valid)
                  StatusPill(
                    '${rows.length - valid} with errors',
                    tone: Tone.error,
                  ),
                if (done > 0)
                  StatusPill('$done registered', tone: Tone.success),
                if (failed > 0)
                  StatusPill('$failed failed', tone: Tone.warning),
              ],
            ),
            const SizedBox(height: 12),
            FilledButton.icon(
              key: const Key('importRegister'),
              onPressed: _running || toSend == 0 ? null : _registerAll,
              icon: _running
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.verified_user_outlined),
              label: Text(
                _running
                    ? 'Registering…'
                    : toSend == 0
                    ? 'Nothing left to register'
                    : 'Register $toSend device${toSend == 1 ? '' : 's'}',
              ),
            ),
            const SizedBox(height: 12),
            Card(
              clipBehavior: Clip.antiAlias,
              child: Column(
                children: [
                  for (final (i, r) in rows.indexed) ...[
                    if (i > 0) const Divider(),
                    _RowTile(r, _status[r.line], _result[r.line]),
                  ],
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _RowTile extends StatelessWidget {
  const _RowTile(this.r, this.status, this.result);
  final ImportRow r;
  final _Status? status;
  final String? result;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final (icon, tone) = !r.valid
        ? (Icons.block, Tone.error)
        : switch (status) {
            _Status.done => (Icons.check_circle, Tone.success),
            _Status.failed => (Icons.error_outline, Tone.warning),
            _Status.sending => (Icons.sync, Tone.primary),
            _ => (Icons.schedule, Tone.neutral),
          };
    final c = toneColors(tone);
    final type = deviceTypes[r.deviceType] ?? r.deviceType;
    return ListTile(
      leading: IconTile(icon, color: c.fg, background: c.bg, size: 36),
      title: Text(
        r.serialNumber.isEmpty ? '(no serial)' : r.serialNumber,
        style: Aqua.monoMd,
      ),
      subtitle: Text(
        [
          'Row ${r.line}',
          if (type.isNotEmpty) type,
          if (r.error != null) r.error! else ?result,
        ].join(' · '),
        style: t.bodySmall?.copyWith(
          color: r.error != null || status == _Status.failed
              ? c.fg
              : Aqua.onSurfaceVariant,
        ),
      ),
      trailing: status == _Status.sending
          ? const SizedBox(
              width: 18,
              height: 18,
              child: CircularProgressIndicator(strokeWidth: 2),
            )
          : null,
    );
  }
}
