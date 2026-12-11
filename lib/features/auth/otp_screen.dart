import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/api_error.dart';
import '../../data/providers.dart';

/// 4-digit OTP from the login email; valid 5 minutes.
class OtpScreen extends ConsumerStatefulWidget {
  const OtpScreen({super.key, required this.email, required this.resend});
  final String email;
  final Future<void> Function() resend;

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
      if (mounted) Navigator.of(context).popUntil((r) => r.isFirst);
    } on ApiError catch (e) {
      if (mounted) setState(() => _error = e.display);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _resend() async {
    setState(() => _busy = true);
    try {
      await widget.resend();
      _startTimer();
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(const SnackBar(content: Text('A new code was sent to your email.')));
      }
    } on ApiError catch (e) {
      if (mounted) setState(() => _error = e.display);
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
          padding: const EdgeInsets.all(24),
          children: [
            Text('We sent a 4-digit code to', style: t.textTheme.bodyLarge),
            Text(widget.email, style: t.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.bold)),
            const SizedBox(height: 24),
            TextField(
              key: const Key('otp'),
              controller: _otp,
              autofocus: true,
              keyboardType: TextInputType.number,
              maxLength: 4,
              textAlign: TextAlign.center,
              style: t.textTheme.headlineMedium?.copyWith(letterSpacing: 16),
              inputFormatters: [FilteringTextInputFormatter.digitsOnly],
              decoration: const InputDecoration(counterText: '', hintText: '••••'),
              onChanged: (v) {
                if (v.length == 4) _verify();
              },
            ),
            const SizedBox(height: 8),
            Text(_left > 0 ? 'Code valid for $mm:$ss' : 'The code has expired. Send a new one.',
                textAlign: TextAlign.center, style: t.textTheme.bodySmall),
            if (_error != null) ...[
              const SizedBox(height: 12),
              Text(_error!, textAlign: TextAlign.center, style: TextStyle(color: t.colorScheme.error)),
            ],
            const SizedBox(height: 24),
            FilledButton(
              key: const Key('verify'),
              onPressed: _busy ? null : _verify,
              child: const Text('Verify'),
            ),
            TextButton(onPressed: _busy ? null : _resend, child: const Text('Send a new code')),
          ],
        ),
      ),
    );
  }
}
