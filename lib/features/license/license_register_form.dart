import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sil_license/sil_license.dart' show CustomerRegistrationForm;

import '../../data/license.dart';
import '../common/widgets.dart';

/// Registers a company with Softland (Register tab of the license page).
class LicenseRegisterForm extends ConsumerStatefulWidget {
  const LicenseRegisterForm({super.key, required this.onRegistered});

  /// Called with the new Customer ID.
  final ValueChanged<int> onRegistered;

  @override
  ConsumerState<LicenseRegisterForm> createState() =>
      _LicenseRegisterFormState();
}

class _LicenseRegisterFormState extends ConsumerState<LicenseRegisterForm> {
  final _form = GlobalKey<FormState>();
  final _fields = <String, TextEditingController>{};
  bool _busy = false;
  String? _error;
  int? _registeredId;

  TextEditingController _c(String key) =>
      _fields.putIfAbsent(key, TextEditingController.new);
  String _v(String key) => _c(key).text.trim();

  @override
  void dispose() {
    for (final c in _fields.values) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _submit() async {
    if (_busy) return;
    if (!_form.currentState!.validate()) {
      setState(() => _error = 'Check the marked fields.');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    final r = await ref
        .read(licenseProvider.notifier)
        .register(
          CustomerRegistrationForm(
            customerName: _v('name'),
            customerContactPerson: _v('person'),
            customerContact: _v('contact'),
            customerEmail: _v('email'),
            phoneNumber: _v('phone'),
            gstNumber: _v('gst').toUpperCase(),
            customerAddress: _v('address1'),
            customerAddress2: _v('address2'),
            customerState: _v('state'),
            customerCity: _v('city'),
            customerZip: _v('zip'),
          ),
        );
    if (!mounted) return;
    if (r.success && r.customerId != null) {
      // Replaces the form: a second tap would register the company twice.
      setState(() {
        _busy = false;
        _registeredId = r.customerId;
      });
      widget.onRegistered(r.customerId!);
      return;
    }
    setState(() {
      _busy = false;
      _error = r.message ?? 'The registration failed. Please try again.';
    });
  }

  static String? _phone(String v) =>
      RegExp(r'^\+?\d{10,15}$').hasMatch(v.replaceAll(RegExp(r'[\s-]'), ''))
      ? null
      : 'Enter a phone number with 10 to 15 digits.';

  Widget _field(
    String key,
    String label, {
    int min = 2,
    int max = 100,
    bool optional = false,
    TextInputType? keyboard,
    TextCapitalization caps = TextCapitalization.words,
    String? Function(String v)? check,
  }) => Padding(
    padding: const EdgeInsets.only(bottom: 16),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        FieldLabel(label),
        TextFormField(
          key: Key('lic-$key'),
          controller: _c(key),
          enabled: !_busy,
          keyboardType: keyboard,
          textCapitalization: caps,
          textInputAction: TextInputAction.next,
          autovalidateMode: AutovalidateMode.onUserInteraction,
          decoration: const InputDecoration(errorMaxLines: 3),
          validator: (raw) {
            final v = (raw ?? '').trim();
            if (v.isEmpty) return optional ? null : 'This field is required.';
            final special = check?.call(v);
            if (special != null) return special;
            if (v.length < min) return 'Use at least $min characters.';
            if (v.length > max) return 'Use at most $max characters.';
            return null;
          },
        ),
      ],
    ),
  );

  @override
  Widget build(BuildContext context) {
    if (_registeredId != null) {
      return NoteBox(
        'Company registered. Your Customer ID is $_registeredId. Validate it '
        'on the Customer ID tab.',
        icon: Icons.check_circle_outline,
        tone: Tone.success,
      );
    }
    return Form(
      key: _form,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const NoteBox(
            'These details go to Softland to create your license. '
            'All fields are required except Address 2.',
            icon: Icons.info_outline,
          ),
          const SizedBox(height: 16),
          _field('name', 'Company name'),
          _field('person', 'Contact person'),
          _field(
            'contact',
            'Contact phone',
            keyboard: TextInputType.phone,
            check: _phone,
          ),
          _field(
            'email',
            'Email',
            keyboard: TextInputType.emailAddress,
            caps: TextCapitalization.none,
            check: (v) => RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(v)
                ? null
                : 'Enter a valid email address.',
          ),
          _field(
            'phone',
            'Phone number',
            keyboard: TextInputType.phone,
            check: _phone,
          ),
          _field(
            'gst',
            'GST number',
            caps: TextCapitalization.characters,
            check: (v) => RegExp(r'^[0-9A-Za-z]{15}$').hasMatch(v)
                ? null
                : 'A GST number has 15 letters and digits.',
          ),
          _field('address1', 'Address 1', min: 5, max: 250),
          _field('address2', 'Address 2', max: 250, optional: true),
          _field('city', 'City'),
          _field('state', 'State'),
          _field(
            'zip',
            'Pincode',
            keyboard: TextInputType.number,
            check: (v) => RegExp(r'^[1-9]\d{5}$').hasMatch(v)
                ? null
                : 'Enter a 6-digit pincode.',
          ),
          if (_error != null) ...[
            NoteBox(_error!, icon: Icons.error_outline, tone: Tone.error),
            const SizedBox(height: 16),
          ],
          FilledButton(
            onPressed: _busy ? null : _submit,
            child: Text(_busy ? 'Registering…' : 'Register'),
          ),
        ],
      ),
    );
  }
}
