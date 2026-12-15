import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import 'app.dart';
import 'data/providers.dart' show noRetry;

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  // No automatic provider retries: the HTTP client already retries dropped
  // requests, and the live screens poll. On a weak connection extra retries
  // only add traffic and delay the error with its Try again button.
  runApp(ProviderScope(retry: noRetry, child: const AquaApp()));
}
