import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/api_error.dart';
import '../../data/auth_repository.dart';
import '../../data/providers.dart';

/// Production line: POST /AQUACOMMUNICA/apk-1/register-device/.
class RegisterDeviceScreen extends ConsumerStatefulWidget {
  const RegisterDeviceScreen({super.key});

  @override
  ConsumerState<RegisterDeviceScreen> createState() => _RegisterDeviceScreenState();
}

class _RegisterDeviceScreenState extends ConsumerState<RegisterDeviceScreen> {
  final _form = GlobalKey<FormState>();
  final _serial = TextEditingController();
  final _secret = TextEditingController();
  final _uuid = TextEditingController();
  String _type = 'transmitter';
  bool _busy = false;
  Map<String, List<String>> _fieldErrors = const {};
  String? _error;
  final _done = <RegisteredDevice>[];

  static final _uuidRe =
      RegExp(r'^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$');

  @override
  void dispose() {
    _serial.dispose();
    _secret.dispose();
    _uuid.dispose();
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
      final d = await ref.read(authRepositoryProvider).registerDevice(
            uuid: _uuid.text.trim(),
            serialNumber: _serial.text.trim(),
            secretCode: _secret.text,
            deviceType: _type,
          );
      setState(() {
        _done.insert(0, d);
        _serial.clear();
        _secret.clear();
        _uuid.clear();
      });
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text('Registered ${d.serialNumber}')));
      }
    } on ApiError catch (e) {
      setState(() {
        _error = e.message;
        _fieldErrors = e.fieldErrors;
      });
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  String? _fe(String k) => _fieldErrors[k]?.join(' ');

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    return Scaffold(
      appBar: AppBar(title: const Text('Register device')),
      body: Form(
        key: _form,
        child: ListView(padding: const EdgeInsets.all(16), children: [
          DropdownButtonFormField<String>(
            initialValue: _type,
            decoration: InputDecoration(labelText: 'Device type', errorText: _fe('device_type')),
            items: [
              for (final e in deviceTypes.entries) DropdownMenuItem(value: e.key, child: Text(e.value)),
            ],
            onChanged: (v) => setState(() => _type = v!),
          ),
          const SizedBox(height: 16),
          TextFormField(
            controller: _serial,
            maxLength: 100,
            decoration: InputDecoration(labelText: 'Serial number', errorText: _fe('serial_number')),
            validator: (v) => (v == null || v.trim().isEmpty) ? 'This field is required.' : null,
          ),
          const SizedBox(height: 8),
          TextFormField(
            controller: _secret,
            maxLength: 10,
            obscureText: true,
            decoration: InputDecoration(labelText: 'Secret code', errorText: _fe('secert_code')),
            validator: (v) => (v == null || v.isEmpty) ? 'This field is required.' : null,
          ),
          const SizedBox(height: 8),
          TextFormField(
            controller: _uuid,
            maxLength: 36,
            decoration: InputDecoration(
              labelText: 'Device UUID (optional)',
              helperText: 'Leave empty to let the server create one.',
              errorText: _fe('uuid'),
            ),
            validator: (v) =>
                (v != null && v.trim().isNotEmpty && !_uuidRe.hasMatch(v.trim())) ? 'Provide a valid device UUID.' : null,
          ),
          const SizedBox(height: 16),
          if (_error != null && _fieldErrors.isEmpty)
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: Text(_error!, style: TextStyle(color: t.colorScheme.error)),
            ),
          FilledButton(
            key: const Key('registerSubmit'),
            onPressed: _busy ? null : _submit,
            child: _busy
                ? const SizedBox(height: 20, width: 20, child: CircularProgressIndicator(strokeWidth: 2))
                : const Text('Register'),
          ),
          if (_done.isNotEmpty) ...[
            const SizedBox(height: 24),
            Text('Registered this session', style: t.textTheme.titleSmall),
            for (final d in _done)
              ListTile(
                leading: const Icon(Icons.check_circle, color: Colors.green),
                title: Text(d.serialNumber),
                subtitle: Text('${deviceTypes[d.deviceType] ?? d.deviceType} · id ${d.id}'),
              ),
          ],
        ]),
      ),
    );
  }
}
