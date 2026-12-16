import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/api_error.dart';
import '../../data/auth_repository.dart';
import '../../data/providers.dart';
import '../common/widgets.dart';

/// A new customer creates their own account (parent_user). Pops with the
/// registered email; the customer then signs in with it and the password.
class RegisterScreen extends ConsumerStatefulWidget {
  const RegisterScreen({super.key});

  @override
  ConsumerState<RegisterScreen> createState() => _RegisterScreenState();
}

class _RegisterScreenState extends ConsumerState<RegisterScreen> {
  final _form = GlobalKey<FormState>();
  final _fields = {
    for (final k in const [
      'first_name',
      'last_name',
      'email',
      'phone_number',
      'address',
      'district',
      'state',
      'pincode',
      'gst_number',
      'password',
      'confirm_password',
    ])
      k: TextEditingController(),
  };
  bool _busy = false, _hide = true;
  String? _error;

  /// Server messages by field, until that field is edited.
  Map<String, String> _serverErrors = {};

  @override
  void dispose() {
    for (final c in _fields.values) {
      c.dispose();
    }
    super.dispose();
  }

  static const _checkFields = 'Check the marked fields.';

  String _v(String key) => _fields[key]!.text.trim();

  Future<void> _submit() async {
    if (_busy) return;
    if (!_form.currentState!.validate()) {
      // The marked field may be scrolled out of view.
      setState(() => _error = _checkFields);
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
      _serverErrors = {};
    });
    try {
      final email = await ref
          .read(authRepositoryProvider)
          .registerCustomer(
            CustomerRegistration(
              firstName: _v('first_name'),
              lastName: _v('last_name'),
              email: _v('email'),
              phoneNumber: _v('phone_number'),
              address: _v('address'),
              district: _v('district'),
              state: _v('state'),
              pincode: _v('pincode'),
              gstNumber: _v('gst_number').toUpperCase(),
              // As typed: spaces are part of a password.
              password: _fields['password']!.text,
              confirmPassword: _fields['confirm_password']!.text,
            ),
          );
      if (mounted) Navigator.pop(context, email);
    } on ApiError catch (e) {
      if (!mounted) return;
      setState(() {
        _serverErrors = {
          for (final f in e.fieldErrors.entries)
            if (_fields.containsKey(f.key)) f.key: f.value.join(' '),
        };
        // A problem no field on this screen can show keeps its own text.
        final other = [
          for (final f in e.fieldErrors.entries)
            if (!_fields.containsKey(f.key)) ...f.value,
        ];
        _error = other.isNotEmpty
            ? other.join(' ')
            : _serverErrors.isNotEmpty
            ? _checkFields
            : e.message;
      });
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  /// 10 to 15 digits; spaces, dashes and a leading + are allowed.
  static String? _checkPhone(String v) {
    final digits = v.replaceAll(RegExp(r'[\s-]'), '');
    return RegExp(r'^\+?\d{10,15}$').hasMatch(digits)
        ? null
        : 'Enter a phone number with 10 to 15 digits.';
  }

  Widget _field(
    String key,
    String label, {
    required int min,
    required int max,
    bool optional = false,
    String? help,
    List<TextInputFormatter>? only,
    TextInputType? keyboard,
    TextCapitalization caps = TextCapitalization.none,
    String? autofill,
    bool secret = false,
    int maxLines = 1,
    String? Function(String v)? check,
  }) => Padding(
    padding: const EdgeInsets.only(bottom: 16),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        FieldLabel(label),
        TextFormField(
          key: Key('reg-$key'),
          controller: _fields[key],
          enabled: !_busy,
          forceErrorText: _serverErrors[key],
          keyboardType: keyboard,
          textCapitalization: caps,
          textInputAction: maxLines > 1 ? null : TextInputAction.next,
          autofillHints: autofill == null ? null : [autofill],
          obscureText: secret && _hide,
          maxLines: maxLines,
          inputFormatters: only,
          autovalidateMode: AutovalidateMode.onUserInteraction,
          decoration: InputDecoration(
            errorMaxLines: 3,
            helperText: help,
            suffixIcon: !secret
                ? null
                : IconButton(
                    tooltip: _hide ? 'Show password' : 'Hide password',
                    icon: Icon(
                      _hide
                          ? Icons.visibility_outlined
                          : Icons.visibility_off_outlined,
                    ),
                    onPressed: () => setState(() => _hide = !_hide),
                  ),
          ),
          onChanged: (_) {
            if (_serverErrors.containsKey(key)) {
              setState(() => _serverErrors.remove(key));
            }
          },
          validator: (raw) {
            // Spaces count in a password only.
            final v = secret ? raw ?? '' : (raw ?? '').trim();
            if (v.trim().isEmpty) {
              return optional ? null : 'Enter the ${label.toLowerCase()}.';
            }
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
  Widget build(BuildContext context) => PopScope(
    // No leaving while saving: the result must reach the sign-in screen.
    canPop: !_busy,
    child: Scaffold(
      appBar: AppBar(title: const Text('Create account')),
      body: SafeArea(
        child: Align(
          alignment: Alignment.topCenter,
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 420),
              child: Form(
                key: _form,
                child: AutofillGroup(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      const NoteBox(
                        'You will sign in with this email and password. '
                        'All fields are required except the GST number.',
                        icon: Icons.info_outline,
                      ),
                      const SizedBox(height: 16),
                      _field(
                        'first_name',
                        'First name',
                        min: 2,
                        max: 100,
                        caps: TextCapitalization.words,
                        autofill: AutofillHints.givenName,
                      ),
                      _field(
                        'last_name',
                        'Last name',
                        // Many last names are a single initial.
                        min: 1,
                        max: 100,
                        caps: TextCapitalization.words,
                        autofill: AutofillHints.familyName,
                      ),
                      _field(
                        'email',
                        'Email address',
                        min: 6,
                        max: 255,
                        keyboard: TextInputType.emailAddress,
                        autofill: AutofillHints.email,
                        check: (v) =>
                            RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(v)
                            ? null
                            : 'Enter a valid email address.',
                      ),
                      _field(
                        'phone_number',
                        'Phone number',
                        min: 10,
                        max: 20,
                        keyboard: TextInputType.phone,
                        check: _checkPhone,
                        autofill: AutofillHints.telephoneNumber,
                      ),
                      _field(
                        'address',
                        'Address',
                        min: 5,
                        max: 250,
                        maxLines: 2,
                        keyboard: TextInputType.multiline,
                        caps: TextCapitalization.words,
                        autofill: AutofillHints.fullStreetAddress,
                      ),
                      _field(
                        'district',
                        'District',
                        min: 2,
                        max: 100,
                        caps: TextCapitalization.words,
                      ),
                      _field(
                        'state',
                        'State',
                        min: 2,
                        max: 100,
                        caps: TextCapitalization.words,
                        autofill: AutofillHints.addressState,
                      ),
                      _field(
                        'pincode',
                        'Pincode',
                        min: 6,
                        max: 6,
                        only: [FilteringTextInputFormatter.digitsOnly],
                        check: (v) => RegExp(r'^[1-9]\d{5}$').hasMatch(v)
                            ? null
                            : 'Enter a 6-digit pincode.',
                        keyboard: TextInputType.number,
                        autofill: AutofillHints.postalCode,
                      ),
                      _field(
                        'gst_number',
                        'GST number (optional)',
                        min: 15,
                        max: 15,
                        optional: true,
                        help: 'Leave empty if you do not have one.',
                        check: (v) => RegExp(r'^[0-9A-Za-z]{15}$').hasMatch(v)
                            ? null
                            : 'A GST number has 15 letters and digits.',
                        caps: TextCapitalization.characters,
                      ),
                      _field(
                        'password',
                        'Password',
                        min: 6,
                        max: 128,
                        help: '6 to 128 characters.',
                        secret: true,
                        autofill: AutofillHints.newPassword,
                      ),
                      _field(
                        'confirm_password',
                        'Confirm password',
                        min: 1,
                        max: 128,
                        secret: true,
                        autofill: AutofillHints.newPassword,
                        check: (v) => v != _fields['password']!.text
                            ? 'The passwords do not match.'
                            : null,
                      ),
                      if (_error != null) ...[
                        NoteBox(
                          _error!,
                          icon: Icons.error_outline,
                          tone: Tone.error,
                        ),
                        const SizedBox(height: 16),
                      ],
                      FilledButton(
                        key: const Key('register'),
                        onPressed: _busy ? null : _submit,
                        child: _busy
                            ? const SizedBox(
                                height: 20,
                                width: 20,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                ),
                              )
                            : const Text('Create account'),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    ),
  );
}
