import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:uuid/uuid.dart';

import '../../core/api_error.dart';
import '../../core/config.dart';
import '../../data/auth_repository.dart';
import '../../data/customers.dart';
import '../../data/providers.dart';
import '../common/widgets.dart';

/// Step 2 of a transfer: the account holder enters the 6-digit code the server
/// emailed to them. Pops with true once the server has moved the sites.
class TransferCodeScreen extends ConsumerStatefulWidget {
  const TransferCodeScreen({
    super.key,
    required this.customerId,
    required this.owner,
    required this.request,
  });
  final String customerId;
  final CustomerRegistration owner;
  final TransferRequest request;

  @override
  ConsumerState<TransferCodeScreen> createState() => _TransferCodeScreenState();
}

class _TransferCodeScreenState extends ConsumerState<TransferCodeScreen> {
  final _code = TextEditingController();
  late TransferRequest _request = widget.request;

  /// One key per request: sending the code again after a lost answer must not
  /// fail because the transfer is already done.
  String _confirmKey = const Uuid().v4();

  /// Kept until the server answers, so a lost answer sends no second code.
  String _resendKey = const Uuid().v4();
  bool _busy = false;
  String? _error, _info;

  @override
  void dispose() {
    _code.dispose();
    super.dispose();
  }

  Future<void> _run(Future<void> Function() action) async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _error = _info = null;
    });
    try {
      await action();
    } on ApiError catch (e) {
      if (!mounted) return;
      setState(
        () => _error = e.fieldErrors.isEmpty
            ? e.message
            : e.fieldErrors.values.expand((v) => v).join(' '),
      );
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _confirm() async {
    final code = _code.text.trim();
    if (!RegExp(r'^\d{6}$').hasMatch(code)) {
      setState(() => _error = 'Enter the 6-digit code from the email.');
      return;
    }
    await _run(() async {
      await ref
          .read(staffApiProvider)
          .confirmTransfer(
            widget.customerId,
            _request.id,
            code,
            idempotencyKey: _confirmKey,
          );
      if (mounted) Navigator.pop(context, true);
    });
  }

  Future<void> _resend() => _run(() async {
    final r = await ref
        .read(staffApiProvider)
        .requestTransfer(
          widget.customerId,
          widget.owner,
          idempotencyKey: _resendKey,
        );
    if (!mounted) return;
    if (r.completed) {
      Navigator.pop(context, true);
      return;
    }
    setState(() {
      _request = r;
      _confirmKey = const Uuid().v4();
      _resendKey = const Uuid().v4();
      _code.clear();
      _info = 'A new code was sent. The earlier code no longer works.';
    });
  });

  @override
  Widget build(BuildContext context) => PopScope(
    // No leaving while the code is checked: the result must reach the caller.
    canPop: !_busy,
    child: Scaffold(
      appBar: AppBar(title: const Text('Confirm transfer')),
      body: SafeArea(
        child: Align(
          alignment: Alignment.topCenter,
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 420),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  NoteBox(
                    'A 6-digit code was sent to ${_request.sentTo}. It is '
                    'valid for a few minutes. Nothing moves to '
                    '${widget.owner.email} until you enter it here.',
                    icon: Icons.mark_email_read_outlined,
                  ),
                  if (AppConfig.useFakeData) ...[
                    const SizedBox(height: 12),
                    const NoteBox(
                      'Demo: no email is sent. The code is '
                      '${FakeStaffApi.demoTransferCode}.',
                      icon: Icons.science_outlined,
                      tone: Tone.warning,
                    ),
                  ],
                  const SizedBox(height: 16),
                  const FieldLabel('Code'),
                  TextField(
                    key: const Key('transferCode'),
                    controller: _code,
                    enabled: !_busy,
                    keyboardType: TextInputType.number,
                    autofillHints: const [AutofillHints.oneTimeCode],
                    inputFormatters: [
                      FilteringTextInputFormatter.digitsOnly,
                      LengthLimitingTextInputFormatter(6),
                    ],
                    onSubmitted: (_) => _confirm(),
                  ),
                  const SizedBox(height: 16),
                  if (_info != null) ...[
                    NoteBox(_info!, icon: Icons.info_outline),
                    const SizedBox(height: 16),
                  ],
                  if (_error != null) ...[
                    NoteBox(
                      _error!,
                      icon: Icons.error_outline,
                      tone: Tone.error,
                    ),
                    const SizedBox(height: 16),
                  ],
                  FilledButton(
                    key: const Key('confirmTransferCode'),
                    onPressed: _busy ? null : _confirm,
                    child: _busy
                        ? const SizedBox(
                            height: 20,
                            width: 20,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Text('Transfer ownership'),
                  ),
                  const SizedBox(height: 8),
                  TextButton(
                    key: const Key('resendTransferCode'),
                    onPressed: _busy ? null : _resend,
                    child: const Text('Send a new code'),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    ),
  );
}
