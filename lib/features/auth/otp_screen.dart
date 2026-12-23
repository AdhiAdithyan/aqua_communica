import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/api_error.dart';
import '../../data/providers.dart';
import '../common/theme.dart';
import '../common/widgets.dart';

/// 4-digit OTP from the login email; valid 5 minutes.
class OtpScreen extends ConsumerStatefulWidget {
  const OtpScreen({super.key, required this.email, required this.resend});
  final String email;

  /// Asks for a new code. Returns true when a code was sent, false when the
  /// server signed the user in directly (staff, once it skips the OTP).
  final Future<bool> Function() resend;

  @override
  ConsumerState<OtpScreen> createState() => _OtpScreenState();
}

class _OtpScreenState extends ConsumerState<OtpScreen> {
  final _otp = TextEditingController();
  bool _busy = false;
  String? _error;
  int _left = 300;
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _startTimer();
  }

  void _startTimer() {
    _timer?.cancel();
    _left = 300;
    _timer = Timer.periodic(const Duration(seconds: 1), (t) {
      if (!mounted) return;
      setState(() => _left = _left > 0 ? _left - 1 : 0);
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    _otp.dispose();
    super.dispose();
  }

  Future<void> _verify() async {
    if (_busy) return; // typing the 4th digit again while verifying
    if (_left == 0) {
      setState(() => _error = 'The code has expired. Send a new one.');
      return;
    }
    if (!RegExp(r'^\d{4}$').hasMatch(_otp.text)) {
      setState(() => _error = 'Enter the 4-digit code.');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await ref.read(authProvider.notifier).verifyOtp(widget.email, _otp.text);
      FocusManager.instance.primaryFocus
          ?.unfocus(); // close the keyboard before the home screen
      if (mounted) Navigator.of(context).popUntil((r) => r.isFirst);
    } on ApiError catch (e) {
      if (!mounted) return;
      if (e.code == 'wrong_app') {
        // Signed out again: the code is spent, so go back to sign-in and
        // show the message there.
        FocusManager.instance.primaryFocus?.unfocus();
        Navigator.of(context).pop(e.display);
        return;
      }
      setState(() => _error = e.display);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _resend() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final codeSent = await widget.resend();
      if (!mounted) return;
      if (!codeSent) {
        // Signed in: home is showing under this route, so leave it from here
        // (the sign-in screen is already gone).
        FocusManager.instance.primaryFocus?.unfocus();
        Navigator.of(context).popUntil((r) => r.isFirst);
        return;
      }
      _startTimer();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('A new code was sent to your email.')),
        );
      }
    } on ApiError catch (e) {
      if (!mounted) return;
      if (e.code == 'wrong_app') {
        // Same as a verified code: back to sign-in with the message.
        FocusManager.instance.primaryFocus?.unfocus();
        Navigator.of(context).pop(e.display);
        return;
      }
      setState(() => _error = e.display);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    final mm = (_left ~/ 60).toString();
    final ss = (_left % 60).toString().padLeft(2, '0');
    return Scaffold(
      appBar: AppBar(title: const Text('Verify login')),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 24, 16, 24),
          children: [
            Text(
              'STEP 2 OF 2 · VERIFY',
              style: Aqua.monoSm.copyWith(color: Aqua.onSurfaceVariant),
            ),
            const SizedBox(height: 8),
            Text('Enter your code', style: t.textTheme.headlineMedium),
            const SizedBox(height: 6),
            Text(
              'We sent a 4-digit code to',
              style: t.textTheme.bodyMedium?.copyWith(
                color: Aqua.onSurfaceVariant,
              ),
            ),
            Text(widget.email, style: t.textTheme.titleMedium),
            const SizedBox(height: 24),
            AquaCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const FieldLabel('Single-use code'),
                  TextField(
                    key: const Key('otp'),
                    controller: _otp,
                    autofocus: true,
                    keyboardType: TextInputType.number,
                    maxLength: 4,
                    textAlign: TextAlign.center,
                    style: Aqua.monoMd.copyWith(
                      fontSize: 28,
                      height: 1.2,
                      letterSpacing: 20,
                    ),
                    inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                    decoration: const InputDecoration(
                      counterText: '',
                      hintText: '••••',
                    ),
                    onChanged: (v) {
                      if (v.length == 4) _verify();
                    },
                  ),
                  const SizedBox(height: 10),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(
                        _left > 0
                            ? Icons.timer_outlined
                            : Icons.timer_off_outlined,
                        size: 16,
                        color: _left > 0 ? Aqua.onSurfaceVariant : Aqua.error,
                      ),
                      const SizedBox(width: 6),
                      Flexible(
                        child: Text(
                          _left > 0
                              ? 'Code valid for $mm:$ss'
                              : 'The code has expired. Send a new one.',
                          style: t.textTheme.bodySmall?.copyWith(
                            color: _left > 0
                                ? Aqua.onSurfaceVariant
                                : Aqua.error,
                          ),
                        ),
                      ),
                    ],
                  ),
                  if (_error != null) ...[
                    const SizedBox(height: 16),
                    NoteBox(
                      _error!,
                      icon: Icons.error_outline,
                      tone: Tone.error,
                    ),
                  ],
                  const SizedBox(height: 16),
                  FilledButton(
                    key: const Key('verify'),
                    onPressed: _busy ? null : _verify,
                    child: const Text('Verify'),
                  ),
                  const SizedBox(height: 8),
                  OutlinedButton(
                    onPressed: _busy ? null : _resend,
                    child: const Text('Send a new code'),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
