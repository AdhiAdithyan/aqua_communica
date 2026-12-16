import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../data/license.dart';
import '../common/widgets.dart';
import 'license_register_form.dart';

/// Staff app, before sign-in: validates the company's Softland Customer ID.
/// or registers the company to get one. Two tabs, as in SIL WhatsApp.
/// The app opens by itself once the license is valid.
class LicenseScreen extends ConsumerStatefulWidget {
  const LicenseScreen({super.key});

  @override
  ConsumerState<LicenseScreen> createState() => _LicenseScreenState();
}

class _LicenseScreenState extends ConsumerState<LicenseScreen>
    with SingleTickerProviderStateMixin {
  late final _tabs = TabController(length: 2, vsync: this);
  final _form = GlobalKey<FormState>();
  final _id = TextEditingController();
  bool _busy = false;
  String? _error, _notice;

  @override
  void initState() {
    super.initState();
    final s = ref.read(licenseProvider);
    if (s is LicenseRequired) {
      _id.text = s.customerId?.toString() ?? '';
      _error = s.message;
    }
  }

  @override
  void dispose() {
    _tabs.dispose();
    _id.dispose();
    super.dispose();
  }

  Future<void> _validate() async {
    if (_busy || !_form.currentState!.validate()) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    final problem = await ref
        .read(licenseProvider.notifier)
        .activate(int.parse(_id.text));
    if (!mounted) return;
    setState(() {
      _busy = false;
      _error = problem;
    });
  }

  Future<void> _registered(int id) async {
    FocusScope.of(context).unfocus();
    _tabs.animateTo(0);
    _id.text = '$id';
    setState(() {
      _notice =
          'Company registered. Your Customer ID is $id. If it is not valid '
          'yet, wait for Softland to approve it, then validate again.';
    });
    await _validate();
  }

  @override
  Widget build(BuildContext context) {
    // A check in the background (return to the app) found another problem.
    ref.listen(licenseProvider, (_, next) {
      if (next is LicenseRequired && next.message != null && !_busy) {
        setState(() => _error = next.message);
      }
    });
    final t = Theme.of(context).textTheme;
    return Scaffold(
      appBar: AppBar(
        title: const AquaTitle('License', subtitle: 'AQUA Staff'),
        bottom: TabBar(
          controller: _tabs,
          onTap: (_) => FocusScope.of(context).unfocus(),
          tabs: const [
            Tab(text: 'Customer ID'),
            Tab(text: 'Register'),
          ],
        ),
      ),
      body: SafeArea(
        child: TabBarView(
          controller: _tabs,
          children: [
            _TabPage(
              child: Form(
                key: _form,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      'Already registered? Enter your company\'s Softland '
                      'Customer ID to use this app on this phone. If not, '
                      'open the Register tab.',
                      style: t.bodyMedium,
                    ),
                    const SizedBox(height: 16),
                    if (_notice != null) ...[
                      NoteBox(_notice!, icon: Icons.info_outline),
                      const SizedBox(height: 16),
                    ],
                    const FieldLabel('Customer ID'),
                    TextFormField(
                      key: const Key('license-id'),
                      controller: _id,
                      enabled: !_busy,
                      keyboardType: TextInputType.number,
                      inputFormatters: [
                        FilteringTextInputFormatter.digitsOnly,
                        LengthLimitingTextInputFormatter(9),
                      ],
                      onFieldSubmitted: (_) => _validate(),
                      validator: (v) => (int.tryParse(v ?? '') ?? 0) > 0
                          ? null
                          : 'Enter the Customer ID (1 to 9 digits).',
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
                      onPressed: _busy ? null : _validate,
                      child: Text(_busy ? 'Validating…' : 'Validate license'),
                    ),
                  ],
                ),
              ),
            ),
            _TabPage(child: LicenseRegisterForm(onRegistered: _registered)),
          ],
        ),
      ),
    );
  }
}

/// Scrolling tab content that keeps its typed text while the other tab shows.
class _TabPage extends StatefulWidget {
  const _TabPage({required this.child});
  final Widget child;

  @override
  State<_TabPage> createState() => _TabPageState();
}

class _TabPageState extends State<_TabPage> with AutomaticKeepAliveClientMixin {
  @override
  bool get wantKeepAlive => true;

  @override
  Widget build(BuildContext context) {
    super.build(context);
    return Align(
      alignment: Alignment.topCenter,
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 420),
          child: widget.child,
        ),
      ),
    );
  }
}
