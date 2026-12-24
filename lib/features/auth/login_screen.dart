import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/api_error.dart';
import '../../core/config.dart';
import '../../data/providers.dart';
import '../common/theme.dart';
import '../common/widgets.dart';
import 'otp_screen.dart';
import 'register_screen.dart';

class LoginScreen extends ConsumerStatefulWidget {
  const LoginScreen({super.key, this.notice});
  final String? notice;

  @override
  ConsumerState<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends ConsumerState<LoginScreen> {
  final _form = GlobalKey<FormState>();
  final _email = TextEditingController();
  final _password = TextEditingController();
  bool _busy = false, _hide = true;
  String? _error;
  late String? _notice = widget.notice;

  @override
  void dispose() {
    _email.dispose();
    _password.dispose();
    super.dispose();
  }

  /// New customer: creates the account, then signs in here with the same
  /// email and password.
  Future<void> _register() async {
    final email = await Navigator.of(context).push<String>(
      MaterialPageRoute<String>(builder: (_) => const RegisterScreen()),
    );
    if (email == null || !mounted) return;
    _email.text = email;
    _password.clear();
    setState(() {
      _error = null;
      _notice =
          'Account created. You can sign in once your account is activated.';
    });
  }

  Future<void> _submit({bool force = false}) async {
    if (!_form.currentState!.validate()) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    final auth = ref.read(authProvider.notifier);
    // Staff: email + password, signed in at once when the server returns
    // tokens. Customers: email only, then the emailed OTP.
    final usesOtp = ref.read(flavorProvider).usesOtp;
    Future<bool> start() =>
        auth.login(_email.text, usesOtp ? null : _password.text, force: force);

    try {
      final needsOtp = await start();
      if (!needsOtp || !mounted) return; // signed in: the app shows home
      // The OTP screen pops with a message when the account belongs to the
      // other app.
      final rejected = await Navigator.of(context).push<String>(
        MaterialPageRoute<String>(
          builder: (_) => OtpScreen(
            email: _email.text.trim(),
            // A staff resend can sign in directly once the server stops
            // sending OTPs; the OTP screen then leaves by itself (this
            // screen is disposed as soon as the user is signed in).
            resend: start,
          ),
        ),
      );
      if (rejected != null && mounted) {
        _password.clear();
        setState(() => _error = rejected);
      }
    } on ApiError catch (e) {
      if (!mounted) return;
      if (e.isSessionActive && !force) {
        final ok = await showDialog<bool>(
          context: context,
          builder: (c) => AlertDialog(
            title: const Text('Already logged in'),
            content: Text(
              '${e.message}\n\nLog in here and end the other session?',
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(c, false),
                child: const Text('Cancel'),
              ),
              FilledButton(
                onPressed: () => Navigator.pop(c, true),
                child: const Text('Log in here'),
              ),
            ],
          ),
        );
        if (ok == true) return _submit(force: true);
      } else {
        setState(() => _error = e.display);
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    final flavor = ref.watch(flavorProvider);
    final staff = !flavor.usesOtp;
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(16, 24, 16, 24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 420),
              child: Form(
                key: _form,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      children: [
                        const BrandMark(),
                        if (staff) ...[
                          const SizedBox(width: 10),
                          const StatusPill('STAFF', tone: Tone.warning),
                        ],
                        const SizedBox(width: 12),
                        Expanded(
                          child: Text(
                            textAlign: TextAlign.end,
                            overflow: TextOverflow.ellipsis,
                            staff ? 'SIGN IN' : 'STEP 1 OF 2 · SIGN IN',
                            style: Aqua.monoSm.copyWith(
                              color: Aqua.onSurfaceVariant,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 40),
                    Text(
                      'Sign in to ${flavor.appName}',
                      style: t.textTheme.headlineMedium,
                    ),
                    const SizedBox(height: 6),
                    Text(
                      staff
                          ? 'Enter your work email and password.'
                          : 'Enter your email. We will send a single-use code.',
                      style: t.textTheme.bodyMedium?.copyWith(
                        color: Aqua.onSurfaceVariant,
                      ),
                    ),
                    const SizedBox(height: 24),
                    if (_notice != null) ...[
                      NoteBox(
                        _notice!,
                        icon: Icons.info_outline,
                        tone: Tone.primary,
                      ),
                      const SizedBox(height: 16),
                    ],
                    AquaCard(
                      padding: const EdgeInsets.all(16),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          const FieldLabel('Email address'),
                          TextFormField(
                            key: const Key('email'),
                            controller: _email,
                            keyboardType: TextInputType.emailAddress,
                            autofillHints: const [AutofillHints.email],
                            decoration: const InputDecoration(
                              hintText: 'name@example.com',
                              prefixIcon: Icon(Icons.mail_outline, size: 20),
                            ),
                            validator: (v) => (v == null || !v.contains('@'))
                                ? 'Enter a valid email address.'
                                : null,
                          ),
                          if (staff) ...[
                            const SizedBox(height: 16),
                            const FieldLabel('Password'),
                            TextFormField(
                              key: const Key('password'),
                              controller: _password,
                              obscureText: _hide,
                              autofillHints: const [AutofillHints.password],
                              decoration: InputDecoration(
                                hintText: 'Your password',
                                prefixIcon: const Icon(
                                  Icons.lock_outline,
                                  size: 20,
                                ),
                                suffixIcon: IconButton(
                                  tooltip: _hide
                                      ? 'Show password'
                                      : 'Hide password',
                                  icon: Icon(
                                    _hide
                                        ? Icons.visibility_outlined
                                        : Icons.visibility_off_outlined,
                                  ),
                                  onPressed: () =>
                                      setState(() => _hide = !_hide),
                                ),
                              ),
                              validator: (v) => (v == null || v.isEmpty)
                                  ? 'Enter your password.'
                                  : null,
                              onFieldSubmitted: (_) {
                                // The button is disabled while busy; the
                                // keyboard's Done key is not.
                                if (!_busy) _submit();
                              },
                            ),
                          ],
                          const SizedBox(height: 6),
                          Text(
                            staff
                                ? 'Staff accounts sign in with a password. No code is needed.'
                                : 'Continue to verify with a single-use email OTP.',
                            style: t.textTheme.bodySmall?.copyWith(
                              color: Aqua.onSurfaceVariant,
                            ),
                          ),
                          const SizedBox(height: 16),
                          if (_error != null) ...[
                            NoteBox(
                              _error!,
                              icon: Icons.error_outline,
                              tone: Tone.error,
                            ),
                            const SizedBox(height: 16),
                          ],
                          FilledButton(
                            key: const Key('login'),
                            onPressed: _busy ? null : _submit,
                            child: _busy
                                ? const SizedBox(
                                    height: 20,
                                    width: 20,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2,
                                    ),
                                  )
                                : Text(
                                    staff ? 'Sign in' : 'Continue & send OTP',
                                  ),
                          ),
                        ],
                      ),
                    ),
                    if (!staff) ...[
                      const SizedBox(height: 8),
                      TextButton(
                        key: const Key('createAccount'),
                        onPressed: _busy ? null : _register,
                        child: const Text('New customer? Create account'),
                      ),
                    ],
                    const SizedBox(height: 16),
                    const NoteBox(
                      'Device keys stay inside factory-provisioned hardware. '
                      'Your account only stores who may see and control your tanks.',
                    ),
                    if (AppConfig.useFakeAuth || AppConfig.useFakeData) ...[
                      const SizedBox(height: 24),
                      Text(
                        AppConfig.useFakeAuth
                            ? (staff
                                  ? 'Demo mode: production@, dealer@ or executive@…, any password.'
                                  : 'Demo mode: customer@ or family@…, any password, OTP 1234.')
                            : 'Demo data is on for tanks, alerts and pump.',
                        textAlign: TextAlign.center,
                        style: t.textTheme.bodySmall?.copyWith(
                          color: Aqua.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
