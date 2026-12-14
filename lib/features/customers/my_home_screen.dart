import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../data/providers.dart';
import '../common/widgets.dart';
import 'customer_detail_screen.dart';

/// Customers' Home tab: their own account's sites, devices, settings and
/// family. The account holder edits it; a family member only views it.
class MyHomeScreen extends ConsumerWidget {
  const MyHomeScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final async = ref.watch(myAccountProvider);
    // A failed refresh keeps the account that is already shown; the page
    // itself notes when it cannot reach the server.
    return switch (async.value) {
      final value? => CustomerDetailScreen(
        customerId: value.id,
        name: value.name,
        own: true,
      ),
      null => Scaffold(
        appBar: AppBar(title: const AquaTitle('My home', mark: false)),
        body: async.hasError
            ? ErrorView(
                async.error!,
                onRetry: () => ref.invalidate(myAccountProvider),
              )
            : const Center(child: CircularProgressIndicator()),
      ),
    };
  }
}
