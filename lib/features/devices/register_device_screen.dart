import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/api_error.dart';
import '../../data/auth_repository.dart';
import '../../data/device_import.dart';
import '../../data/providers.dart';
import '../common/theme.dart';
import '../common/widgets.dart';
import 'import_devices_screen.dart';

/// Production line: POST /AQUACOMMUNICA/apk-1/register-device/.
class RegisterDeviceScreen extends ConsumerStatefulWidget {
  const RegisterDeviceScreen({super.key});

  @override
  ConsumerState<RegisterDeviceScreen> createState() =>
      _RegisterDeviceScreenState();
}

class _RegisterDeviceScreenState extends ConsumerState<RegisterDeviceScreen> {
  final _form = GlobalKey<FormState>();
  final _serial = TextEditingController();
  final _secret = TextEditingController();
  final _uuid = TextEditingController();
  final _uid = TextEditingController();
  String _type = 'transmitter';
  bool _busy = false;
  Map<String, List<String>> _fieldErrors = const {};
  String? _error;
  final _done = <RegisteredDevice>[];

  @override
  void dispose() {
    _serial.dispose();
    _secret.dispose();
    _uuid.dispose();
    _uid.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!_form.currentState!.validate()) return;
    setState(() {
      _busy = true;
      _error = null;
      _fieldErrors = const {};
    });
    try {
      final d = await ref
          .read(authRepositoryProvider)
          .registerDevice(
            uuid: _uuid.text.trim(),
            uid32: _uid.text.trim(),
            serialNumber: _serial.text.trim(),
            secretCode: _secret.text,
            deviceType: _type,
          );
      if (!mounted) return;
      setState(() {
        _done.insert(0, d);
        _serial.clear();
        _secret.clear();
        _uuid.clear();
        _uid.clear();
      });
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('Registered ${d.serialNumber}')));
      }
    } on ApiError catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e.message;
        _fieldErrors = e.fieldErrors;
      });
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  String? _fe(String k) => _fieldErrors[k]?.join(' ');

  /// Short chip labels, in the design's order.
  static const _roleChips = <String, String>{
    'transmitter': 'Transmitter',
    'gateway': 'Gateway',
    'receiver': 'Receiver',
    'repeater_l1': 'Repeater FR#1',
    'repeater_l2': 'Repeater FR#2',
    'pump_controller': 'Pump ctrl',
  };

  static IconData _icon(String type) => switch (type) {
    'transmitter' => Icons.sensors,
    'receiver' => Icons.memory,
    'gateway' => Icons.router_outlined,
    'repeater_l1' || 'repeater_l2' => Icons.cell_tower,
    'pump_controller' => Icons.power_settings_new,
    _ => Icons.devices_other,
  };

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final user = ref.watch(currentUserProvider);
    return Scaffold(
      appBar: AppBar(
        title: AquaTitle('Register device', subtitle: user?.email),
        actions: [
          IconButton(
            key: const Key('importDevices'),
            tooltip: 'Import CSV / Excel',
            icon: const Icon(Icons.upload_file),
            onPressed: () => Navigator.of(context).push(
              MaterialPageRoute<void>(
                builder: (_) => const ImportDevicesScreen(),
              ),
            ),
          ),
        ],
      ),
      body: Form(
        key: _form,
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text('Add AQUA products', style: t.headlineMedium),
              const SizedBox(height: 4),
              Text(
                'Enter the serial number and secret code from the carton label.',
                style: t.bodyMedium?.copyWith(color: Aqua.onSurfaceVariant),
              ),
              const SizedBox(height: 16),
              AquaCard(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const FieldLabel('Product role'),
                    LayoutBuilder(
                      builder: (context, c) {
                        final w = (c.maxWidth - 8) / 2;
                        return Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          children: [
                            for (final e in _roleChips.entries)
                              SizedBox(
                                width: w,
                                child: _RoleChip(
                                  label: e.value,
                                  icon: _icon(e.key),
                                  selected: _type == e.key,
                                  onTap: () => setState(() => _type = e.key),
                                ),
                              ),
                          ],
                        );
                      },
                    ),
                    if (_fe('device_type') != null)
                      Padding(
                        padding: const EdgeInsets.only(top: 6),
                        child: Text(
                          _fe('device_type')!,
                          style: t.bodySmall?.copyWith(color: Aqua.error),
                        ),
                      ),
                    const SizedBox(height: 16),
                    const FieldLabel('Serial number'),
                    TextFormField(
                      controller: _serial,
                      maxLength: 100,
                      style: Aqua.monoMd,
                      decoration: InputDecoration(
                        hintText: 'AQ-TX-2026-0001',
                        counterText: '', // keeps the limit, hides 0/100
                        prefixIcon: const Icon(Icons.tag, size: 20),
                        errorText: _fe('serial_number'),
                      ),
                      validator: (v) => (v == null || v.trim().isEmpty)
                          ? 'This field is required.'
                          : null,
                    ),
                    const SizedBox(height: 4),
                    const FieldLabel('Secret code'),
                    TextFormField(
                      controller: _secret,
                      maxLength: 10,
                      obscureText: true,
                      style: Aqua.monoMd,
                      decoration: InputDecoration(
                        hintText: '10-char code',
                        counterText: '', // keeps the limit, hides 0/100
                        prefixIcon: const Icon(Icons.key_outlined, size: 20),
                        errorText: _fe('secert_code'),
                      ),
                      validator: (v) => (v == null || v.isEmpty)
                          ? 'This field is required.'
                          : null,
                    ),
                    const SizedBox(height: 4),
                    const FieldLabel('Device UUID'),
                    TextFormField(
                      controller: _uuid,
                      maxLength: 36,
                      style: Aqua.monoMd,
                      decoration: InputDecoration(
                        hintText: '8-4-4-4-12 hex digits',
                        counterText: '', // keeps the limit, hides 0/100
                        errorText: _fe('uuid'),
                      ),
                      validator: (v) => (v == null || v.trim().isEmpty)
                          ? 'This field is required.'
                          : !isDeviceUuid(v.trim())
                          ? 'Provide a valid device UUID.'
                          : null,
                    ),
                    const SizedBox(height: 4),
                    const FieldLabel('Device UID'),
                    TextFormField(
                      key: const Key('deviceUid'),
                      controller: _uid,
                      maxLength: 8,
                      style: Aqua.monoMd,
                      textCapitalization: TextCapitalization.characters,
                      decoration: InputDecoration(
                        hintText: '8 hex digits, e.g. 10000003',
                        counterText: '', // keeps the limit, hides 0/8
                        helperMaxLines: 2,
                        helperText:
                            'The ID the device uses on the air. It cannot be '
                            'added to a site without it.',
                        errorText: _fe('uid32'),
                      ),
                      validator: (v) => (v == null || v.trim().isEmpty)
                          ? 'This field is required.'
                          : !isDeviceUid(v.trim())
                          ? 'Provide the UID as 8 hex digits.'
                          : null,
                    ),
                    const SizedBox(height: 16),
                    if (_error != null && _fieldErrors.isEmpty) ...[
                      NoteBox(
                        _error!,
                        icon: Icons.error_outline,
                        tone: Tone.error,
                      ),
                      const SizedBox(height: 12),
                    ],
                    FilledButton.icon(
                      key: const Key('registerSubmit'),
                      onPressed: _busy ? null : _submit,
                      icon: _busy
                          ? const SizedBox(
                              height: 18,
                              width: 18,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : const Icon(Icons.verified_user_outlined),
                      label: const Text('Register'),
                    ),
                  ],
                ),
              ),
              if (_done.isNotEmpty) ...[
                const SizedBox(height: 16),
                SectionHeader(
                  'Registered this session',
                  trailing: '${_done.length}',
                ),
                Card(
                  clipBehavior: Clip.antiAlias,
                  child: Column(
                    children: [
                      for (final (i, d) in _done.indexed) ...[
                        if (i > 0) const Divider(),
                        ListTile(
                          leading: Icon(
                            _icon(d.deviceType),
                            color: Aqua.primary,
                          ),
                          title: Text(d.serialNumber, style: Aqua.monoMd),
                          subtitle: Text(
                            '${deviceTypes[d.deviceType] ?? d.deviceType} · id ${d.id}',
                            style: t.bodySmall?.copyWith(
                              color: Aqua.onSurfaceVariant,
                            ),
                          ),
                          trailing: const StatusPill(
                            'Registered',
                            tone: Tone.success,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _RoleChip extends StatelessWidget {
  const _RoleChip({
    required this.label,
    required this.icon,
    required this.selected,
    required this.onTap,
  });
  final String label;
  final IconData icon;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final fg = selected ? Colors.white : Aqua.onSurface;
    return Semantics(
      selected: selected,
      button: true,
      child: Material(
        color: selected ? Aqua.primary : Aqua.surfaceLow,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(Aqua.r),
          side: BorderSide(
            color: selected ? Aqua.primary : Aqua.outlineVariant,
          ),
        ),
        child: InkWell(
          borderRadius: BorderRadius.circular(Aqua.r),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
            child: Row(
              children: [
                Icon(icon, size: 18, color: fg),
                const SizedBox(width: 6),
                Expanded(
                  // Shrink long labels (Repeater FR#1) instead of cutting them.
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: Alignment.centerLeft,
                    child: Text(
                      label,
                      maxLines: 1,
                      style: Theme.of(context).textTheme.labelLarge
                          ?.copyWith(color: fg),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
